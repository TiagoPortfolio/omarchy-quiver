import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Notes.js" as Notes
import "Layout.js" as Layout

Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  property bool opened: false
  property string mode: "list"
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property var notes: []

  property string editingId: ""
  property string copiedId: ""
  property bool deleteConfirmOpen: false
  property string pendingCopyId: ""
  property string pendingCopyOsd: ""
  property string notice: ""

  property bool storeReady: false
  property bool storeLoaded: false
  property bool storeBroken: false

  // Keep open: the card floats, clicks outside it reach the windows below, and copying leaves it open.
  property bool keepOpen: false
  property var cursorPoint: null
  property bool placed: false
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property string storeDir: dataHome + "/omarchy-scratchpad"
  readonly property string storePath: storeDir + "/notes.json"
  readonly property string settingsPath: storeDir + "/settings.json"
  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string copyScript: pluginDir + "/bin/scratchpad-copy"

  readonly property bool editing: root.mode === "edit"
  readonly property var activeRow: displayModel.count > 0 && root.selectedIndex >= 0 && root.selectedIndex < displayModel.count ? displayModel.get(root.selectedIndex) : null

  // Shares the [menu] surface tokens so themes that style the Omarchy menu style this too.
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int footerHeight: Math.max(Style.space(30), Style.font.body + Style.spacing.controlPaddingY * 2)
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(root.keepOpen ? 440 : 720), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(root.keepOpen ? 400 : 480), panel.height - Style.gapsOut * 2)
  property int rowHeight: Math.max(Style.space(50), Style.font.title + Style.font.caption + Style.spacing.rowPaddingX * 2)

  // Opening puts the first row under the pointer, so one click copies the top note.
  readonly property var cardOrigin: {
    var monitor = panel.targetMonitor
    var local = root.cursorPoint && monitor ? { x: root.cursorPoint.x - monitor.x, y: root.cursorPoint.y - monitor.y } : null
    var anchor = {
      x: card.contentLeftInset + Style.space(120),
      y: card.contentTopInset + root.headerHeight + root.contentSpacing + root.rowHeight / 2
    }
    return Layout.cardOrigin(local, anchor, { width: root.cardWidth, height: root.cardHeight }, { width: panel.width, height: panel.height }, Math.max(Style.gapsOut, Style.space(16)))
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    root.cursorPoint = null
    root.placed = false
    cursorProbe.running = true
    placeFallback.restart()
    root.opened = true
    root.mode = "list"
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    root.deleteConfirmOpen = false
    root.notice = ""
    root.disarmPointer()
    root.rebuildDisplay("")
    root.focusList()
  }

  function close() {
    if (root.editing) root.commitEdit()
    root.deleteConfirmOpen = false
    root.opened = false
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "tiagoportfolio.scratchpad")
  }

  function focusList() {
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function loadStore(raw) {
    var parsed = Notes.parseStore(raw, Date.now(), Math.random)
    root.storeBroken = !parsed.ok
    root.storeLoaded = true
    root.notes = parsed.notes
    if (root.storeBroken) console.warn("scratchpad: " + root.storePath + " is not a valid notes file; saving is paused")
    if (root.opened) root.rebuildDisplay(root.activeRow ? root.activeRow.noteId : "")
  }

  function saveStore() {
    if (!root.storeReady || !root.storeLoaded || root.storeBroken) return false
    storeFile.setText(Notes.serialize(root.notes))
    return true
  }

  function rebuildDisplay(keepId) {
    var rows = Notes.filterNotes(root.notes, root.filterText)

    displayModel.clear()
    var keepIndex = -1
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].id === keepId) keepIndex = i
      displayModel.append({
        noteId: rows[i].id,
        title: Notes.displayTitle(rows[i]),
        preview: Notes.displayPreview(rows[i]),
        ownTitle: rows[i].title,
        fullText: rows[i].text,
        pinned: rows[i].pinned
      })
    }

    if (keepIndex >= 0) root.selectedIndex = keepIndex
    if (displayModel.count === 0) root.selectedIndex = 0
    else if (root.selectedIndex >= displayModel.count) root.selectedIndex = displayModel.count - 1
    else if (root.selectedIndex < 0) root.selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    })
  }

  function select(delta) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    if (!root.cursorActive) {
      root.cursorActive = true
      root.selectedIndex = delta < 0 ? displayModel.count - 1 : 0
    } else {
      root.selectedIndex = Math.max(0, Math.min(root.selectedIndex + delta, displayModel.count - 1))
    }
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function selectWrapping(delta) {
    if (displayModel.count === 0) return
    root.disarmPointer()
    root.cursorActive = true
    root.selectedIndex = (root.selectedIndex + delta + displayModel.count) % displayModel.count
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function selectAbsolute(index) {
    if (displayModel.count === 0) return
    root.select(index - root.selectedIndex)
  }

  function setFilter(nextFilter) {
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.cursorActive = true
    root.disarmPointer()
    root.rebuildDisplay("")
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  function toggleKeepOpen() {
    root.keepOpen = !root.keepOpen
    if (root.storeReady) settingsFile.setText(Layout.serializeSettings({ keepOpen: root.keepOpen }))
  }

  function selectedId() {
    return root.cursorActive && root.activeRow ? root.activeRow.noteId : ""
  }

  function runCopy(id, paste, osdMessage) {
    if (!id) return
    var argv = [root.copyScript]
    if (paste) argv.push("--paste")
    if (osdMessage) argv.push("--osd", osdMessage)
    argv.push(root.storePath, id)
    Quickshell.execDetached(argv)
  }

  // mode: "close" copies and closes unless keep open is on, "stay" copies and keeps the scratchpad
  // open, "paste" also pastes.
  // A paste always closes: the keys must reach the window below, not the scratchpad.
  // The card is gone once a copy closes it, so the Omarchy OSD confirms the copy instead.
  function copiedMessage(id) {
    var note = Notes.findNote(root.notes, id)
    return note && note.title ? strings.t("osd.copiedTitle").arg(note.title) : strings.t("osd.copied")
  }

  function copyNote(id, mode) {
    if (!id) return
    if (mode === "stay" || (mode === "close" && root.keepOpen)) {
      root.runCopy(id, false, "")
      root.copiedId = id
      copiedTimer.restart()
      return
    }
    root.dismiss()
    if (mode === "paste") root.runCopy(id, true, "")
    else root.runCopy(id, false, root.copiedMessage(id))
  }

  function startNew() {
    if (root.storeBroken) return
    root.editingId = ""
    root.notice = ""
    titleField.text = ""
    editor.text = ""
    root.mode = "edit"
    Qt.callLater(function() { titleField.forceActiveFocus() })
  }

  function startEdit(id) {
    var note = Notes.findNote(root.notes, id)
    if (!note || root.storeBroken) return
    root.editingId = id
    root.notice = ""
    titleField.text = note.title
    editor.text = note.text
    root.mode = "edit"
    Qt.callLater(function() {
      editor.forceActiveFocus()
      editor.cursorPosition = editor.length
    })
  }

  // Returns { id, wrote }: id is "" when nothing was kept, wrote is true when a save was started.
  function commitEdit() {
    var result = Notes.saveNote(root.notes, root.editingId, titleField.text, editor.text, Date.now(), Math.random)
    var wrote = false
    if (result.full) root.notice = strings.t("notice.full").arg(Commons.I18n.formatNumber(Notes.MAX_NOTES))
    if (result.changed) {
      root.notes = result.notes
      wrote = root.saveStore()
    }
    root.mode = "list"
    root.editingId = ""
    return { id: result.id, wrote: wrote }
  }

  function finishEdit(thenCopy) {
    var result = root.commitEdit()
    var id = result.id
    if (!id) {
      root.rebuildDisplay(root.activeRow ? root.activeRow.noteId : "")
      root.focusList()
      return
    }

    if (thenCopy) {
      var osdMessage = root.keepOpen ? "" : root.copiedMessage(id)
      // The copy script reads the store, so wait for the write that holds the new text.
      if (result.wrote) {
        root.pendingCopyId = id
        root.pendingCopyOsd = osdMessage
      } else {
        root.runCopy(id, false, osdMessage)
      }
      if (!root.keepOpen) {
        root.dismiss()
        return
      }
      root.copiedId = id
      copiedTimer.restart()
    }

    root.filterText = ""
    root.cursorActive = true
    root.rebuildDisplay(id)
    root.focusList()
  }

  function discardEdit() {
    root.mode = "list"
    root.editingId = ""
    root.focusList()
  }

  function togglePin(id) {
    if (!id || root.storeBroken) return
    root.notes = Notes.togglePinned(root.notes, id)
    root.saveStore()
    root.disarmPointer()
    root.rebuildDisplay(id)
  }

  function requestDelete() {
    if (!root.selectedId() || root.storeBroken) return
    deleteConfirm.selectedIndex = 1
    root.deleteConfirmOpen = true
  }

  function cancelDelete() {
    root.deleteConfirmOpen = false
    root.disarmPointer()
    root.focusList()
  }

  function confirmDelete() {
    var id = root.selectedId()
    root.deleteConfirmOpen = false
    if (id) {
      root.notes = Notes.removeNote(root.notes, id)
      root.saveStore()
    }
    root.disarmPointer()
    root.rebuildDisplay("")
    root.focusList()
  }

  function handleListKey(event) {
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
    var shift = (event.modifiers & Qt.ShiftModifier) !== 0

    if (event.key === Qt.Key_Escape) {
      if (root.filterText) root.setFilter("")
      else root.dismiss()
    } else if (Util.editsFilter(event, root.filterText)) {
      root.setFilter(Util.editedFilter(event, root.filterText))
    } else if (ctrl && event.key === Qt.Key_N) {
      root.startNew()
    } else if (ctrl && event.key === Qt.Key_E) {
      root.startEdit(root.selectedId())
    } else if (ctrl && event.key === Qt.Key_P) {
      root.togglePin(root.selectedId())
    } else if (ctrl && event.key === Qt.Key_K) {
      root.toggleKeepOpen()
    } else if (ctrl && event.key === Qt.Key_C) {
      root.copyNote(root.selectedId(), "stay")
    } else if (event.key === Qt.Key_Delete) {
      root.requestDelete()
    } else if (event.key === Qt.Key_Up) {
      root.selectWrapping(-1)
    } else if (event.key === Qt.Key_Down) {
      root.selectWrapping(1)
    } else if (event.key === Qt.Key_Tab) {
      root.selectWrapping(1)
    } else if (event.key === Qt.Key_Backtab) {
      root.selectWrapping(-1)
    } else if (event.key === Qt.Key_PageUp) {
      root.select(-6)
    } else if (event.key === Qt.Key_PageDown) {
      root.select(6)
    } else if (event.key === Qt.Key_Home && ctrl) {
      root.selectAbsolute(0)
    } else if (event.key === Qt.Key_End && ctrl) {
      root.selectAbsolute(displayModel.count - 1)
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (displayModel.count === 0 && root.filterText === "") root.startNew()
      else root.copyNote(root.selectedId(), shift ? "paste" : "close")
    } else if (!ctrl && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
      root.setFilter(root.filterText + event.text)
    } else {
      return false
    }
    return true
  }

  function handleEditKey(event) {
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0

    if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_S)) {
      root.finishEdit(false)
    } else if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
      root.finishEdit(true)
    } else {
      return false
    }
    return true
  }

  ListModel { id: displayModel }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  Timer {
    id: copiedTimer
    interval: 1400
    onTriggered: root.copiedId = ""
  }

  Process {
    id: cursorProbe
    command: ["hyprctl", "cursorpos", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.cursorPoint = Layout.parseCursor(text)
        root.placed = true
      }
    }
  }

  // Without hyprctl the card still appears, centred.
  Timer {
    id: placeFallback
    interval: 250
    onTriggered: root.placed = true
  }

  Process {
    id: prepareStore
    command: ["mkdir", "-p", root.storeDir]
    onExited: root.storeReady = true
  }

  Component.onCompleted: prepareStore.running = true

  FileView {
    id: storeFile
    path: root.storeReady ? root.storePath : ""
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadStore(text())
    onLoadFailed: function(error) {
      if (error === FileViewError.FileNotFound) {
        root.loadStore("[]")
      } else {
        console.warn("scratchpad: could not read " + root.storePath + ": " + error)
        root.storeBroken = true
        root.storeLoaded = true
      }
    }
    onFileChanged: reload()
    onSaved: {
      if (!root.pendingCopyId) return
      root.runCopy(root.pendingCopyId, false, root.pendingCopyOsd)
      root.pendingCopyId = ""
      root.pendingCopyOsd = ""
    }
    onSaveFailed: function(error) {
      console.warn("scratchpad: could not save " + root.storePath + ": " + error)
      root.pendingCopyId = ""
    }
  }

  FileView {
    id: settingsFile
    path: root.storeReady ? root.settingsPath : ""
    atomicWrites: true
    printErrors: false
    onLoaded: root.keepOpen = Layout.parseSettings(text()).keepOpen
  }

  // The overlay covers only the monitor it opened on; these dim the other monitors and
  // catch a click there so it still counts as clicking outside the card.
  Variants {
    model: root.opened && !root.keepOpen ? Quickshell.screens : []

    PanelWindow {
      required property var modelData

      screen: modelData
      visible: root.opened && !!panel.targetScreen && modelData.name !== panel.targetScreen.name
      anchors { top: true; left: true; bottom: true; right: true }
      color: root.scrim
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "tiagoportfolio-scratchpad-outside"

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.dismiss()
      }
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    // Exclusive focus would make Hyprland drop pointer input on every other surface,
    // including the catchers on the other monitors.
    shownKeyboardFocus: WlrKeyboardFocus.OnDemand
    WlrLayershell.namespace: "tiagoportfolio-scratchpad"
    mask: root.keepOpen ? cardRegion : null

    property Region cardRegion: Region { item: card }

    Rectangle {
      anchors.fill: parent
      visible: !root.keepOpen
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      enabled: !root.keepOpen
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      x: root.cardOrigin.x
      y: root.cardOrigin.y
      opacity: root.placed ? 1 : 0
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        z: root.deleteConfirmOpen ? 20 : 0
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.deleteConfirmOpen) {
            if (deleteConfirm.handleKey(event)) event.accepted = true
            return
          }
          if (!root.editing && root.handleListKey(event)) event.accepted = true
        }

        ConfirmDialog {
          id: deleteConfirm

          anchors.fill: parent
          opened: root.deleteConfirmOpen
          z: 10
          message: strings.t("delete.confirm")
          cancelText: strings.t("action.cancel")
          confirmText: strings.t("action.delete")
          background: root.background
          foreground: root.foreground
          scrim: root.scrim
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.fontFamily
          cornerRadius: root.cornerRadius
          onCanceled: root.cancelDelete()
          onConfirmed: root.confirmDelete()
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Item {
          width: parent.width
          height: root.headerHeight

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: headerCount.visible ? headerCount.left : keepOpenButton.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: {
              if (root.editing) return root.editingId ? strings.t("header.edit") : strings.t("header.new")
              return root.filterText || strings.t("header.search")
            }
            color: root.foreground
            opacity: root.editing || root.filterText ? 1 : 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }

          Text {
            id: headerCount
            textFormat: Text.PlainText
            anchors.right: keepOpenButton.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.editing && root.notes.length > 0
            text: strings.tn("header.count", root.notes.length).arg(Commons.I18n.formatNumber(root.notes.length))
            color: root.foreground
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Button {
            id: keepOpenButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconText: root.keepOpen ? "󰈈" : "󰛐"
            tooltipText: root.keepOpen ? strings.t("action.stopKeepingOpen") : strings.t("action.keepOpen")
            foreground: root.keepOpen ? root.selectedText : root.foreground
            fontFamily: root.fontFamily
            onClicked: root.toggleKeepOpen()
          }
        }

        Item {
          id: body
          width: parent.width
          height: parent.height - root.headerHeight - root.footerHeight - root.contentSpacing * 2

          Item {
            id: listPane
            width: {
              if (!root.keepOpen) return Math.round(parent.width * 0.42)
              return root.editing ? 0 : parent.width
            }
            visible: width > 0
            height: parent.height
            clip: true

            ListView {
              id: resultList
              anchors.fill: parent
              anchors.rightMargin: root.keepOpen ? 0 : root.contentMargin
              model: displayModel
              clip: true
              spacing: Style.space(4)
              boundsBehavior: Flickable.StopAtBounds

              delegate: Rectangle {
                id: row
                required property int index
                required property string noteId
                required property string title
                required property string preview
                required property bool pinned

                readonly property bool hasCursor: root.cursorActive && index === root.selectedIndex
                readonly property bool justCopied: root.copiedId === noteId

                width: ListView.view.width
                height: root.rowHeight
                radius: root.cornerRadius
                color: hasCursor ? root.selectedBackground : "transparent"
                opacity: root.editing && !hasCursor ? 0.5 : 1

                Text {
                  id: pinGlyph
                  textFormat: Text.PlainText
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(12)
                  anchors.verticalCenter: parent.verticalCenter
                  visible: row.pinned || row.justCopied
                  text: row.justCopied ? strings.t("row.copied") : "󰐃"
                  color: root.selectedText
                  font.family: root.fontFamily
                  font.pixelSize: row.justCopied ? Style.font.body : Style.font.title
                }

                Column {
                  anchors.left: parent.left
                  anchors.right: pinGlyph.visible ? pinGlyph.left : parent.right
                  anchors.leftMargin: Style.space(12)
                  anchors.rightMargin: Style.space(12)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    text: row.title
                    color: row.hasCursor ? root.selectedText : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    visible: row.preview !== ""
                    text: row.preview
                    color: root.foreground
                    opacity: 0.62
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  enabled: !root.editing
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onPositionChanged: function(mouse) {
                    root.selectFromPointer(row.index, row, mouse)
                  }
                  onClicked: {
                    root.cursorActive = true
                    root.selectedIndex = row.index
                    root.copyNote(row.noteId, "close")
                  }
                }
              }
            }

            Column {
              anchors.centerIn: parent
              width: parent.width - 2 * root.contentMargin
              spacing: Style.space(8)
              visible: displayModel.count === 0 && !root.editing

              Text {
                textFormat: Text.PlainText
                text: "󰎞"
                color: root.selectedText
                opacity: 0.8
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge
                horizontalAlignment: Text.AlignHCenter
                width: parent.width
              }

              Text {
                textFormat: Text.PlainText
                text: {
                  if (root.storeBroken) return strings.t("empty.broken")
                  if (root.notes.length === 0) return strings.t("empty.none")
                  return strings.t("empty.noMatches").arg(root.filterText)
                }
                color: root.foreground
                opacity: 0.7
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                horizontalAlignment: Text.AlignHCenter
                width: parent.width
                wrapMode: Text.Wrap
              }

              Text {
                textFormat: Text.PlainText
                visible: !root.storeBroken && root.notes.length === 0
                text: strings.t("empty.hint")
                color: root.foreground
                opacity: 0.5
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                horizontalAlignment: Text.AlignHCenter
                width: parent.width
                wrapMode: Text.Wrap
              }
            }
          }

          Item {
            id: detailPane
            readonly property int inset: root.keepOpen ? 0 : root.contentMargin

            anchors.left: listPane.right
            width: parent.width - listPane.width
            visible: width > 0
            height: parent.height
            clip: true

            Rectangle {
              visible: !root.keepOpen
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Style.normalBorderWidth
              color: Util.alpha(root.border, 0.28)
            }

            Flickable {
              id: previewFlick
              anchors.fill: parent
              anchors.leftMargin: detailPane.inset
              visible: !root.editing && !!root.activeRow
              contentHeight: previewColumn.implicitHeight
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              Column {
                id: previewColumn
                width: previewFlick.width
                spacing: root.contentSpacing

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  visible: !!root.activeRow && root.activeRow.ownTitle !== ""
                  text: root.activeRow ? root.activeRow.ownTitle : ""
                  color: root.selectedText
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                  wrapMode: Text.Wrap
                }

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: root.activeRow ? root.activeRow.fullText : ""
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                  wrapMode: Text.Wrap
                }
              }
            }

            TextField {
              id: titleField
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: detailPane.inset
              visible: root.editing
              placeholderText: strings.t("editor.titlePlaceholder")
              foreground: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              maximumLength: 120

              Keys.priority: Keys.BeforeItem
              Keys.onPressed: function(event) {
                if (!root.editing) return
                if (root.handleEditKey(event)) {
                  event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                  editor.forceActiveFocus()
                  event.accepted = true
                }
              }
            }

            ScrollView {
              id: editorScroll
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: titleField.bottom
              anchors.bottom: parent.bottom
              anchors.leftMargin: detailPane.inset
              anchors.topMargin: root.contentSpacing
              visible: root.editing

              TextArea {
                id: editor
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                placeholderText: strings.t("editor.placeholder")
                placeholderTextColor: Util.alpha(root.foreground, 0.45)
                color: root.foreground
                selectionColor: Style.selectionFillFor(root.foreground, Commons.Color.accent)
                selectedTextColor: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                padding: 0
                background: null
                persistentSelection: true

                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function(event) {
                  if (!root.editing) return
                  if (root.handleEditKey(event)) {
                    event.accepted = true
                  } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier)) || (event.key === Qt.Key_Up && editor.cursorPosition === 0)) {
                    titleField.forceActiveFocus()
                    event.accepted = true
                  }
                }
              }
            }
          }
        }

        Item {
          width: parent.width
          height: root.footerHeight

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: actions.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: {
              if (root.notice) return root.notice
              if (root.storeBroken) return strings.t("notice.broken").arg(root.storePath)
              if (root.editing) return strings.t("hint.edit")
              return root.keepOpen ? strings.t("hint.keepOpen") : strings.t("hint.list")
            }
            color: root.notice || root.storeBroken ? root.selectedText : root.foreground
            opacity: root.notice || root.storeBroken ? 1 : 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }

          Row {
            id: actions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Button {
              visible: root.editing
              text: strings.t("action.discard")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.discardEdit()
            }

            Button {
              visible: root.editing
              text: strings.t("action.save")
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: root.finishEdit(false)
            }

            Button {
              visible: !root.editing && !!root.activeRow
              iconText: "󰐃"
              tooltipText: root.activeRow && root.activeRow.pinned ? strings.t("action.unpin") : strings.t("action.pin")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.togglePin(root.selectedId())
            }

            Button {
              visible: !root.editing && !!root.activeRow
              iconText: "󰆴"
              tooltipText: strings.t("action.delete")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.requestDelete()
            }

            Button {
              visible: !root.editing && !!root.activeRow
              iconText: "󰏫"
              tooltipText: strings.t("action.edit")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.startEdit(root.selectedId())
            }

            Button {
              visible: !root.editing && !!root.activeRow
              iconText: "󰆏"
              tooltipText: strings.t("action.copy")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.copyNote(root.selectedId(), "stay")
            }

            Button {
              visible: !root.editing && !root.storeBroken
              iconText: "󰐕"
              text: strings.t("action.new")
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: root.startNew()
            }
          }
        }
      }
    }
  }
}

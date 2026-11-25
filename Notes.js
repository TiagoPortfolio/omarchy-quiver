.pragma library

var STORE_VERSION = 1
var MAX_NOTES = 500
var MAX_TEXT_LENGTH = 65536
var MAX_TITLE_LENGTH = 120
var MAX_PREVIEW_LENGTH = 160
var ID_PATTERN = /^[a-z0-9]{1,40}$/

function isPlainObject(value) {
  return !!value && typeof value === "object" && !(value instanceof Array)
}

function normalizedText(value) {
  if (typeof value !== "string") return ""
  return value.replace(/\r\n?/g, "\n").slice(0, MAX_TEXT_LENGTH)
}

function normalizedTitle(value) {
  if (typeof value !== "string") return ""
  return value.replace(/\s+/g, " ").trim().slice(0, MAX_TITLE_LENGTH)
}

function timestamp(value) {
  return typeof value === "number" && isFinite(value) && value >= 0 ? Math.floor(value) : 0
}

function makeId(now, random) {
  var suffix = Math.floor(random * 2176782336).toString(36)
  while (suffix.length < 6) suffix = "0" + suffix
  return Math.max(0, Math.floor(now)).toString(36) + suffix
}

function parseStore(raw, now, random) {
  var data
  try {
    data = JSON.parse(String(raw || ""))
  } catch (e) {
    return { notes: [], ok: false }
  }

  var entries = data instanceof Array ? data : (isPlainObject(data) && data.notes instanceof Array ? data.notes : null)
  if (!entries) return { notes: [], ok: false }

  var seen = {}
  var notes = []
  for (var i = 0; i < entries.length && notes.length < MAX_NOTES; i++) {
    var entry = entries[i]
    var text = normalizedText(typeof entry === "string" ? entry : (isPlainObject(entry) ? entry.text : ""))
    if (text.trim() === "") continue

    var id = isPlainObject(entry) && typeof entry.id === "string" && ID_PATTERN.test(entry.id) ? entry.id : ""
    // Hand-written or merged files can repeat or omit ids; a fresh one keeps every note addressable.
    while (id === "" || seen[id]) id = makeId(now, random())
    seen[id] = true

    var created = timestamp(isPlainObject(entry) ? entry.created : 0)
    notes.push({
      id: id,
      title: normalizedTitle(isPlainObject(entry) ? entry.title : ""),
      text: text,
      pinned: isPlainObject(entry) && entry.pinned === true,
      created: created,
      updated: Math.max(created, timestamp(isPlainObject(entry) ? entry.updated : 0))
    })
  }

  return { notes: notes, ok: true }
}

function serialize(notes) {
  return JSON.stringify({ version: STORE_VERSION, notes: notes }, null, 2) + "\n"
}

function clip(text, max) {
  return text.length > max ? text.slice(0, max - 1) + "…" : text
}

function titleOf(text) {
  var lines = normalizedText(text).split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (line !== "") return clip(line, MAX_TITLE_LENGTH)
  }
  return ""
}

function previewOf(text) {
  var body = normalizedText(text).replace(/^\s*\S[^\n]*\n?/, "")
  return clip(body.replace(/\s+/g, " ").trim(), MAX_PREVIEW_LENGTH)
}

// A note without its own title borrows its first line, so its preview skips that line.
function displayTitle(note) {
  return note.title || titleOf(note.text)
}

function displayPreview(note) {
  if (!note.title) return previewOf(note.text)
  return clip(normalizedText(note.text).replace(/\s+/g, " ").trim(), MAX_PREVIEW_LENGTH)
}

function sortNotes(notes) {
  return notes.slice().sort(function(a, b) {
    if (a.pinned !== b.pinned) return a.pinned ? -1 : 1
    if (a.updated !== b.updated) return b.updated - a.updated
    return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)
  })
}

function filterNotes(notes, query) {
  var tokens = String(query || "").toLowerCase().split(/\s+/).filter(function(token) { return token !== "" })
  var sorted = sortNotes(notes)
  if (tokens.length === 0) return sorted
  return sorted.filter(function(note) {
    var haystack = (note.title + "\n" + note.text).toLowerCase()
    for (var i = 0; i < tokens.length; i++) {
      if (haystack.indexOf(tokens[i]) < 0) return false
    }
    return true
  })
}

function indexOfId(notes, id) {
  for (var i = 0; i < notes.length; i++) {
    if (notes[i].id === id) return i
  }
  return -1
}

function findNote(notes, id) {
  var index = indexOfId(notes, id)
  return index < 0 ? null : notes[index]
}

// An empty body never deletes: deleting is its own confirmed action, so a stray
// select-all + backspace cannot lose a note. The body is what gets copied, so a
// title alone is not a note.
function saveNote(notes, id, rawTitle, rawText, now, random) {
  var title = normalizedTitle(rawTitle)
  var text = normalizedText(rawText)
  var index = indexOfId(notes, id)

  if (text.trim() === "") return { notes: notes, id: index < 0 ? "" : id, changed: false }

  if (index >= 0) {
    if (notes[index].text === text && notes[index].title === title) return { notes: notes, id: id, changed: false }
    var updated = notes.slice()
    updated[index] = {
      id: id,
      title: title,
      text: text,
      pinned: notes[index].pinned,
      created: notes[index].created,
      updated: Math.max(notes[index].created, Math.floor(now))
    }
    return { notes: updated, id: id, changed: true }
  }

  if (notes.length >= MAX_NOTES) return { notes: notes, id: "", changed: false, full: true }

  var newId = makeId(now, random())
  while (indexOfId(notes, newId) >= 0) newId = makeId(now, random())
  var created = Math.floor(now)
  return {
    notes: notes.concat([{ id: newId, title: title, text: text, pinned: false, created: created, updated: created }]),
    id: newId,
    changed: true
  }
}

function removeNote(notes, id) {
  return notes.filter(function(note) { return note.id !== id })
}

function togglePinned(notes, id) {
  return notes.map(function(note) {
    if (note.id !== id) return note
    return { id: note.id, title: note.title, text: note.text, pinned: !note.pinned, created: note.created, updated: note.updated }
  })
}

if (typeof module !== "undefined") {
  module.exports = {
    MAX_NOTES: MAX_NOTES,
    MAX_TEXT_LENGTH: MAX_TEXT_LENGTH,
    makeId: makeId,
    parseStore: parseStore,
    serialize: serialize,
    titleOf: titleOf,
    previewOf: previewOf,
    displayTitle: displayTitle,
    displayPreview: displayPreview,
    sortNotes: sortNotes,
    filterNotes: filterNotes,
    findNote: findNote,
    saveNote: saveNote,
    removeNote: removeNote,
    togglePinned: togglePinned
  }
}

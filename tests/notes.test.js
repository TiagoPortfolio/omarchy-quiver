const test = require("node:test")
const assert = require("node:assert/strict")
const Notes = require("./load")("Notes.js")

const NOW = 1764000000000

function sequence(...values) {
  let index = 0
  return () => values[index++ % values.length]
}

function note(id, text, extra) {
  return Object.assign({ id, title: "", text, pinned: false, created: 1, updated: 1 }, extra)
}

test("parseStore reads the versioned store", () => {
  const raw = JSON.stringify({ version: 1, notes: [note("a1", "Hello", { pinned: true, created: 5, updated: 9 })] })
  assert.deepEqual(Notes.parseStore(raw, NOW, Math.random), {
    ok: true,
    notes: [{ id: "a1", title: "", text: "Hello", pinned: true, created: 5, updated: 9 }]
  })
})

test("parseStore accepts a hand-written list of strings", () => {
  const parsed = Notes.parseStore(JSON.stringify(["First prompt", "Second\r\nprompt"]), NOW, sequence(0.1, 0.2))
  assert.equal(parsed.ok, true)
  assert.deepEqual(parsed.notes.map((n) => n.text), ["First prompt", "Second\nprompt"])
  assert.equal(new Set(parsed.notes.map((n) => n.id)).size, 2)
})

test("parseStore reports malformed files so they are never overwritten", () => {
  for (const raw of ["", "{", "42", "{\"notes\": 3}", "null"]) {
    assert.equal(Notes.parseStore(raw, NOW, Math.random).ok, false, raw)
  }
})

test("parseStore drops empty notes, repairs bad or repeated ids and bad timestamps", () => {
  const raw = JSON.stringify([
    note("dup", "one"),
    note("dup", "two"),
    note("BAD ID!", "three"),
    { text: "   " },
    { id: "ok", text: "four", created: -3, updated: "yesterday", pinned: "yes" }
  ])
  const parsed = Notes.parseStore(raw, NOW, sequence(0.3, 0.4, 0.5))
  const ids = parsed.notes.map((n) => n.id)
  assert.deepEqual(parsed.notes.map((n) => n.text), ["one", "two", "three", "four"])
  assert.equal(new Set(ids).size, 4)
  ids.forEach((id) => assert.match(id, /^[a-z0-9]{1,40}$/))
  assert.deepEqual(parsed.notes[3], { id: "ok", title: "", text: "four", pinned: false, created: 0, updated: 0 })
})

test("parseStore caps the number and size of notes", () => {
  const many = Array.from({ length: Notes.MAX_NOTES + 20 }, (_, i) => "note " + i)
  assert.equal(Notes.parseStore(JSON.stringify(many), NOW, Math.random).notes.length, Notes.MAX_NOTES)
  const huge = Notes.parseStore(JSON.stringify(["x".repeat(Notes.MAX_TEXT_LENGTH + 10)]), NOW, Math.random)
  assert.equal(huge.notes[0].text.length, Notes.MAX_TEXT_LENGTH)
})

test("serialize round-trips through parseStore", () => {
  const notes = [note("a", "Line one\nLine two", { pinned: true }), note("b", "<b>markup</b> stays text")]
  assert.deepEqual(Notes.parseStore(Notes.serialize(notes), NOW, Math.random).notes, notes)
})

test("titleOf uses the first non-empty line and previewOf the rest", () => {
  const text = "\n\n  Review the MR  \nCheck the pipeline\n\nthen   merge"
  assert.equal(Notes.titleOf(text), "Review the MR")
  assert.equal(Notes.previewOf(text), "Check the pipeline then merge")
  assert.equal(Notes.previewOf("Only a title"), "")
  assert.equal(Notes.titleOf("y".repeat(500)).length, 120)
})

test("sortNotes puts pinned notes first, then the most recently updated", () => {
  const notes = [note("old", "a", { updated: 1 }), note("pin", "b", { pinned: true, updated: 0 }), note("new", "c", { updated: 9 })]
  assert.deepEqual(Notes.sortNotes(notes).map((n) => n.id), ["pin", "new", "old"])
  assert.deepEqual(notes.map((n) => n.id), ["old", "pin", "new"], "input is not mutated")
})

test("filterNotes needs every word, in any order and case", () => {
  const notes = [note("a", "Give me a handoff prompt"), note("b", "Review this MR"), note("c", "Handoff the review")]
  assert.deepEqual(Notes.filterNotes(notes, "  HANDOFF   review ").map((n) => n.id), ["c"])
  assert.deepEqual(Notes.filterNotes(notes, "").length, 3)
  assert.deepEqual(Notes.filterNotes(notes, "missing"), [])
})

test("saveNote creates a note with a fresh id", () => {
  const result = Notes.saveNote([], "", "  Standup\n", "Daily standup prompt", NOW, sequence(0.5))
  assert.equal(result.changed, true)
  assert.deepEqual(result.notes, [{ id: result.id, title: "Standup", text: "Daily standup prompt", pinned: false, created: NOW, updated: NOW }])
})

test("saveNote updates text but keeps pinned and created", () => {
  const notes = [note("a", "before", { pinned: true, created: 3, updated: 3 })]
  const result = Notes.saveNote(notes, "a", "", "after", NOW, Math.random)
  assert.deepEqual(result.notes, [{ id: "a", title: "", text: "after", pinned: true, created: 3, updated: NOW }])
  assert.equal(notes[0].text, "before", "input is not mutated")
})

test("saveNote ignores unchanged and empty text instead of deleting", () => {
  const notes = [note("a", "same")]
  assert.equal(Notes.saveNote(notes, "a", "", "same", NOW, Math.random).changed, false)
  const emptied = Notes.saveNote(notes, "a", "kept title", "   \n ", NOW, Math.random)
  assert.equal(emptied.changed, false)
  assert.equal(emptied.notes, notes)
  assert.deepEqual(Notes.saveNote([], "", "Title only", "", NOW, Math.random), { notes: [], id: "", changed: false })
})

test("saveNote refuses a new note once the scratchpad is full", () => {
  const full = Array.from({ length: Notes.MAX_NOTES }, (_, i) => note("n" + i, "x"))
  const result = Notes.saveNote(full, "", "", "one more", NOW, Math.random)
  assert.equal(result.full, true)
  assert.equal(result.changed, false)
  assert.equal(result.notes.length, Notes.MAX_NOTES)
})

test("saveNote never reuses an existing id", () => {
  const taken = Notes.makeId(NOW, 0.25)
  const result = Notes.saveNote([note(taken, "x")], "", "", "y", NOW, sequence(0.25, 0.75))
  assert.notEqual(result.id, taken)
})

test("removeNote and togglePinned only touch the given note", () => {
  const notes = [note("a", "1"), note("b", "2")]
  assert.deepEqual(Notes.removeNote(notes, "a").map((n) => n.id), ["b"])
  const pinned = Notes.togglePinned(notes, "b")
  assert.deepEqual(pinned.map((n) => n.pinned), [false, true])
  assert.equal(pinned[1].updated, 1, "pinning is not an edit")
  assert.equal(notes[1].pinned, false, "input is not mutated")
})

test("parseStore keeps a title on one line and within its limit", () => {
  const raw = JSON.stringify([{ id: "a", title: "  Code\n  review  ", text: "body" }, { id: "b", title: 7, text: "body" }, { id: "c", title: "t".repeat(300), text: "body" }])
  const notes = Notes.parseStore(raw, NOW, Math.random).notes
  assert.deepEqual(notes.map((n) => n.title.length > 20 ? n.title.length : n.title), ["Code review", "", 120])
})

test("a note with its own title shows it and previews the whole body", () => {
  const titled = note("a", "First line\nsecond   line", { title: "Handoff" })
  assert.equal(Notes.displayTitle(titled), "Handoff")
  assert.equal(Notes.displayPreview(titled), "First line second line")
  const untitled = note("b", "First line\nsecond line")
  assert.equal(Notes.displayTitle(untitled), "First line")
  assert.equal(Notes.displayPreview(untitled), "second line")
})

test("saveNote treats a title-only edit as a change and keeps the body", () => {
  const notes = [note("a", "body", { title: "Old" })]
  const renamed = Notes.saveNote(notes, "a", "New", "body", NOW, Math.random)
  assert.equal(renamed.changed, true)
  assert.deepEqual(renamed.notes[0], { id: "a", title: "New", text: "body", pinned: false, created: 1, updated: NOW })
  assert.equal(Notes.saveNote(notes, "a", "Old", "body", NOW, Math.random).changed, false)
})

test("search matches the title as well as the body", () => {
  const notes = [note("a", "Give me a prompt", { title: "Handoff" }), note("b", "Review this MR")]
  assert.deepEqual(Notes.filterNotes(notes, "handoff prompt").map((n) => n.id), ["a"])
})

test("pinning keeps the title", () => {
  assert.equal(Notes.togglePinned([note("a", "x", { title: "T" })], "a")[0].title, "T")
})

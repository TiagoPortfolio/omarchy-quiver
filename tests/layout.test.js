const test = require("node:test")
const assert = require("node:assert/strict")
const load = require("./load")

const Layout = load("Layout.js")

const card = { width: 400, height: 300 }
const area = { width: 1440, height: 900 }
const anchor = { x: 60, y: 80 }
const margin = 10

test("parseCursor reads hyprctl cursorpos output", () => {
  assert.deepEqual(Layout.parseCursor('{\n  "x": 1283,\n  "y": 1501\n}\n'), { x: 1283, y: 1501 })
})

test("parseCursor rejects output without a usable position", () => {
  for (const raw of ["", "not json", "null", "[]", '{"x": 1}', '{"x": "1", "y": 2}', '{"x": null, "y": 2}']) {
    assert.equal(Layout.parseCursor(raw), null, raw)
  }
})

test("cardOrigin puts the anchor point under the cursor", () => {
  assert.deepEqual(Layout.cardOrigin({ x: 500, y: 400 }, anchor, card, area, margin), { x: 440, y: 320 })
})

test("cardOrigin keeps the card inside the area near each edge", () => {
  assert.deepEqual(Layout.cardOrigin({ x: 5, y: 5 }, anchor, card, area, margin), { x: 10, y: 10 })
  assert.deepEqual(Layout.cardOrigin({ x: 1435, y: 895 }, anchor, card, area, margin), { x: 1030, y: 590 })
})

test("cardOrigin centres the card without a cursor on this area", () => {
  const centred = { x: 520, y: 300 }
  assert.deepEqual(Layout.cardOrigin(null, anchor, card, area, margin), centred)
  assert.deepEqual(Layout.cardOrigin({ x: -1, y: 400 }, anchor, card, area, margin), centred)
  assert.deepEqual(Layout.cardOrigin({ x: 500, y: 900 }, anchor, card, area, margin), centred)
})

test("cardOrigin centres a card too large to fit inside the margins", () => {
  const big = { width: 1430, height: 300 }
  assert.deepEqual(Layout.cardOrigin({ x: 500, y: 400 }, anchor, big, area, margin), { x: 5, y: 320 })
})

test("settings default to closing after a copy", () => {
  for (const raw of ["", "{", "null", "[]", '{"keepOpen": "true"}', '{"keepOpen": 1}']) {
    assert.deepEqual(Layout.parseSettings(raw), { keepOpen: false }, raw)
  }
  assert.deepEqual(Layout.parseSettings('{"keepOpen": true}'), { keepOpen: true })
})

test("settings round-trip through serializeSettings", () => {
  for (const keepOpen of [true, false]) {
    assert.deepEqual(Layout.parseSettings(Layout.serializeSettings({ keepOpen })), { keepOpen })
  }
})

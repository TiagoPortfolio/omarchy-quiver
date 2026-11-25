const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")

const root = path.join(__dirname, "..")
const qml = fs.readFileSync(path.join(root, "Scratchpad.qml"), "utf8")
const catalogs = fs.readdirSync(path.join(root, "i18n")).filter((f) => f.endsWith(".json"))
const english = JSON.parse(fs.readFileSync(path.join(root, "i18n", "en.json"), "utf8"))

// Note text is user data: a Text left on AutoText would render markup such as <img src=...> and load it.
test("every Text element renders plain text", () => {
  const blocks = qml.split(/\n\s*Text \{/).slice(1)
  assert.ok(blocks.length > 0)
  blocks.forEach((block, i) => {
    const body = block.slice(0, block.search(/\n\s*\}/))
    assert.match(body, /textFormat: Text\.PlainText/, `Text block #${i + 1}`)
  })
  assert.match(qml, /TextArea \{[\s\S]*?textFormat: TextEdit\.PlainText/)
})

test("every string the QML reads exists in English", () => {
  const used = [...qml.matchAll(/strings\.tn?\("([^"]+)"/g)].map((m) => m[1])
  assert.ok(used.length > 0)
  for (const key of new Set(used)) assert.ok(key in english, key)
})

test("every catalog has exactly the English keys", () => {
  for (const file of catalogs) {
    const catalog = JSON.parse(fs.readFileSync(path.join(root, "i18n", file), "utf8"))
    assert.deepEqual(Object.keys(catalog).sort(), Object.keys(english).sort(), file)
  }
})

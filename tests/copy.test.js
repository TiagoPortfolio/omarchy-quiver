const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const os = require("node:os")
const path = require("node:path")
const { spawnSync } = require("node:child_process")

const script = path.join(__dirname, "..", "bin", "scratchpad-copy")

// Fake wl-copy and wtype record what they were given, so no real clipboard is touched.
function sandbox(notes) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "scratchpad-copy-"))
  const bin = path.join(dir, "bin")
  fs.mkdirSync(bin)
  fs.writeFileSync(path.join(bin, "wl-copy"), `#!/bin/bash\nprintf '%s\\n' "$*" > "${dir}/wl-copy.args"\ncat > "${dir}/clipboard"\n`, { mode: 0o755 })
  fs.writeFileSync(path.join(bin, "wtype"), `#!/bin/bash\nprintf '%s\\n' "$*" > "${dir}/wtype.args"\n`, { mode: 0o755 })
  fs.writeFileSync(path.join(bin, "sleep"), "#!/bin/bash\n", { mode: 0o755 })
  fs.writeFileSync(path.join(bin, "omarchy-shell"), `#!/bin/bash\n[[ -f "${dir}/clipboard" ]] || exit 3\nprintf '%s\\n' "$@" > "${dir}/osd.args"\n`, { mode: 0o755 })
  const store = path.join(dir, "notes.json")
  fs.writeFileSync(store, JSON.stringify({ version: 1, notes }))
  const run = (...args) => spawnSync(script, args, { env: { ...process.env, PATH: `${bin}:${process.env.PATH}` }, encoding: "utf8" })
  const read = (name) => (fs.existsSync(path.join(dir, name)) ? fs.readFileSync(path.join(dir, name), "utf8") : null)
  return { store, run, read }
}

test("copies the exact note text, trailing newlines and shell metacharacters included", () => {
  const text = "Line one\n$(touch /tmp/nope) `id` \"quoted\" 'single'\n\n"
  const box = sandbox([{ id: "abc123", text }, { id: "other", text: "not this" }])
  const result = box.run(box.store, "abc123")
  assert.equal(result.status, 0, result.stderr)
  assert.equal(box.read("clipboard"), text)
  assert.equal(box.read("wl-copy.args"), "--type text/plain\n")
  assert.equal(box.read("wtype.args"), null, "copy alone does not paste")
  assert.equal(box.read("osd.args"), null, "no OSD unless asked for")
})

test("--osd shows the message in the Omarchy OSD once the note is copied", () => {
  const message = 'Copied "Daily" $(id) `x`'
  const box = sandbox([{ id: "abc123", text: "hello" }])
  const result = box.run("--osd", message, box.store, "abc123")
  assert.equal(result.status, 0, result.stderr)
  assert.equal(box.read("clipboard"), "hello")
  const [target, action, payload] = box.read("osd.args").trimEnd().split("\n")
  assert.deepEqual([target, action], ["osd", "show"])
  assert.deepEqual(JSON.parse(payload), { icon: "󰆏", message, duration: "1200" })
})

test("--osd is not shown when the copy is refused", () => {
  const box = sandbox([{ id: "abc123", text: "hello" }])
  assert.notEqual(box.run("--osd", "Copied", box.store, "missing").status, 0)
  assert.equal(box.read("osd.args"), null)
})

test("--osd and --paste combine in either order", () => {
  for (const args of [["--osd", "Copied", "--paste"], ["--paste", "--osd", "Copied"]]) {
    const box = sandbox([{ id: "abc123", text: "hello" }])
    assert.equal(box.run(...args, box.store, "abc123").status, 0, args.join(" "))
    assert.equal(box.read("wtype.args"), "-M shift -k Insert -m shift\n")
    assert.match(box.read("osd.args"), /"message":"Copied"/)
  }
})

test("--paste also sends Shift+Insert to the focused window", () => {
  const box = sandbox([{ id: "abc123", text: "hello" }])
  assert.equal(box.run("--paste", box.store, "abc123").status, 0)
  assert.equal(box.read("clipboard"), "hello")
  assert.equal(box.read("wtype.args"), "-M shift -k Insert -m shift\n")
})

test("refuses unknown ids, malformed ids and missing stores without touching the clipboard", () => {
  const box = sandbox([{ id: "abc123", text: "hello" }])
  for (const args of [[box.store, "missing"], [box.store, "../etc"], [box.store, "-x"], ["/nonexistent.json", "abc123"], [box.store]]) {
    assert.notEqual(box.run(...args).status, 0, args.join(" "))
  }
  assert.equal(box.read("clipboard"), null)
})

test("refuses an id the plugin would never write, even when a hand-edited store has it", () => {
  const box = sandbox([{ id: "-n BAD", text: "hello" }])
  assert.notEqual(box.run(box.store, "-n BAD").status, 0)
  assert.equal(box.read("clipboard"), null)
})

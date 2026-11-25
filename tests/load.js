const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

// QML's .pragma directive is not JavaScript, so it is blanked before Node runs the file.
module.exports = function load(name) {
  const file = path.join(__dirname, "..", name)
  const source = fs.readFileSync(file, "utf8").replace(/^\.pragma\b.*$/gm, "")
  const scriptModule = { exports: {} }
  vm.compileFunction(source, ["module"], { filename: file })(scriptModule)
  return scriptModule.exports
}

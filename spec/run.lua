-- Runs the off-device tests. From the plugin folder: luajit spec/run.lua
package.path = "./?.lua;" .. package.path
local t = require("spec/tiny")

for _, name in ipairs({ "spec/test_browsehelpers", "spec/test_browser" }) do
    print(name)
    require(name)
end

print(string.format("\n%d passed, %d failed", t.passed, t.failed))
os.exit(t.failed == 0 and 0 or 1)

local t = require("tests.t")
local input = require("lib.input")

local function tmpfile()
  local r = rex.exec({ "mktemp" }); return (r.stdout:gsub("%s+$", ""))
end
local function append(path, s) local f = assert(io.open(path, "ab")); f:write(s); f:close() end

t.describe("input.reader", function()
  t.it("returns only keys written since the last read, mapped to names", function()
    local path = tmpfile()
    local r = input.reader(path)
    t.eq(r:read(), {})
    append(path, "a\n")
    t.eq(r:read(), { "a", "enter" })
    append(path, "\127h")
    t.eq(r:read(), { "backspace", "h" })
    t.eq(r:read(), {})
  end)

  t.it("drops arrow-key escape sequences instead of reading them as letters", function()
    local path = tmpfile()
    local r = input.reader(path)
    append(path, "\27[Ab")
    t.eq(r:read(), { "b" })
  end)

  t.it("returns nothing while the key file does not exist yet", function()
    t.eq(input.reader("/nonexistent/rex-tutor-keys"):read(), {})
  end)
end)

-- CHANGELOG.md is what the project page on vimninja.com shows, so it keeps one shape and is never behind.
local t = require("tests.t")
local changelog = require("tools.site.changelog")

t.describe("CHANGELOG.md", function()
  local f = assert(io.open(rex.root .. "/CHANGELOG.md", "rb")); local text = f:read("*a"); f:close()
  local list = changelog.parse(text)
  t.it("starts with this version, newest first, every one dated with something to say", function()
    t.eq(list[1].version, require("lib.version"))
    for i, r in ipairs(list) do
      t.ok(r.date:match("^%d%d%d%d%-%d%d%-%d%d$"), r.version)
      t.ok(#r.changes > 0, r.version .. " says nothing")
      if i > 1 then t.ok(require("lib.news").older(r.version, list[i - 1].version) and r.date <= list[i - 1].date, "order: " .. r.version) end
    end
    t.eq(list[#list].version, "1.0.0")
  end)
  t.it("joins wrapped lines into one change", function()
    local one = changelog.parse("# C\n\n## 2.0.0 (2027-01-02)\n\n- One\n  thing.\n- Two.\n")
    t.eq(one, { { version = "2.0.0", date = "2027-01-02", changes = { "One thing.", "Two." } } })
  end)
end)

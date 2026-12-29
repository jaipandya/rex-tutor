-- A chapter's opening screen says where it sits in the course: its part, the part's chapters
-- (done, this one, to come) and how far through the whole course the learner is.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")
local index = require("chapters.index")

local function setup(id, done)
  local f = fake.new(); local s = store_mod.default(); s.chapter = id
  for _, c in ipairs(done or {}) do s.stars[c] = 1; s.done_chapters[#s.done_chapters + 1] = c end
  local d = driver.new({ io = f, store = s, chapters = index.load(), save = function() end, now = function() return 0 end })
  d:start()
  return d
end

t.describe("course progress on a chapter's first screen", function()
  t.it("names the part, lists its chapters, and counts the course", function()
    local done = { "express", "01-panes", "02-tabs", "03-palette", "03b-copy", "tier1-boss", "04-sessions", "05-running", "06-floating",
      "tier2-boss", "07-server", "08-everywhere" }
    local d = setup("09-agents", done)
    local m = d:model()
    t.eq(m.mode, "intro")
    t.eq(m.course.part, 3); t.eq(m.course.parts, 4); t.eq(m.course.name, "Rex everywhere")
    t.eq(m.course.done, 12); t.eq(m.course.total, 19)
    local text = render.strip(render.screen(m, 48, 60))
    t.ok(text:find("Rex everywhere", 1, true) and text:find("Part 3 of 4", 1, true), text)
    t.ok(text:find("✓ The server", 1, true) and text:find("▸ Agents", 1, true) and text:find("about 8 min", 1, true), text)
    t.ok(text:find("12 of 19 chapters done", 1, true), text)
  end)

  t.it("every chapter's first screen fits 48 columns", function()
    for _, ch in ipairs(index.load()) do
      local d = setup(ch.id)
      for line in (render.strip(render.screen(d:model(), 48)) .. "\n"):gmatch("(.-)\n") do
        t.ok(render.width(line) <= 48, ch.id .. ": " .. line)
      end
    end
  end)
end)

t.describe("how long a chapter took", function()
  local fake2 = require("tests.fake_rex")
  t.it("is timed from Start to the end in one sitting, shown when it's done, and saved", function()
    local clock = 0
    local ch = { id = "01-test", tier = 1, title = "T", minutes = 5, intro = { "Hi" }, fixture = {}, quiz = {},
      steps = { { id = "a", kind = "a", title = "A", app = "⌘/", why = "w", hint = "h", self_report = true } } }
    local f = fake2.new(); local s = store_mod.default(); s.chapter = "01-test"
    local logged = {}
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return clock end,
      log = function(l) logged[#logged + 1] = l end })
    d:start()
    clock = 100; d:key("enter")         -- Start
    clock = 100 + 7 * 60; d:key("enter") -- the step, 7 minutes later
    local m = d:model()
    t.eq(m.mode, "celebrate"); t.eq(m.took, 7 * 60)
    t.ok(render.strip(render.screen(m, 48, 40)):find("Done in 7 minutes", 1, true))
    t.eq(s.timings["01-test"], 7 * 60)
    local seen = false
    for _, l in ipairs(logged) do if l:find("01-test", 1, true) and l:find("420", 1, true) then seen = true end end
    t.ok(seen, "logged with the estimate")
  end)
end)

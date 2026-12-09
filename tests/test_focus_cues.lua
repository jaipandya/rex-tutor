-- Where are your keys going? The tutor's window asks the terminal to report focus (CSI ?1004h),
-- so it knows when it has the keyboard. When a screen needs a key from the tutor and it doesn't
-- have focus, it says "click here"; when a task needs your pane and the tutor has focus, it says
-- "click your pane". Both cues fill rows that are already there: nothing moves.
local t = require("tests.t")
local input = require("lib.input")
local render = require("lib.render")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")

local function tmpfile()
  local p = os.tmpname()
  return p
end

local function rows(m, w) local out = {}; for l in (render.strip(render.screen(m, w or 48, 30)) .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l end; return out end
local function has(m, text) return render.strip(render.screen(m, 48, 30)):find(text, 1, true) ~= nil end
local function count(m) return #rows(m) end

local base = { chapter_title = "Panes", steps_done = 1, steps_total = 4 }
local function with(extra) local m = {}; for k, v in pairs(base) do m[k] = v end; for k, v in pairs(extra) do m[k] = v end; return m end
local PANE_STEP = { id = "split", title = "Split this pane", app = "⌘D", why = "w", pass = function() return false end }
local CONFIRM_STEP = { id = "look", title = "Look at your sessions", app = "⌘K", why = "w", self_report = true }

t.describe("focus reports", function()
  t.it("the reader turns focus reports into focus_in and focus_out, and keeps ordinary keys", function()
    local p = tmpfile()
    local f = io.open(p, "wb"); f:write("a\27[Ib\27[O\n"); f:close()
    local r = input.reader(p)
    t.eq(table.concat(r:read(), ","), "a,focus_in,b,focus_out,enter")
    os.remove(p)
  end)

  t.it("a report split across two reads still arrives whole", function()
    local p = tmpfile()
    local f = io.open(p, "wb"); f:write("x\27["); f:close()
    local r = input.reader(p)
    t.eq(table.concat(r:read(), ","), "x")
    f = io.open(p, "ab"); f:write("I"); f:close()
    t.eq(table.concat(r:read(), ","), "focus_in")
    os.remove(p)
  end)

  t.it("the tutor's window asks the terminal for focus reports", function()
    local cmd = input.viewer_command("/k", "/s", "/q")
    t.ok(cmd[3]:find("?1004h", 1, true), cmd[3])
  end)

  t.it("the driver tracks focus without treating it as a key, and a fresh window starts unfocused", function()
    local f = fake.new(); local s = store_mod.default()
    local ch = { id = "01-test", tier = 1, title = "T", intro = { "Hi" }, fixture = {}, steps = { CONFIRM_STEP }, quiz = {} }
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start()
    t.eq(d:model().focused, false)
    d:key("focus_in")
    t.eq(d:model().focused, true); t.eq(d:model().mode, "intro", "not a key press")
    d:key("focus_out")
    t.eq(d:model().focused, false)
    d:key("m")
    t.eq(d:model().focused, true, "a key proves the tutor has focus")
  end)

  t.it("handing focus back to the learner's pane leaves the tutor unfocused", function()
    local f = fake.new(); local s = store_mod.default()
    local ch = { id = "01-test", tier = 1, title = "T", intro = { "Hi" }, fixture = {}, steps = { PANE_STEP }, quiz = {} }
    local d = driver.new({ io = f, store = s, chapters = { ch }, save = function() end, now = function() return 0 end,
      viewer = { command = { "sh" } } })
    d:start(); d:key("focus_in"); d:key("enter")
    t.eq(d:model().mode, "step"); t.eq(d:model().focused, false)
  end)
end)

t.describe("focus cues", function()
  t.it("waiting for ⏎ without focus: the button says to click here first, on the same row", function()
    local m = with({ mode = "step", step = CONFIRM_STEP })
    local here = with({ mode = "step", step = CONFIRM_STEP, focused = true })
    local away = with({ mode = "step", step = CONFIRM_STEP, focused = false })
    t.ok(has(away, "click here first"), "cue when away")
    t.ok(not has(here, "click here first"), "no cue with focus")
    t.eq(count(away), count(here), "no layout shift"); t.eq(count(m), count(here))
  end)

  t.it("a pick-one question without focus says click here to answer, on the question's count row", function()
    local item = { format = "choice", prompt = "Which?", choices = { "a1", "a2", "a3", "a4" } }
    local here = with({ mode = "quiz", phase = "answer", n = 1, total = 4, item = item, focused = true })
    local away = with({ mode = "quiz", phase = "answer", n = 1, total = 4, item = item, focused = false })
    t.ok(has(away, "click here to answer"), "cue")
    t.ok(not has(here, "click here to answer"))
    t.eq(count(away), count(here))
  end)

  t.it("a task for your pane while the tutor has focus: click one of your panes, inside the box", function()
    local here = with({ mode = "step", step = PANE_STEP, focused = true })
    local away = with({ mode = "step", step = PANE_STEP, focused = false })
    t.ok(has(here, "Click one of your panes first"), "cue when the tutor has the keys")
    t.ok(not has(away, "Click one of your panes first"))
    t.eq(count(away), count(here))
  end)

  t.it("a show-me question while the tutor has focus gets the same cue", function()
    local item = { format = "do", prompt = "Show me: zoom any pane." }
    local here = with({ mode = "quiz", phase = "answer", n = 1, total = 4, item = item, focused = true })
    t.ok(has(here, "Click one of your panes first"))
    t.eq(count(here), count(with({ mode = "quiz", phase = "answer", n = 1, total = 4, item = item, focused = false })))
  end)

  t.it("cues fit in 36 and 48 columns", function()
    for _, w in ipairs({ 36, 48 }) do
      for _, m in ipairs({ with({ mode = "step", step = CONFIRM_STEP, focused = false }), with({ mode = "step", step = PANE_STEP, focused = true }),
        with({ mode = "quiz", phase = "answer", n = 1, total = 4, focused = false, item = { format = "choice", prompt = "P", choices = { "a", "b", "c", "d" } } }) }) do
        for _, l in ipairs(rows(m, w)) do t.ok(render.width(l) <= w, w .. ": " .. l) end
      end
    end
  end)
end)

-- Between the last step and the questions: a moment to land. What you just did (the done card),
-- then "Quick check" and how many questions, and ⏎ to start. Without it, finishing the last step
-- (say, reopening Rex after quitting it) dropped the learner straight into Question 1.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")

local ZOOM = { id = "q.zoom", chapter = "01-test", format = "do", measure = "zoomed", undo = "unzoom",
  prompt = "Show me: zoom any pane.", answer = "⇧⌘↩", choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" }, why = "w" }
local PICK = { id = "q.pick", chapter = "01-test", format = "choice", prompt = "Which?",
  choices = { "a1", "a2", "a3", "a4" }, correct = 1, why = "w" }

local function chapter(steps)
  return { id = "01-test", tier = 1, title = "Test chapter", intro = { "Hello" }, fixture = {},
    steps = steps or { { id = "last", kind = "look", title = "Quit and reopen", done_title = "Welcome back: nothing stopped",
      app = "⌘Q", why = "w", learn = "It all kept running.", xp = 10, hint = "h", self_report = true } },
    quiz = { ZOOM, PICK } }
end

local function setup(steps)
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter(steps) }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start()
  return d, f, s
end
local function screen(d) return render.strip(render.screen(d:model(), 48, 40)) end

t.describe("before the questions", function()
  t.it("after the last step: what you did, then 'Quick check' and how many questions", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    t.eq(d:model().mode, "quiz_intro")
    local text = screen(d)
    t.ok(text:find("✓ Welcome back: nothing stopped", 1, true), text)
    t.ok(text:find("It all kept running.", 1, true), text)
    t.ok(text:find("Quick check", 1, true) and text:find("2 questions", 1, true), text)
    t.ok(text:find("Start", 1, true), text)
  end)

  t.it("doing a show-me action before pressing ⏎ doesn't count as an answer", function()
    local d, f = setup()
    d:key("enter"); d:key("enter")
    local w = f.view(d.ids.lab).windows[1]
    f.act_zoom(d.ids.lab, w.focused_block_id, true); d:event(d.ids.lab, "client:app", { type = "session_view_changed" })
    t.eq(d:model().mode, "quiz_intro")
  end)

  t.it("⏎ starts Question 1, and the screen keeps keys in the tutor until then", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    t.eq(d:pane_task(), nil)
    d:key("enter")
    local m = d:model()
    t.eq(m.mode, "quiz"); t.eq(m.n, 1)
  end)

  t.it("a chapter with no steps goes from its intro straight to the questions", function()
    local d = setup({})
    d:key("enter")
    t.eq(d:model().mode, "quiz")
  end)
end)

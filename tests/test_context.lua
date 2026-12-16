-- context.json: what the tutor tells agents (the Claude Code skill) about where the learner is.
local t = require("tests.t")
local context = require("lib.context")

local info = { version = "1.1.0", running = true, now = 100, coach_block = "block:c", lab_session = "session:l",
  chapter = { id = "01-panes", title = "Panes", part = "Getting around", index = 2, total = 17 } }

local function has_key(v, names)
  if type(v) ~= "table" then return false end
  for k, x in pairs(v) do
    if names[k] or has_key(x, names) then return true end
  end
  return false
end

t.describe("context", function()
  t.it("step mode carries the step", function()
    local c = context.build({ mode = "step", step = { id = "zoom", title = "Zoom", app = "⇧⌘↩", cli = "rex zoom --on",
      why = "w", hint = "h" }, steps_done = 3, steps_total = 7, hint = "h" }, { done_chapters = {} }, info)
    t.eq(c.schema, 1); t.eq(c.phase, "step"); t.eq(c.step.index, 4); t.eq(c.step.total, 7)
    t.eq(c.step.cli, "rex zoom --on"); t.eq(c.step.hint_shown, true); t.eq(c.question, nil)
    t.eq(c.chapter.id, "01-panes"); t.eq(c.version, "1.1.0"); t.eq(c.coach_block, "block:c")
  end)
  t.it("quiz mode has the prompt and no answer", function()
    local c = context.build({ mode = "quiz", item = { prompt = "Which?", choices = { "a", "b" }, correct = 1, why = "x" },
      n = 2, total = 5 }, { done_chapters = {} }, info)
    t.eq(c.question.prompt, "Which?"); t.eq(c.question.n, 2); t.eq(c.step, nil)
    t.ok(not has_key(c, { correct = true, choices = true, why = true }), "answer leaked")
  end)
  t.it("shortcuts are the learner's own, as on their screen", function()
    local keys = require("lib.keys")
    keys.set({ ["⇧⌘↩"] = { text = "⌃Z", key = true } })
    local c = context.build({ mode = "step", step = { id = "zoom", title = "Zoom with ⇧⌘↩", app = "⇧⌘↩" } }, { done_chapters = {} }, info)
    keys.set(nil)
    t.eq(c.step.app, "⌃Z"); t.eq(c.step.title, "Zoom with ⌃Z")
  end)
  t.it("done_chapters and running pass through", function()
    local i2 = {}; for k, v in pairs(info) do i2[k] = v end; i2.running = false
    local c = context.build({ mode = "intro" }, { done_chapters = { "express" } }, i2)
    t.eq(c.done_chapters, { "express" }); t.eq(c.running, false); t.eq(c.updated_at, 100)
  end)
end)

-- Ask the AI: press ? in the tutor, type a question, and an agent on this Mac answers in the panel,
-- one short call in the background. The tutor keeps a small record (what happened, recent
-- questions) and sends it each time; the agent never does steps.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local agents = require("lib.agents")
local ask = require("lib.ask")

local STATUS = '{"harnesses":[{"id":"claude","detected":true},{"id":"codex","detected":true},{"id":"opencode","detected":true}]}'

local function chapter(id)
  return { id = id or "c1", tier = 1, title = "Panes", intro = { "Hi" }, fixture = {}, quiz = {},
    steps = { { id = "a", kind = "type", title = "Zoom the focused pane", app = "⇧⌘↩", cli = "rex zoom --on", why = "w",
      hint = "the hint", xp = 1, self_report = true },
      { id = "b", kind = "type", title = "Do b", why = "w", hint = "h", xp = 1, self_report = true } } }
end

local function new(agent)
  local f = fake.new(); local s = store_mod.default()
  s.agent = agent
  local runs, answers = {}, {}
  local d = driver.new({ io = f, store = s, chapters = { chapter("c1"), chapter("c2") }, save = function() end,
    now = function() return 0 end, agents = agents.detect_from(STATUS, ""),
    ask_run = function(agent_id, system, prompt) runs[#runs + 1] = { agent = agent_id, system = system, prompt = prompt }; return #runs end,
    ask_read = function(n) return answers[n] end })
  return d, s, runs, answers
end

local function type_text(d, text)
  for ch in text:gmatch(".") do d:key(ch == " " and "space" or ch) end
end

t.describe("ask: agents", function()
  t.it("detects from Rex's list and from working commands, in a fixed order", function()
    local ids = {}
    for _, a in ipairs(agents.detect_from('{"harnesses":[{"id":"codex","detected":true},{"id":"opencode","detected":true}]}', "claude\nother\n")) do ids[#ids + 1] = a.id end
    t.eq(ids, { "claude", "codex" }, "only agents that can answer with no tools that change anything")
  end)
  t.it("bad or missing input means none", function()
    t.eq(agents.detect_from("not json", ""), {}); t.eq(agents.detect_from(nil, nil), {})
  end)
end)

t.describe("ask: offer", function()
  t.it("is offered once at start; a number chooses the agent; n means not now", function()
    local d, s = new(nil); d:start()
    t.eq(d.overlay.mode, "helper"); t.ok(d.overlay.first)
    d:key("2"); t.eq(s.agent, "codex"); t.eq(d.overlay.title, "Codex is ready")
    local d2, s2 = new(nil); d2:start(); d2:key("n"); t.eq(s2.agent, "none")
  end)
  t.it("? without an agent chosen offers one", function()
    local d = new("none"); d:start(); d:key("enter"); d:key("?")
    t.eq(d.overlay.mode, "helper")
  end)
end)

t.describe("ask: a question", function()
  t.it("? opens a question box; typing and ⏎ sends it with the step's context", function()
    local d, _, runs = new("claude"); d:start(); d:key("enter")
    d:key("?"); t.eq(d.overlay.mode, "ask")
    type_text(d, "why zoom"); d:key("enter")
    t.eq(#runs, 1); t.eq(runs[1].agent, "claude")
    t.ok(runs[1].prompt:find("why zoom", 1, true), "question sent")
    t.ok(runs[1].prompt:find("rex zoom --on", 1, true), "step context sent")
    t.eq(d.overlay.state, "thinking")
  end)
  t.it("sends the learner's own shortcuts, saying so", function()
    local keys = require("lib.keys")
    local d, _, runs = new("claude"); d:start(); d:key("enter")
    keys.set({ ["⇧⌘↩"] = { text = "⌃Z", key = true } })
    d:key("?"); type_text(d, "how"); d:key("enter")
    keys.set(nil)
    t.ok(runs[1].prompt:find("Shortcut: ⌃Z", 1, true), "their key")
    t.ok(not runs[1].prompt:find("⇧⌘↩", 1, true), "not the default")
    t.ok(runs[1].prompt:find("learner's own", 1, true), "and says so")
    t.ok(not runs[1].system:find("learner's own", 1, true), "the system prompt stays the same (cached)")
  end)
  t.it("never swaps keys in the learner's questions or the agent's answers", function()
    local keys = require("lib.keys")
    local d, _, runs, answers = new("claude"); d:start(); d:key("enter")
    -- Swapped: ⇧⌘↩ is ⌥⌘↩ for this learner, and ⌥⌘↩ is ⇧⌘↩.
    keys.set({ ["⇧⌘↩"] = { text = "⌥⌘↩", key = true }, ["⌥⌘↩"] = { text = "⇧⌘↩", key = true } })
    d:key("?"); type_text(d, "first"); d:key("enter")
    answers[1] = "Press ⌥⌘↩ to zoom."; d:ask_poll(); d:key("enter")
    d:key("?"); type_text(d, "again"); d:key("enter")
    keys.set(nil)
    t.ok(runs[2].prompt:find("A: Press ⌥⌘↩ to zoom.", 1, true), "the answer is sent as it was given")
    t.ok(runs[2].prompt:find("Shortcut: ⌥⌘↩", 1, true), "the step's shortcut is theirs")
  end)
  t.it("the answer shows in the panel, and is remembered for the next question", function()
    local d, s, runs, answers = new("claude"); d:start(); d:key("enter")
    d:key("?"); type_text(d, "first"); d:key("enter")
    answers[1] = "Zoom fills the tab."; d:ask_poll()
    t.eq(d.overlay.state, "answer"); t.eq(d.overlay.answer, "Zoom fills the tab.")
    d:key("enter"); t.eq(d.overlay, nil)
    d:key("?"); type_text(d, "second"); d:key("enter")
    t.ok(runs[2].prompt:find("Zoom fills the tab.", 1, true), "last answer sent again")
    t.eq(#s.ask.qa, 1)
  end)
  t.it("an action in the answer becomes a button, and only runs when pressed", function()
    local d, _, _, answers = new("claude"); d:start(); d:key("enter")
    d:key("?"); type_text(d, "skip please"); d:key("enter")
    answers[1] = "Sure.\nACTION: skip"; d:ask_poll()
    t.eq(d.overlay.answer, "Sure."); t.eq(d.overlay.action.kind, "skip")
    t.eq(d.flow:model().step.id, "a", "nothing moved yet")
    d:key("g"); t.eq(d.overlay, nil); t.eq(d.flow:model().step.id, "b")
  end)
  t.it("an answer is plain text: no terminal control sequences reach the screen", function()
    local p = ask.parse("Hi\27]52;c;ZXZpbA==\7 there\27[31m!\27]8;;http://x\27\\link\27]8;;\27\\\7\1\nok")
    t.eq(p.text, "Hi there!link\nok")
  end)
  t.it("only Claude Code and Codex have a command, both without tools that change anything", function()
    t.ok(ask.script("claude"):find('--tools ""', 1, true)); t.ok(ask.script("codex"):find("-s read-only", 1, true))
    t.eq(ask.script("opencode"), nil)
  end)
  t.it("goto only to a chapter that exists", function()
    t.eq(ask.parse("Ok.\nACTION: goto c2", { c2 = true }).action.id, "c2")
    t.eq(ask.parse("Ok.\nACTION: goto nope", { c2 = true }).action, nil)
  end)
  t.it("? does nothing during a quiz", function()
    local d = new("claude"); d:start(); d.flow.phase = "quiz"
    d:key_inner("?"); t.ok(not d.overlay or d.overlay.mode ~= "ask")
  end)
end)

t.describe("ask: making it visible", function()
  local render = require("lib.render")
  t.it("choosing an agent says it's ready and how to ask", function()
    local d = new(nil); d:start(); d:key("1")
    t.eq(d.overlay.mode, "notice"); t.ok(d.overlay.title:find("Claude Code", 1, true))
    t.ok(d.overlay.text:find("?", 1, true))
  end)
  t.it("? ask AI is in the key bar beyond step screens", function()
    local d = new("claude"); d:start()
    t.eq(d:model().mode, "intro")
    t.ok(render.strip(render.screen(d:model(), 48)):find("ask AI", 1, true))
  end)
  t.it("after the hint, the step offers help and ? starts with the question filled in", function()
    local d = new("claude"); d:start(); d:key("enter"); d:key("h")
    local m = d:model(); t.ok(m.stuck)
    t.ok(render.strip(render.screen(m, 48)):find("what's wrong", 1, true))
    d:key("?"); t.eq(d.overlay.mode, "ask"); t.ok(d.overlay.text:find("stuck", 1, true))
  end)
  t.it("two minutes on one step also counts as stuck", function()
    local clock = 0
    local f = fake.new(); local s = store_mod.default(); s.agent = "claude"
    local d = driver.new({ io = f, store = s, chapters = { chapter("c1") }, save = function() end, now = function() return clock end,
      agents = agents.detect_from(STATUS, "") })
    d:start(); d:key("enter"); d:track(d:model())
    t.ok(not d:model().stuck); clock = 121; t.ok(d:model().stuck)
  end)
  t.it("the question carries the learner's real layout", function()
    local d, _, runs = new("claude"); d:start(); d:key("enter")
    d:key("?"); type_text(d, "where am i"); d:key("enter")
    t.ok(runs[1].prompt:find("Their tabs:", 1, true), runs[1].prompt)
  end)
end)

t.describe("ask: record", function()
  t.it("notes what happened, briefly, and keeps it short", function()
    local d, s = new("claude"); d:start(); d:key("enter")
    d:track(d:model())
    t.ok(#s.ask.journal >= 1); t.ok(s.ask.journal[#s.ask.journal]:find("Zoom the focused pane", 1, true))
    for i = 1, 100 do s.ask.journal[#s.ask.journal + 1] = "x" .. i end
    d:track({ mode = "step", step = { id = "z", title = "New" } })
    t.ok(#s.ask.journal <= ask.MAX_JOURNAL, "trimmed")
  end)
  t.it("puts what doesn't change first and the question last, for the cache", function()
    local system, prompt = ask.prompt({ chapters = { chapter("c1") }, journal = { "started" }, qa = {}, where = "HERE", question = "Q?" })
    t.ok(system:find("Rex Tutor", 1, true))
    t.ok(prompt:find("started", 1, true) < prompt:find("HERE", 1, true))
    t.ok(prompt:find("HERE", 1, true) < prompt:find("Q?", 1, true))
  end)
end)

t.describe("ask: screens", function()
  local render = require("lib.render")
  t.it("a key's name is one word on its keycap (esc, not e s c)", function()
    t.ok(render.cap("esc"):find("esc", 1, true), "esc is one word")
    t.ok(not render.cap("⇧⌘D"):find("⇧⌘", 1, true), "a shortcut's keys stay spaced")
  end)
  for _, m in ipairs({ { mode = "helper", agents = agents.LIST, first = true }, { mode = "ask", state = "typing", text = "why" },
    { mode = "ask", state = "thinking", text = "why" },
    { mode = "ask", state = "answer", text = "why", answer = string.rep("Zoom fills the tab. ", 8), action = { kind = "goto", id = "c2", label = "Go to Sessions" } } }) do
    t.it(m.mode .. " " .. tostring(m.state) .. " fits in 48 columns", function()
      m.chapter_title = "Panes"
      local s = render.strip(render.screen(m, 48))
      for line in (s .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= 48, "too wide: " .. line) end
    end)
  end
end)

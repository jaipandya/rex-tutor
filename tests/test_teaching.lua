-- More than a task list: short pages on how Rex thinks, a good habit after a step, and a real
-- workflow at the end of each chapter.
local t = require("tests.t")
local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")

local function chapter()
  return {
    id = "01-test", tier = 1, title = "Test chapter", intro = { "Hello" }, fixture = {},
    steps = {
      { id = "look", kind = "look", title = "Look at it", done_title = "Looked at it", app = "⌘/", why = "w",
        learn = "You looked.", habit = "Look before you leap.", xp = 10, hint = "h", self_report = true },
      { id = "idea", kind = "read", read = true, title = "How Rex thinks",
        body = { "Your work lives on a server.", "The app is a window onto it." },
        diagram = "app ──▶ server" },
      { id = "look2", kind = "look", title = "Look again", app = "⌘/", why = "w", xp = 10, hint = "h", self_report = true },
    },
    quiz = {},
    practice = { title = "A day in Rex", lines = { "One session per project.", "A tab per job." } },
    reflect = { mastered = { "looking" } },
  }
end

local function setup()
  local f = fake.new(); local s = store_mod.default()
  local d = driver.new({ io = f, store = s, chapters = { chapter() }, save = function() end,
    now = function() return 0 end, viewer = { command = { "sh" } } })
  d:start()
  return d, f, s
end
local function screen(d) return render.strip(render.screen(d:model(), 48, 40)) end

t.describe("teaching, not just tasks", function()
  t.it("after a step: a past-tense title, what it means, and a good habit", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    local m = d:model()
    t.eq(m.done.title, "Looked at it"); t.eq(m.done.habit, "Look before you leap.")
    local text = screen(d)
    t.ok(text:find("✓ Looked at it", 1, true), text)
    t.ok(not text:find("Good habit", 1, true), "above a reading page the card stays short")
    -- Above a task, the habit shows.
    local task = {}; for k, v in pairs(m) do task[k] = v end
    task.step = { id = "t", title = "Do a thing", app = "⌘D", why = "w" }
    local tt = render.strip(render.screen(task, 48, 40))
    t.ok(tt:find("Good habit", 1, true) and tt:find("Look before you leap.", 1, true), tt)
  end)

  t.it("a reading page shows its words and a Continue button, with no hint or skip", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    local m = d:model()
    t.eq(m.step.id, "idea")
    local text = screen(d)
    t.ok(text:find("How Rex thinks", 1, true), text)
    t.ok(text:find("Your work lives on a server.", 1, true), text)
    t.ok(text:find("app ──▶ server", 1, true), text)
    t.ok(text:find("Continue", 1, true), text)
    t.ok(not text:find("hint", 1, true) and not text:find("skip", 1, true), text)
  end)

  t.it("⏎ on a reading page moves on, with no done note and no hand-back of focus", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    t.eq(d:pane_task(), nil, "a reading page wants keys in the tutor")
    d:key("enter")
    local m = d:model()
    t.eq(m.step.id, "look2"); t.eq(m.done, nil)
  end)

  t.it("on a reading page, h and s do nothing (no hint to give, nothing to skip)", function()
    local d, _, st = setup()
    d:key("enter"); d:key("enter")
    d:key("s"); d:key("s"); d:key("h")
    t.eq(d:model().step.id, "idea"); t.eq(d:model().hint, nil); t.eq(d:model().message, nil)
    t.eq(st.stats.skips or 0, 0)
  end)

  t.it("the chapter ends with how it's used in practice", function()
    local d = setup()
    d:key("enter"); d:key("enter"); d:key("enter"); d:key("enter")
    local m = d:model()
    t.eq(m.mode, "celebrate")
    local text = screen(d)
    t.ok(text:find("A day in Rex", 1, true), text)
    t.ok(text:find("One session per project.", 1, true), text)
  end)

  t.it("on a short pane, the done note drops its example and habit so the title bar stays on screen", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    local m = {}; for k, v in pairs(d:model()) do m[k] = v end
    m.step = { id = "t", title = "Do a thing", app = "⌘D", why = "w" } -- a task, under the full card
    local tall = render.screen(m, 48)
    local _, nl = tall:gsub("\n", "")
    local height = nl -- one row fewer than the full screen needs
    local short = render.screen(m, 48, height)
    local _, n = short:gsub("\n", "")
    t.ok(n + 1 <= height, "fits: " .. (n + 1) .. " rows in " .. height)
    local text = render.strip(short)
    t.ok(text:find("Test chapter", 1, true), "title bar kept")
    t.ok(text:find("✓ Looked at it", 1, true) and not text:find("Good habit", 1, true), text)
  end)

  t.it("reading pages and practice fit in 48 columns", function()
    local d = setup()
    d:key("enter"); d:key("enter")
    for line in (render.strip(render.screen(d:model(), 48)) .. "\n"):gmatch("(.-)\n") do
      t.ok(render.width(line) <= 48, line)
    end
  end)
end)

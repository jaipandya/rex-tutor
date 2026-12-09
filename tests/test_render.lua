local t = require("tests.t")
local render = require("lib.render")

local header = { rank = "Hatchling", xp = 230, next_at = 600, chapter_title = "Panes", chapter_n = 1, steps_done = 2, steps_total = 6 }
local function with(base, extra) local m = {}; for k, v in pairs(base) do m[k] = v end; for k, v in pairs(extra) do m[k] = v end; return m end

local models = {
  step = with(header, { mode = "step", step = { title = "Split the pane to the right", app = "⌘D", cli = "rex split --split=right",
    why = "A split gives one tab two terminals side by side, so you can watch a server while you type." } }),
  quiz = with(header, { mode = "quiz", phase = "answer", n = 1, total = 3, item = { format = "predict",
    prompt = "You zoom pane C. What happens to panes A and B?", diagram = "┌───┬───┐\n│ A │ B │\n├───┴───┤\n│   C   │\n└───────┘",
    choices = { "They close", "They keep running, hidden", "They move to a new tab", "They pause" } } }),
  recall = with(header, { mode = "quiz", phase = "answer", n = 2, total = 3, typed = "cmd+sh",
    item = { format = "recall", prompt = "Which shortcut zooms a pane?" } }),
  feedback = with(header, { mode = "feedback", correct = false, answer = "⇧⌘↩ (shift+cmd+enter)",
    why = "Zoom changes only the view. The layout and every program in it stay exactly as they were.", gained = 0 }),
  celebrate = with(header, { mode = "celebrate", title = "Chapter complete: Panes", gained = 140, rank_up = "Hatchling",
    unlocked = { { title = "First Split", desc = "Split your first pane." }, { title = "Dual Wield", desc = "Did the same thing in the app and with rex." } } }),
  map = with(header, { mode = "map", tiers = { { name = "Getting around", chapters = {
    { title = "Hatch", stars = 3 }, { title = "Panes", stars = 1 }, { title = "Tabs", stars = 0, current = true }, { title = "Palette & polish", stars = 0, locked = true } } },
    { name = "Raptor", locked = true, chapters = { { title = "Sessions", stars = 0, locked = true } } } } }),
  menu = with(header, { mode = "menu", due = 4 }),
  step_done = with(header, { mode = "step", step = { title = "Now split a pane downward", app = "⇧⌘D", why = "w" },
    done = { title = "Split pane A to the right with a long title here", learn = "Two terminals side by side.", example = "Editor left, server right." } }),
  intro = with(header, { mode = "intro", title = "Panes", minutes = 10, lines = { "A pane is one terminal.", "Let's split one." },
    diagram = "┌───┬───┐\n│ A │ B │\n└───┴───┘" }),
  boss = with(header, { mode = "boss", goal = "Recreate this layout in the Boss tab.", diagram = "┌───┬───┐\n│   │   │\n└───┴───┘",
    elapsed = 12, target = 60 }),
  notice_missing = with(header, { mode = "notice", kind = "missing_fixture", text = "Pane B in rex-tutor-lab was closed. This step needs it." }),
  notice_wrong = with(header, { mode = "notice", kind = "wrong_window", text = "That happened in the coach's window. Do it in your main window, on rex-tutor-lab." }),
}

t.describe("render", function()
  for name, model in pairs(models) do
    t.it(name .. " fits in 48 columns", function()
      local s = render.strip(render.screen(model, 48))
      for line in (s .. "\n"):gmatch("(.-)\n") do
        t.ok(render.width(line) <= 48, name .. ": line too wide (" .. render.width(line) .. "): " .. line)
      end
    end)
  end

  t.it("measures emoji as two columns and box drawing as one", function()
    t.eq(render.width("🦖"), 2); t.eq(render.width("┌─┐"), 3); t.eq(render.width("⌘D"), 2)
  end)

  t.it("shows both the app way and the CLI way on a step", function()
    local s = render.strip(render.screen(models.step, 48))
    t.ok(s:find("⌘D", 1, true), "app way shown"); t.ok(s:find("rex split --split=right", 1, true), "cli way shown")
  end)

  t.it("letters the choices of a choice question", function()
    local s = render.strip(render.screen(models.quiz, 48))
    for _, l in ipairs({ "a  They close", "b  They keep", "c  They move", "d  They pause" }) do t.ok(s:find(l, 1, true), l .. " shown") end
  end)

  t.it("echoes what the learner has typed for a recall question", function()
    t.ok(render.strip(render.screen(models.recall, 48)):find("cmd+sh", 1, true))
  end)

  t.it("offers a rebuild when a fixture is missing", function()
    t.ok(render.strip(render.screen(models.notice_missing, 48)):find("⏎  Rebuild it", 1, true))
  end)

  t.it("shows how many review items are due in the menu", function()
    t.ok(render.strip(render.screen(models.menu, 48)):find("review (4 due)", 1, true))
  end)

  t.it("removes ANSI codes", function()
    t.eq(render.strip("\27[1;32mhi\27[0m\27[H\27[2J"), "hi")
  end)
end)

t.describe("render keeps it simple", function()
  t.it("no screen shows XP, ranks or achievements", function()
    for name, model in pairs(models) do
      local plain = render.strip(render.screen(model, 48))
      t.ok(not plain:find(" xp", 1, true) and not plain:find("XP", 1, true), name .. " shows XP:\n" .. plain)
      t.ok(not plain:find("Hatchling", 1, true), name .. " shows a rank")
      t.ok(not plain:find("🏆", 1, true), name .. " shows an achievement")
    end
  end)
end)

t.describe("render intro and boss", function()
  t.it("intro shows the chapter's lines and how to start", function()
    local s = render.strip(render.screen(models.intro, 48))
    t.ok(s:find("Let's split one.", 1, true), "intro line"); t.ok(s:find("⏎  Start", 1, true), "start key")
  end)
  t.it("boss shows the goal, the timer and the target", function()
    local s = render.strip(render.screen(models.boss, 48))
    t.ok(s:find("Recreate this layout", 1, true), "goal"); t.ok(s:find("12s", 1, true), "elapsed"); t.ok(s:find("60s", 1, true), "target")
  end)
end)

t.describe("render step variants", function()
  t.it("offers ⏎ on steps that also accept a confirmation", function()
    local m = with(header, { mode = "step", step = { title = "Show the lab", app = "⌘K", why = "w", also_confirm = true } })
    t.ok(render.strip(render.screen(m, 48)):find("⏎  Done", 1, true))
  end)
  t.it("tells the learner a challenge step has no instructions on purpose", function()
    local m = with(header, { mode = "step", step = { title = "Challenge: 4 panes", why = "w", faded = true } })
    local s = render.strip(render.screen(m, 48))
    t.ok(s:find("Challenge", 1, true)); t.ok(s:find("any way you like", 1, true))
    t.ok(not s:find("$ ", 1, true), "no command line")
  end)
end)

t.describe("render keycaps", function()
  t.it("draws ⌘. and ⌘, as whole keycaps", function()
    t.ok(render.strip(render.keycaps("⌘. opens Activity")):find("⌘. ", 1, true), render.strip(render.keycaps("⌘. opens Activity")))
    t.ok(render.keycaps("⌘."):find("⌘" .. render.KEYGAP .. ".", 1, true))
  end)

  t.it("spaces the keys of a chord apart inside its keycap", function()
    local raw = render.keycaps("Press ⇧⌘↩ again")
    t.ok(raw:find("⇧" .. render.KEYGAP .. "⌘" .. render.KEYGAP .. "↩", 1, true), "a gap between keys")
    t.eq(render.width(raw), render.width("Press ") + 7 + render.width(" again"), "each gap is one cell")
    t.ok(render.strip(raw):find("⇧⌘↩", 1, true), "plain text keeps the chord together")
  end)

  t.it("draws shortcuts as keycaps and leaves the words alone", function()
    local s = render.keycaps("⇧⌘P, type rename tab")
    t.ok(s:find(render.C.cap, 1, true), "a keycap")
    t.eq(render.strip(s), " ⇧⌘P , type rename tab")
    t.eq(render.strip(render.keycaps("⌘1 … ⌘9")), " ⌘1  …  ⌘9 ")
    t.eq(render.strip(render.keycaps("⌥⌘ + an arrow key")), " ⌥⌘  + an arrow key")
    t.eq(render.strip(render.keycaps("⌘P, type far, ⏎")), " ⌘P , type far,  ⏎ ")
    t.eq(render.keycaps("rex split"), "rex split")
  end)

  t.it("never cuts a long chapter title in the middle of a character", function()
    local m = with(header, { mode = "intro", title = "x", lines = { "y" }, chapter_title = "Ünïcödé chapter with a very long name indeed" })
    local s = render.screen(m, 48)
    t.ok(s:find("…", 1, true), "cut with an ellipsis")
    for line in (render.strip(s) .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= 48, line) end
  end)
end)

t.describe("render layout", function()
  t.it("pins the status bar to the pane's last line when its height is known", function()
    local m = with(header, { mode = "intro", title = "Panes", lines = { "x" } })
    local s = render.strip(render.screen(m, 48, 30))
    local n = 0; for _ in (s .. "\n"):gmatch("(.-)\n") do n = n + 1 end
    t.eq(n, 30)
    t.ok(s:match("[^\n]*$"):find("menu", 1, true), "status bar last")
  end)

  t.it("draws bands and panels exactly as wide as the pane", function()
    for _, w in ipairs({ 40, 48, 60 }) do
      local s = render.strip(render.screen(with(header, { mode = "step", step = { title = "T", app = "⌘D", cli = "rex split", why = "w" },
        tick = { title = "Done", xp = 20, via = "app" } }), w))
      local first = s:gsub("^%c*", ""):match("^[^\n]*")
      t.eq(render.width(first), w, "title bar width at " .. w)
      for line in (s .. "\n"):gmatch("(.-)\n") do t.ok(render.width(line) <= w, w .. ": " .. line) end
    end
  end)
end)

t.describe("render: new words and the bottom bar", function()
  t.it("a step introduces its new word before asking for anything", function()
    local m = with(header, { mode = "step", step = { title = "Split this pane", app = "⌘D", why = "w",
      term = { word = "pane", text = "A pane is one terminal." } } })
    local plain = render.strip(render.screen(m, 48))
    local nw, title = plain:find("New: pane", 1, true), plain:find("Split this pane", 1, true)
    t.ok(nw and title and nw < title, plain)
  end)

  t.it("never ends in an empty bar", function()
    for name, model in pairs(models) do
      local plain = render.strip(render.screen(model, 48, 30))
      local last = plain:match("[^\n]*$")
      t.ok(last:find("%S"), name .. " ends in an empty line or bar")
    end
  end)
end)

t.describe("render banner", function()
  t.it("shows a banner above any screen", function()
    local m = with(header, { mode = "intro", title = "Panes", lines = { "x" }, banner = "Press ⇧⌘N for a second Rex window" })
    local out = render.strip(render.screen(m, 48))
    t.ok(out:find("⇧⌘N", 1, true), out)
  end)
end)

t.describe("render: shortcuts are keycaps everywhere", function()
  local K = "Press ⇧⌘↩ or ⌘D, then ⏎."
  local base = { chapter_title = "Panes", steps_done = 1, steps_total = 4 }
  local function with(extra) local m = {}; for k, v in pairs(base) do m[k] = v end; for k, v in pairs(extra) do m[k] = v end; return m end
  local step = { id = "x", title = K, app = K, why = K, learn = K, setup = K, hint = K, done_text = K, self_report = true,
    term = { word = "pane", text = K } }
  local screens_ = {
    step = with({ mode = "step", step = step, message = K, hint = K, done = { title = K, learn = K, example = K, habit = K } }),
    confirm = with({ mode = "step", step = { id = "y", title = "t", app = "⌘D", why = K, learn = "l", also_confirm = true } }),
    read = with({ mode = "step", step = { id = "r", read = true, title = K, body = { K, K } } }),
    quiz_do = with({ mode = "quiz", phase = "answer", n = 1, total = 2, item = { format = "do", prompt = K } }),
    quiz_pick = with({ mode = "quiz", phase = "answer", n = 1, total = 2, item = { format = "choice", prompt = K, choices = { K, "b", "c", "d" } } }),
    recall = with({ mode = "quiz", phase = "answer", n = 1, total = 2, typed = "", attempt_msg = K, item = { format = "recall", prompt = K, answer = "⌘D" } }),
    feedback = with({ mode = "feedback", correct = false, answer = K, why = K, note = K }),
    quiz_intro = with({ mode = "quiz_intro", total = 3, doing = true, done = { title = K, learn = K } }),
    celebrate = with({ mode = "celebrate", title = "Done", mastered = { K }, practice = { title = "p", lines = { K } } }),
    intro = with({ mode = "intro", title = "Panes", minutes = 5, lines = { K } }),
    boss = with({ mode = "boss", goal = K, elapsed = 1, target = 30 }),
    notice = with({ mode = "notice", title = "Hi", text = K }),
  }
  for name, m in pairs(screens_) do
    t.it(name .. " draws every shortcut as a keycap", function()
      local raw = render.screen(m, 48, 60)
      -- Take out every keycap (light key colours up to the next reset); no key symbol may remain.
      local KEYBG = render.C.cap:gsub("%[", "%%[")
      local BUTTON = render.C.button:gsub("%[", "%%[")
      local rest = raw:gsub(KEYBG .. ".-\27%[0m", ""):gsub(BUTTON .. ".-\27%[0m", "") -- buttons show their key too
      local stray
      for _, sym in ipairs({ "⌘", "⇧", "⌥", "⌃", "⏎", "↩" }) do if rest:find(sym, 1, true) then stray = sym end end
      t.ok(not stray, name .. ": " .. tostring(stray) .. " outside a keycap:\n" .. render.strip(rest))
    end)
  end
end)

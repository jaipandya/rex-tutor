-- The learner's own shortcuts (lib/keys.lua): plans from keymaps the Rex server resolved (the
-- fixtures in tests/fixtures/keymaps were captured from a real server, one per config), showing
-- them on screen, in quiz questions and in what goes to an AI agent.
local t = require("tests.t")
local H = require("tests.helpers")
local keys = require("lib.keys")
local render = require("lib.render")
local flow = require("lib.flow")

local function plan_of(name) return keys.plan(H.fixture("keymaps/" .. name .. ".json").bindings) end
local function with(name, fn)
  keys.set(plan_of(name))
  local ok, err = pcall(fn)
  keys.set(nil)
  if not ok then error(err, 0) end
end
-- The text as drawn, without colours or keycap padding.
local function shown(text)
  return (render.keycaps(text):gsub("\27%[[%d;]*m", ""):gsub("\194\160", ""):gsub(render.KEYGAP, ""))
end

t.describe("keys.plan", function()
  t.it("changes nothing with Rex's defaults", function()
    t.eq(plan_of("defaults"), {})
  end)
  t.it("shows a shortcut recorded in the app's Settings", function()
    t.eq(plan_of("settings-palette"), { ["⇧⌘P"] = { text = "⌃⌘P", key = true } })
  end)
  t.it("finds the learner's other key when the default now does something else", function()
    -- cmd+d runs Zoom Pane; Split Pane Right still has ⇧⌘→. ⇧⌘↩ still zooms, so it stays.
    t.eq(plan_of("zoom-on-cmd-d"), { ["⌘D"] = { text = "⇧⌘→", key = true } })
  end)
  t.it("names the action when the learner has no key for it", function()
    t.eq(plan_of("palette-unbound"), { ["⇧⌘P"] = { text = "Command Palette", key = false } })
  end)
  t.it("swaps two keys that were swapped", function()
    local p = plan_of("swap-splits")
    t.eq(p["⌘D"].text, "⇧⌘D")
    t.eq(p["⇧⌘D"].text, "⌘D")
  end)
  t.it("follows the Focus Pane keys when all four moved to the same modifiers", function()
    t.eq(plan_of("focus-ctrl-arrows"), { ["⌥⌘"] = { text = "⌃", key = true } })
  end)
  t.it("handles one key taken over by another action", function()
    local p = plan_of("session-on-cmd-k-palette")
    t.eq(p["⇧⌘P"], { text = "⌘K", key = true })
    t.eq(p["⌘K"], { text = "Change Session", key = false })
  end)
  t.it("writes named keys, key sequences and tab numbers", function()
    local p = plan_of("named-and-sequence")
    t.eq(p["⇧⌘P"].text, "⌃Space")
    t.eq(p["⌘D"].text, "⌃A then D")
    t.eq(p["⇧⌘↩"].text, "⌘F5")
    t.eq(p["⌘1"].text, "Go to Tab 1") -- cmd+1 now goes to tab 2
    t.eq(p["⌘2"], nil)
  end)
  t.it("ignores bindings it can't read", function()
    local b = H.fixture("keymaps/defaults.json").bindings
    b[#b + 1] = { keys = { "cmd+\27[31m" }, action = "client.palette.toggle", source = "init.lua" }
    b[#b + 1] = { keys = { "hyper+p" }, action = "client.palette.toggle", source = "init.lua" }
    b[#b + 1] = { keys = "cmd+p", action = "x" }
    b[#b + 1] = "junk"
    t.eq(keys.plan(b), {})
    t.eq(keys.plan(nil), keys.plan({}))
  end)
end)

t.describe("keys.glyph", function()
  t.it("writes specs the way the course does", function()
    t.eq(keys.glyph({ "shift+cmd+p" }), "⇧⌘P")
    t.eq(keys.glyph({ "cmd+shift+p" }), "⇧⌘P")
    t.eq(keys.glyph({ "alt+shift+cmd+down" }), "⌥⇧⌘↓")
    t.eq(keys.glyph({ "cmd+[Digit0]" }), "⌘0")
    t.eq(keys.glyph({ "cmd+[KeyK]" }), "⌘K")
    t.eq(keys.glyph({ "cmd+[BracketLeft]" }), "⌘[")
    t.eq(keys.glyph({ "cmd+-" }), "⌘−")
    t.eq(keys.glyph({ "cmd++" }), "⌘+")
    t.eq(keys.glyph({ "ctrl+tab" }), "⌃Tab")
    t.eq(keys.glyph({ "ctrl+a", "d" }), "⌃A then D")
  end)
  t.it("refuses anything that isn't a plain key", function()
    t.eq(keys.glyph({ "cmd+\27]52;c;x\7" }), nil)
    t.eq(keys.glyph({ "cmd+" .. string.rep("a", 40) }), nil)
    t.eq(keys.glyph({ "cmd+[Weird]" }), nil)
    t.eq(keys.glyph({ "super+p" }), nil)
    t.eq(keys.glyph({}), nil)
  end)
end)

t.describe("keys.settings_layer", function()
  local decode = rex.json.decode
  local function enc(v) return rex.json.encode(v) end
  t.it("reads the app's Settings shortcuts file", function()
    local raw = enc({ version = 1, migrations = { "bracket-characters" }, layer = { name = "settings",
      bindings = { { action = "client.palette.toggle", keys = { "ctrl+cmd+p" }, source = "settings" } },
      removals = { { action = "client.palette.toggle", keys = { "shift+cmd+p" } } } } })
    t.eq(keys.settings_layer(raw, decode), { name = "settings",
      bindings = { { action = "client.palette.toggle", keys = { "ctrl+cmd+p" } } },
      removals = { { action = "client.palette.toggle", keys = { "shift+cmd+p" } } } })
  end)
  t.it("ignores a missing, broken, unknown or oversized file", function()
    t.eq(keys.settings_layer(nil, decode), nil)
    t.eq(keys.settings_layer("", decode), nil)
    t.eq(keys.settings_layer("{not json", decode), nil)
    t.eq(keys.settings_layer(enc({ version = 2, layer = { bindings = {} } }), decode), nil)
    t.eq(keys.settings_layer(enc({ version = 1, layer = "x" }), decode), nil)
    t.eq(keys.settings_layer(string.rep(" ", keys.MAX_FILE + 1), decode), nil)
  end)
  t.it("passes on only well-formed entries", function()
    local raw = enc({ version = 1, layer = { bindings = {
      { action = "client.palette.toggle", keys = { "ctrl+cmd+p" } },
      { action = "bad action; rm -rf", keys = { "cmd+p" } },
      { action = "pane.zoom", keys = { "cmd+\27[2J" } },
      { action = "pane.zoom", keys = { "cmd+z" }, args = { nested = { deep = true } } },
      { action = "pane.zoom", keys = "cmd+z" },
      "junk",
    }, removals = { { keys = {} }, { keys = { "cmd+d" }, action = "pane.split.right" } } } })
    t.eq(keys.settings_layer(raw, decode), { name = "settings",
      bindings = { { action = "client.palette.toggle", keys = { "ctrl+cmd+p" } } },
      removals = { { action = "pane.split.right", keys = { "cmd+d" } } } })
  end)
  t.it("leaves out an empty list, which would go out as an object the server refuses", function()
    local only_removal = keys.settings_layer(enc({ version = 1, layer = { bindings = {},
      removals = { { action = "client.palette.toggle", keys = { "shift+cmd+p" } } } } }), decode)
    t.eq(only_removal.bindings, nil); t.eq(#only_removal.removals, 1)
    local only_binding = keys.settings_layer(enc({ version = 1, layer = {
      bindings = { { action = "pane.zoom", keys = { "cmd+z" }, args = {} } } } }), decode)
    t.eq(only_binding.removals, nil); t.eq(only_binding.bindings[1].args, nil)
    t.eq(keys.settings_layer(enc({ version = 1, layer = { bindings = {}, removals = {} } }), decode), nil)
  end)
  t.it("leaves out bindings in a mode", function()
    t.eq(keys.settings_layer(enc({ version = 1, layer = {
      bindings = { { action = "pane.resize", keys = { "left" }, mode = "resize" } } } }), decode), nil)
  end)
end)

t.describe("showing the learner's keys", function()
  t.it("draws exactly what it did before when nothing is rebound", function()
    keys.set(plan_of("defaults"))
    t.eq(keys.active(), nil)
    local text = "⇧⌘P, type far, ⏎. ⌘D splits; ⌥⌘ and an arrow moves."
    t.eq(shown(text), text)
    t.eq(render.keycaps("⌘D"), render.cap("⌘D"))
  end)
  t.it("replaces each shortcut once, so swapped keys stay swapped", function()
    with("swap-splits", function()
      t.eq(shown("⌘D splits right, ⇧⌘D splits down."), "⇧⌘D splits right, ⌘D splits down.")
    end)
  end)
  t.it("leaves keys that aren't Rex bindings alone", function()
    with("session-on-cmd-k-palette", function()
      t.eq(shown("Quit with ⌘Q. Bind ⇧⌘L to dev. ⌘Z won't undo it."), "Quit with ⌘Q. Bind ⇧⌘L to dev. ⌘Z won't undo it.")
      t.eq(shown("⇧⌘P, then ⌘K"), "⌘K, then Change Session")
    end)
  end)
  t.it("puts the learner's modifiers before the arrows", function()
    with("focus-ctrl-arrows", function()
      t.eq(shown("⌥⌘ + an arrow key"), "⌃ + an arrow key")
    end)
  end)
  t.it("draws named keys as one keycap", function()
    with("named-and-sequence", function()
      local s = render.keycaps("⇧⌘P")
      t.ok(s:find("Space", 1, true), "Space kept whole")
      t.eq(shown("⇧⌘P and ⇧⌘↩ and ⌘D"), "⌃Space and ⌘F5 and ⌃A then D")
    end)
    keys.set({ ["⌘D"] = { text = "⌘Insert", key = true } })
    local s = render.keycaps("⌘D")
    keys.set(nil)
    t.eq(s, render.cap("⌘Insert"), "any key name is one keycap")
  end)
  t.it("localizes plain text for answers, prompts and context.json", function()
    with("settings-palette", function()
      t.eq(keys.localize("Open ⇧⌘P (the palette)"), "Open ⌃⌘P (the palette)")
      t.eq(keys.localize(nil), nil)
    end)
    t.eq(keys.localize("Open ⇧⌘P"), "Open ⇧⌘P")
  end)
  t.it("fits a long chord at the narrowest width", function()
    with("named-and-sequence", function()
      local out = render.screen({ mode = "step", step = { id = "x", title = "Split", app = "⌘D", cli = "rex split" } }, 36)
      for line in out:gmatch("[^\n]+") do t.ok(render.width(line) <= 36, "fits: " .. render.strip(line)) end
      t.ok(render.strip(out):gsub(render.KEYGAP, ""):find("⌃A  then  D", 1, true), "both chords drawn")
    end)
  end)
  t.it("tells the learner in a chapter's intro", function()
    t.ok(render.strip(render.screen({ mode = "intro", lines = { "x" }, own_keys = true }, 48)):find("your own", 1, true))
    t.ok(not render.strip(render.screen({ mode = "intro", lines = { "x" } }, 48)):find("your own", 1, true))
  end)
end)

t.describe("quiz questions with the learner's keys", function()
  local function store() return { leitner = {}, done_chapters = {}, stats = {}, stars = {} } end
  local q_key = { id = "k", format = "choice", prompt = "Which shortcut opens the command palette?",
    choices = { "⇧⌘P", "⌘P", "⌘K", "⌘," }, correct = 1 }
  local q_other = { id = "o", format = "choice", prompt = "What does ⌘D do?", choices = { "Split", "Zoom" }, correct = 1 }

  t.it("asks everything when nothing is rebound", function()
    t.ok(keys.askable(q_key))
    t.eq(#keys.only_askable({ q_key, q_other }), 2)
  end)
  t.it("passes over a question whose answer is a key the learner doesn't have", function()
    with("palette-unbound", function()
      t.ok(not keys.askable(q_key))
      t.ok(keys.askable(q_other))
      local rn = flow.runner({ q_key, q_other }, store())
      t.eq(rn:item().id, "o")
      local m = rn:model()
      t.eq({ m.n, m.total }, { 1, 1 })
    end)
  end)
  t.it("passes over a question whose choices now read the same", function()
    -- The palette moved to ⌘Z, which isn't a Rex binding, so a wrong answer reading ⌘Z stays.
    keys.set({ ["⇧⌘P"] = { text = "⌘Z", key = true } })
    local ok = keys.askable({ id = "z", format = "choice", prompt = "?", choices = { "⇧⌘P", "⌘Z" }, correct = 1 })
    keys.set(nil)
    t.ok(not ok)
  end)
  t.it("keeps a question whose wrong answer became an action's name", function()
    -- ⇧⌘P is now ⌘K, and Change Session has no key left: the choices still differ.
    with("session-on-cmd-k-palette", function()
      t.ok(keys.askable(q_key))
      t.eq(shown("⇧⌘P"), "⌘K")
      t.eq(shown("⌘K"), "Change Session")
    end)
  end)
  t.it("keeps a question when the choices stay distinct", function()
    with("settings-palette", function()
      t.ok(keys.askable(q_key))
      t.eq(shown(q_key.choices[1]), "⌃⌘P")
    end)
  end)
  t.it("accepts the learner's key when typed, and spells it in the answer", function()
    with("settings-palette", function()
      local item = { id = "r", format = "recall", prompt = "Palette?", answer = "⇧⌘P", choices = { "⇧⌘P", "⌘P" } }
      local rn = flow.runner({ item }, store())
      rn.typed = "ctrl cmd p"
      rn:key("enter")
      t.eq(rn.last_correct, true)
      local rn2 = flow.runner({ item }, store())
      rn2:submit("shift cmd p"); rn2:submit("shift cmd p")
      rn2:key("a") -- the fallback choices: a is ⇧⌘P (shown as ⌃⌘P), correct
      t.eq(rn2.last_correct, true)
      local rn3 = flow.runner({ item }, store())
      rn3:submit("x"); rn3:submit("y"); rn3:key("b")
      t.eq(rn3:model().answer, "⇧⌘P (ctrl+cmd+p)")
    end)
  end)
  t.it("moves on when every question left was passed over", function()
    with("palette-unbound", function()
      local f = flow.new({ id = "c", title = "C", steps = {}, quiz = { q_key } }, store(), { now = function() return 0 end })
      local e = f:enter_quiz()
      t.eq(f.phase, "celebrate") -- no boss: straight to the end of the chapter
      t.ok(#e > 0)
    end)
  end)
end)

t.describe("the course's shortcuts", function()
  t.it("are all either the learner's to rebind or deliberately literal", function()
    local chapters = require("chapters.index").load()
    local unknown, seen = {}, {}
    local function scan(s)
      keys.each(s, function(token)
        if not keys.TAUGHT[token] and not keys.LITERAL[token] and token ~= "⌥⌘" and token ~= "⌥⇧⌘" and not seen[token] then
          seen[token] = true; unknown[#unknown + 1] = token
        end
      end)
    end
    local function walk(v, visited)
      if type(v) == "string" then scan(v) return end
      if type(v) ~= "table" or visited[v] then return end
      visited[v] = true
      for _, x in pairs(v) do walk(x, visited) end
    end
    walk(chapters, {})
    -- And the tutor's own words: every quoted string in the modules that write to the screen.
    for _, file in ipairs({ "lib/driver.lua", "lib/render.lua", "lib/flow.lua", "lib/news.lua", "coach.lua", "rex-tutor.lua" }) do
      local f = assert(io.open(rex.root .. "/" .. file, "rb")); local src = f:read("*a"); f:close()
      for line in src:gmatch("[^\n]+") do
        if not line:match("^%s*%-%-") then
          for str in line:gmatch('"([^"]*)"') do if not str:match("^%[") then scan(str) end end
        end
      end
    end
    table.sort(unknown)
    t.eq(unknown, {})
  end)
  t.it("have defaults in the layer sent to the server", function()
    local layer = keys.default_layer()
    local have = {}
    for _, b in ipairs(layer.bindings) do have[keys.norm(b.keys)] = true end
    for token, e in pairs(keys.TAUGHT) do
      for _, k in ipairs(e.keys) do t.ok(have[keys.norm({ k })], token .. " default " .. k) end
    end
  end)
end)

t.describe("the driver keeps the learner's keys current", function()
  local driver = require("lib.driver")
  local function make(fixture_name, stamp)
    local calls = { keymap = 0, with_settings = {} }
    local state = { fixture = fixture_name, stamp = stamp or "" }
    local io = {
      app_pids = function() return { [123] = true } end,
      keymap = function(with_settings)
        calls.keymap = calls.keymap + 1
        calls.with_settings[#calls.with_settings + 1] = with_settings
        if state.fixture == "error" then error("server said no") end
        return H.fixture("keymaps/" .. state.fixture .. ".json").bindings
      end,
      shortcuts_stamp = function() return state.stamp end,
    }
    local d = driver.new({ io = io, store = {}, chapters = {} })
    d.app_pids = io.app_pids()
    return d, calls, state
  end

  t.it("reads them at the start, with the Settings shortcuts when the app is on this machine", function()
    local d, calls = make("settings-palette")
    t.eq(d:refresh_keys(), true)
    t.eq(keys.swap("⇧⌘P"), "⌃⌘P")
    t.eq(calls.with_settings, { true })
    d.app_pids = {}
    d:refresh_keys()
    t.eq(calls.with_settings[2], false)
    keys.set(nil)
  end)
  t.it("rereads on keymap_changed, and only redraws when something changed", function()
    local d, calls, state = make("defaults")
    d:refresh_keys()
    t.eq(keys.active(), nil)
    state.fixture = "zoom-on-cmd-d"
    d:server_event("keymap_changed", { payload = {} })
    t.eq(keys.swap("⌘D"), "⇧⌘→")
    t.eq(d:refresh_keys(), false)
    state.fixture = "defaults"
    d:server_event("keymap_changed", { payload = {} })
    t.eq(keys.active(), nil)
    t.eq(calls.keymap, 4)
  end)
  t.it("rereads when the Settings shortcuts file changes, not before", function()
    local d, calls, state = make("defaults", "a")
    d:refresh_keys()
    t.eq(d:poll_keys(), false) -- the first look only notes the file
    t.eq(d:poll_keys(), false)
    t.eq(calls.keymap, 1)
    state.stamp, state.fixture = "b", "settings-palette"
    t.eq(d:poll_keys(), true)
    t.eq(keys.swap("⇧⌘P"), "⌃⌘P")
    keys.set(nil)
  end)
  t.it("keeps what it had if the server can't answer", function()
    local d, _, state = make("settings-palette")
    d:refresh_keys()
    state.fixture = "error"
    t.eq(d:refresh_keys(), false)
    t.eq(keys.swap("⇧⌘P"), "⌃⌘P")
    keys.set(nil)
  end)
  t.it("works without a keymap at all (tests, the web demo)", function()
    local d = driver.new({ io = {}, store = {}, chapters = {} })
    t.eq(d:refresh_keys(), false)
    t.eq(d:poll_keys(), false)
  end)
end)

-- The learner's own shortcuts. The course is written with Rex's default keys (⇧⌘P, ⌘D...). If the
-- learner has rebound one, in ~/.config/rex/init.lua or in the app's Settings, the tutor shows
-- their key instead, so it never asks for a key that does something else for them.
--
-- How: the tutor asks the server to resolve the keymap the way the Mac app does (client.keymap),
-- giving it the app's default bindings for the actions the course teaches (below) and, when the
-- app runs on this Mac, the shortcuts recorded in its Settings. The server adds the config file's
-- bindings. Then every shortcut the course names is checked: if its default key no longer runs
-- its action, the learner's key for that action is shown in its place, in one pass over the text
-- (so swapped keys swap correctly).
--
-- Everything here is pure, apart from the active plan (keys.set), which render and the quiz read.
local keys = {}

-- The shortcuts the course names, with the action each runs in the Mac app (Rex 1.0), the app's
-- default keys for it, and the action's title (shown if the learner has no key for it at all).
local TAUGHT = {
  ["⇧⌘P"] = { action = "client.palette.toggle", title = "Command Palette", keys = { "shift+cmd+p" } },
  ["⌘D"] = { action = "pane.split.right", title = "Split Pane Right", keys = { "cmd+d" } },
  ["⇧⌘D"] = { action = "pane.split.down", title = "Split Pane Down", keys = { "shift+cmd+d" } },
  ["⇧⌘↩"] = { action = "pane.zoom", title = "Zoom Pane", keys = { "shift+cmd+enter" } },
  ["⌥⌘↩"] = { action = "pane.float", title = "Float Pane", keys = { "alt+cmd+enter" } },
  ["⌥⌘M"] = { action = "pane.minimize_floating", title = "Minimize Floating Window", keys = { "alt+cmd+m" } },
  ["⌘W"] = { action = "pane.close", title = "Close Pane", keys = { "cmd+w" } },
  ["⌘T"] = { action = "client.tab.new", title = "New Tab", keys = { "cmd+t" } },
  ["⌥⌘W"] = { action = "client.tab.close", title = "Close Tab", keys = { "alt+cmd+w" } },
  ["⇧⌘["] = { action = "client.tab.previous", title = "Show Previous Tab", keys = { "shift+cmd+[" } },
  ["⇧⌘]"] = { action = "client.tab.next", title = "Show Next Tab", keys = { "shift+cmd+]" } },
  ["⇧⌘T"] = { action = "session.undo_close", title = "Undo Close", keys = { "shift+cmd+t" } },
  ["⇧⌘N"] = { action = "client.window.new", title = "New Window", keys = { "shift+cmd+n" } },
  ["⌘N"] = { action = "session.new", title = "New Session", keys = { "cmd+n" } },
  ["⌘K"] = { action = "session.switch", title = "Change Session", keys = { "cmd+k" } },
  ["⌘R"] = { action = "session.refresh", title = "Refresh Sessions", keys = { "cmd+r" } },
  ["⌘P"] = { action = "pane.go_to", title = "Go to Anything", keys = { "cmd+p" } },
  ["⌥⌘["] = { action = "client.navigate.back", title = "Navigate Back", keys = { "alt+cmd+[" } },
  ["⌘."] = { action = "client.sidebar.activity.toggle", title = "Toggle Activity", keys = { "cmd+." } },
  ["⌘/"] = { action = "client.sidebar.toggle", title = "Toggle Sidebar", keys = { "cmd+/" } },
  ["⌘,"] = { action = "client.settings", title = "Settings", keys = { "cmd+," } },
  ["⌘+"] = { action = "client.font.increase", title = "Increase Font Size", keys = { "cmd+=", "shift+cmd+=" } },
  ["⌘="] = { action = "client.font.increase", title = "Increase Font Size", keys = { "cmd+=", "shift+cmd+=" } },
  ["⌘−"] = { action = "client.font.decrease", title = "Decrease Font Size", keys = { "cmd+-" } },
  ["⌘0"] = { action = "client.font.reset", title = "Reset Font Size", keys = { "cmd+[Digit0]" } },
  ["⌘F"] = { action = "client.find.open", title = "Find", keys = { "cmd+f" } },
  ["⇧⌘C"] = { action = "pane.copy_mode.enter", title = "Enter Copy Mode", keys = { "shift+cmd+c" } },
  ["⌘9"] = { action = "client.tab.goto", args = { index = -1 }, title = "Go to Last Tab", keys = { "cmd+[Digit9]" } },
}
for i = 1, 8 do
  TAUGHT["⌘" .. i] = { action = "client.tab.goto", args = { index = i }, title = "Go to Tab " .. i, keys = { "cmd+[Digit" .. i .. "]" } }
end
-- "⌥⌘ and an arrow": the modifiers alone stand for the four Focus Pane actions, and ⌥⇧⌘ for the
-- four Move Pane actions.
local function arrows(token, default, action)
  local f = { token = token, default = default }
  for i, dir in ipairs({ "left", "right", "up", "down" }) do f[i] = { action = action .. dir, key = dir } end
  return f
end
local ARROWS = { arrows("⌥⌘", "alt+cmd+", "pane.focus."), arrows("⌥⇧⌘", "alt+shift+cmd+", "pane.move.") }
keys.TAUGHT = TAUGHT

-- Shortcuts in the text that are deliberately left alone: examples of your own binding (⇧⌘H, ⇧⌘L),
-- and keys that aren't Rex bindings (⌘Q quits any Mac app, ⌘C and ⌘V copy and paste in any; ⌘Z is a
-- wrong answer in a quiz).
keys.LITERAL = { ["⇧⌘H"] = true, ["⇧⌘L"] = true, ["⌘Q"] = true, ["⌘Z"] = true, ["⌘C"] = true, ["⌘V"] = true }

-- The app's default bindings (Rex 1.0) for those actions, and every other default on the same
-- keys, so the server can stack the learner's bindings over them as the app does. Captured from
-- the app's own client.keymap request.
local DEFAULTS = {
  { "cmd+.", "client.sidebar.activity.toggle" }, { "cmd+/", "client.sidebar.toggle" },
  { "cmd+[Digit0]", "client.font.reset" }, { "cmd+-", "client.font.decrease" },
  { "cmd+=", "client.font.increase" }, { "shift+cmd+=", "client.font.increase" },
  { "alt+cmd+m", "pane.minimize_floating" }, { "alt+cmd+enter", "pane.float" },
  { "shift+cmd+enter", "pane.zoom" }, { "alt+cmd+[", "client.navigate.back" },
  { "alt+cmd+down", "pane.focus.down" }, { "alt+cmd+up", "pane.focus.up" },
  { "alt+cmd+right", "pane.focus.right" }, { "alt+cmd+left", "pane.focus.left" },
  { "shift+cmd+down", "pane.split.down" }, { "shift+cmd+d", "pane.split.down" },
  { "shift+cmd+right", "pane.split.right" }, { "cmd+d", "pane.split.right" },
  { "cmd+[Digit9]", "client.tab.goto", { index = -1 } },
  { "cmd+[Digit8]", "client.tab.goto", { index = 8 } }, { "cmd+[Digit7]", "client.tab.goto", { index = 7 } },
  { "cmd+[Digit6]", "client.tab.goto", { index = 6 } }, { "cmd+[Digit5]", "client.tab.goto", { index = 5 } },
  { "cmd+[Digit4]", "client.tab.goto", { index = 4 } }, { "cmd+[Digit3]", "client.tab.goto", { index = 3 } },
  { "cmd+[Digit2]", "client.tab.goto", { index = 2 } }, { "cmd+[Digit1]", "client.tab.goto", { index = 1 } },
  { "shift+cmd+[", "client.tab.previous" }, { "ctrl+shift+tab", "client.tab.previous" },
  { "shift+cmd+]", "client.tab.next" }, { "ctrl+tab", "client.tab.next" },
  { "alt+cmd+w", "client.tab.close" }, { "cmd+t", "client.tab.new" },
  { "shift+cmd+t", "session.undo_close" }, { "cmd+r", "session.refresh" },
  { "cmd+p", "pane.go_to" }, { "cmd+k", "session.switch" }, { "cmd+n", "session.new" },
  { "cmd+,", "client.settings" }, { "shift+cmd+p", "client.palette.toggle" },
  { "cmd+w", "client.close" }, { "cmd+w", "pane.close" }, { "shift+cmd+n", "client.window.new" },
  { "cmd+f", "client.find.open" }, { "shift+cmd+c", "pane.copy_mode.enter" },
  { "alt+shift+cmd+left", "pane.move.left" }, { "alt+shift+cmd+right", "pane.move.right" },
  { "alt+shift+cmd+up", "pane.move.up" }, { "alt+shift+cmd+down", "pane.move.down" },
}

function keys.default_layer()
  local b = {}
  for i, d in ipairs(DEFAULTS) do b[i] = { keys = { d[1] }, action = d[2], args = d[3] } end
  return { name = "default", bindings = b }
end

----------------------------------------------------------------------------------------------
-- Key specs (shift+cmd+p, cmd+[Digit1], ctrl+a d) and how they look (⇧⌘P, ⌘1, ⌃A then D)
----------------------------------------------------------------------------------------------
local MOD = { ctrl = "ctrl", control = "ctrl", alt = "alt", opt = "alt", option = "alt",
  shift = "shift", cmd = "cmd", command = "cmd" }
local MOD_ORDER = { "ctrl", "alt", "shift", "cmd" }
local MOD_GLYPH = { ctrl = "⌃", alt = "⌥", shift = "⇧", cmd = "⌘" }
local NAMED = { enter = "↩", ["return"] = "↩", tab = "Tab", space = "Space", escape = "Esc", esc = "Esc",
  backspace = "⌫", delete = "⌦", up = "↑", down = "↓", left = "←", right = "→",
  home = "Home", ["end"] = "End", pageup = "PgUp", pagedown = "PgDn", ["-"] = "−", minus = "−" }
local CODE = { Minus = "-", Equal = "=", BracketLeft = "[", BracketRight = "]", Comma = ",", Period = ".",
  Slash = "/", Semicolon = ";", Quote = "'", Backquote = "`", Backslash = "\\", Space = "space",
  Enter = "enter", Tab = "tab", Escape = "escape", Backspace = "backspace" }
local PUNCT = "^[=%.,/;'`\\%[%]]$"

-- One chord (shift+cmd+p) → its modifiers and its key, both canonical; nil if it isn't one we
-- understand (anything odd is left out rather than shown).
local function chord(s)
  if type(s) ~= "string" or #s == 0 or #s > 48 then return nil end
  local key
  if s:sub(-2) == "++" then key, s = "+", s:sub(1, -3) .. "+" end
  local parts = {}
  for p in (s .. "+"):gmatch("([^+]*)%+") do parts[#parts + 1] = p:lower() end
  if not key then key = table.remove(parts) end
  local mods = {}
  for _, p in ipairs(parts) do
    if p ~= "" then
      if not MOD[p] then return nil end
      mods[MOD[p]] = true
    end
  end
  if not key or key == "" then return nil end
  local code = key:match("^%[(%a+%d*)%]$")
  if code then
    local d = code:match("^digit(%d)$")
    local k = code:match("^key(%a)$")
    if d then key = d elseif k then key = k else
      local orig
      for name, v in pairs(CODE) do if name:lower() == code then orig = v end end
      if not orig then return nil end
      key = orig
    end
  end
  if not (key:match("^%w+$") or key:match(PUNCT) or key == "-" or key == "+") then return nil end
  if #key > 12 then return nil end
  return mods, key
end

local function chord_norm(s)
  local mods, key = chord(s)
  if not mods then return nil end
  local out = {}
  for _, m in ipairs(MOD_ORDER) do if mods[m] then out[#out + 1] = m end end
  out[#out + 1] = key
  return table.concat(out, "+")
end

-- A binding's keys (a sequence of chords) → one canonical string, or nil.
local function norm(seq)
  if type(seq) ~= "table" or #seq == 0 or #seq > 4 then return nil end
  local out = {}
  for i, c in ipairs(seq) do
    out[i] = chord_norm(c)
    if not out[i] then return nil end
  end
  return table.concat(out, " ")
end
keys.norm = norm

local function chord_glyph(s)
  local mods, key = chord(s)
  if not mods then return nil end
  local out = {}
  for _, m in ipairs(MOD_ORDER) do if mods[m] then out[#out + 1] = MOD_GLYPH[m] end end
  local shown = NAMED[key] or (key:match("^f%d%d?$") and key:upper()) or (#key == 1 and key:upper())
    or (key:sub(1, 1):upper() .. key:sub(2))
  out[#out + 1] = shown
  return table.concat(out)
end

-- How a binding's keys are written in the tutor: ⇧⌘K, or ⌃A then D for a sequence.
function keys.glyph(seq)
  if type(seq) ~= "table" or #seq == 0 then return nil end
  local out = {}
  for i, c in ipairs(seq) do
    out[i] = chord_glyph(c)
    if not out[i] then return nil end
  end
  return table.concat(out, " then ")
end

----------------------------------------------------------------------------------------------
-- The app's Settings shortcuts (~/Library/Application Support/com.superlogical.rex/Shortcuts/
-- shortcuts.json): one layer, in the same form client.keymap takes. Only well-formed entries are
-- passed on; anything else in the file is ignored.
----------------------------------------------------------------------------------------------
keys.MAX_FILE = 256 * 1024
local MAX_ENTRIES = 1000

local function name_ok(s) return type(s) == "string" and #s > 0 and #s <= 128 and s:match("^[%w._%-]+$") ~= nil end

local function seq_ok(seq)
  if type(seq) ~= "table" or #seq == 0 or #seq > 4 then return false end
  for _, c in ipairs(seq) do if not chord(c) then return false end end
  return true
end

local function scalar_args(a)
  if a == nil then return true end
  if type(a) ~= "table" then return false end
  local n = 0
  for k, v in pairs(a) do
    n = n + 1
    if type(k) ~= "string" or #k > 64 or n > 16 then return false end
    local tv = type(v)
    if not (tv == "number" or tv == "boolean" or (tv == "string" and #v <= 256)) then return false end
  end
  return true
end

function keys.settings_layer(raw, decode)
  if type(raw) ~= "string" or #raw == 0 or #raw > keys.MAX_FILE then return nil end
  local ok, doc = pcall(decode, raw)
  if not ok or type(doc) ~= "table" or doc.version ~= 1 or type(doc.layer) ~= "table" then return nil end
  local layer = doc.layer
  local out = { name = "settings", bindings = {}, removals = {} }
  local function list(t) return type(t) == "table" and t or {} end
  for _, b in ipairs(list(layer.bindings)) do
    if #out.bindings >= MAX_ENTRIES then break end
    -- Bindings in a mode (resize/left) never change what the course's shortcuts do: left out.
    if type(b) == "table" and b.mode == nil and name_ok(b.action) and seq_ok(b.keys) and scalar_args(b.args) then
      local ks = {}
      for i, c in ipairs(b.keys) do ks[i] = c end
      local args = b.args
      if args and next(args) == nil then args = nil end -- an empty table would go out as [], not {}
      out.bindings[#out.bindings + 1] = { keys = ks, action = b.action, args = args }
    end
  end
  for _, r in ipairs(list(layer.removals)) do
    if #out.removals >= MAX_ENTRIES then break end
    if type(r) == "table" and r.mode == nil and seq_ok(r.keys) and (r.action == nil or name_ok(r.action)) then
      local ks = {}
      for i, c in ipairs(r.keys) do ks[i] = c end
      out.removals[#out.removals + 1] = { keys = ks, action = r.action }
    end
  end
  if #out.bindings == 0 and #out.removals == 0 then return nil end
  -- An empty Lua table is sent as a JSON object, which the server refuses for a list: leave it out.
  if #out.bindings == 0 then out.bindings = nil end
  if #out.removals == 0 then out.removals = nil end
  return out
end

----------------------------------------------------------------------------------------------
-- From the resolved keymap to a plan: {[default shortcut] = what to show instead}
----------------------------------------------------------------------------------------------
-- Which layer a binding came from, for when two spellings of one key (cmd+0, cmd+[Digit0]) both
-- have bindings: Settings over the config file over the defaults.
local function rank(source)
  if source == "settings" then return 3 end
  if source == "default" or source == nil then return 1 end
  return 2
end

local function args_match(want, got)
  if want == nil then return true end
  if type(got) ~= "table" then return false end
  for k, v in pairs(want) do
    if tonumber(v) and tonumber(got[k]) then
      if tonumber(v) ~= tonumber(got[k]) then return false end
    elseif got[k] ~= v then return false end
  end
  return true
end

-- What each key runs for the learner: the top of its stack. bindings: client.keymap's, listed
-- with the top of each key's stack first.
local function tops(bindings)
  local top, order = {}, {}
  for i, b in ipairs(type(bindings) == "table" and bindings or {}) do
    if type(b) == "table" and b.mode == nil and name_ok(b.action) then
      local k = norm(b.keys)
      if k then
        local r = rank(b.source)
        local cur = top[k]
        if not cur then
          top[k] = { b = b, r = r, i = i }
          order[#order + 1] = k
        elseif r > cur.r then
          top[k] = { b = b, r = r, i = i }
        end
      end
    end
  end
  return top, order
end

local function runs(top, k, action, args)
  local t = top[k]
  return t ~= nil and t.b.action == action and args_match(args, t.b.args)
end

-- The learner's best key for an action: one they chose (Settings, then the config file) before a
-- default; a single chord before a sequence; then the order the server listed them.
local function best_key(top, order, action, args)
  local best
  for _, k in ipairs(order) do
    local t = top[k]
    if t.b.action == action and args_match(args, t.b.args) then
      local seq = (k:find(" ", 1, true) ~= nil) and 1 or 0
      if not best or t.r > best.r or (t.r == best.r and seq < best.seq) then
        best = { k = k, r = t.r, seq = seq, keys = t.b.keys }
      end
    end
  end
  return best
end

-- bindings → {[token] = {text = what to show, key = true if it's a shortcut, false if a title}}.
-- Only tokens that changed are in it; an empty plan means "as written".
function keys.plan(bindings)
  local top, order = tops(bindings)
  local plan = {}
  for token, e in pairs(TAUGHT) do
    local still = false
    for _, d in ipairs(e.keys) do
      local k = norm({ d })
      if k and runs(top, k, e.action, e.args) then still = true end
    end
    if not still then
      local b = best_key(top, order, e.action, e.args)
      local g = b and keys.glyph(b.keys)
      plan[token] = g and { text = g, key = true } or { text = e.title, key = false }
    end
  end
  -- ⌥⌘ and ⌥⇧⌘ (and an arrow): the learner's modifiers, if all four actions are on the arrows with
  -- the same modifiers. Otherwise it stays as written.
  for _, family in ipairs(ARROWS) do
    local changed, prefix = false, nil
    for _, f in ipairs(family) do
      if not runs(top, norm({ family.default .. f.key }), f.action) then changed = true end
    end
    if changed then
      for _, f in ipairs(family) do
        local b = best_key(top, order, f.action)
        local mods = b and not b.k:find(" ", 1, true) and b.k:match("^(.-)" .. f.key .. "$")
        if not mods or mods == "" or (prefix and mods ~= prefix) then prefix = false; break end
        prefix = mods
      end
      if prefix then
        local g = {}
        for m in prefix:gmatch("([^+]+)%+") do g[#g + 1] = MOD_GLYPH[m] end
        plan[family.token] = { text = table.concat(g), key = true }
      end
    end
  end
  return plan
end

----------------------------------------------------------------------------------------------
-- The active plan, and text with it applied
----------------------------------------------------------------------------------------------
local ACTIVE = nil

function keys.set(plan) ACTIVE = (plan and next(plan)) and plan or nil end
function keys.active() return ACTIVE end

-- A short fingerprint of a plan, to tell whether anything changed.
function keys.signature(plan)
  local parts = {}
  for k, v in pairs(plan or {}) do parts[#parts + 1] = k .. "=" .. v.text end
  table.sort(parts)
  return table.concat(parts, "\n")
end

-- The plan's entry for one shortcut as written in the course (⇧⌘P), or nil to keep it.
function keys.lookup(token) return ACTIVE and ACTIVE[token] or nil end

-- What to show for one shortcut as written in the course (⇧⌘P), or nil to keep it.
function keys.swap(token)
  local p = ACTIVE and ACTIVE[token]
  return p and p.text or nil
end

keys.MODS = { ["⌘"] = true, ["⇧"] = true, ["⌥"] = true, ["⌃"] = true }
local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

-- Walk a text's shortcuts the way render.keycaps draws them: a run of modifiers, then one key (not
-- a space or a closing bracket). each(token) returns its replacement or nil.
function keys.each(text, each)
  local chars = {}
  for ch in text:gmatch(CHAR) do chars[#chars + 1] = ch end
  local out, i = {}, 1
  while i <= #chars do
    local ch = chars[i]
    if keys.MODS[ch] then
      local key = ch
      i = i + 1
      while chars[i] and keys.MODS[chars[i]] do key = key .. chars[i]; i = i + 1 end
      if chars[i] and not chars[i]:match("^%s$") and chars[i] ~= ")" then key = key .. chars[i]; i = i + 1 end
      out[#out + 1] = each(key) or key
    else
      out[#out + 1] = ch; i = i + 1
    end
  end
  return table.concat(out)
end

-- The text with the learner's shortcuts in it (plain text: for answers, prompts, context.json).
function keys.localize(text)
  if type(text) == "string" then text = text:gsub("`(%S)`", "%1"):gsub("`Esc`", "Esc") end
  if not ACTIVE or type(text) ~= "string" or not text:find("[\226]") then return text end
  return keys.each(text, keys.swap)
end

-- Can this question still be asked, with the learner's keys? Not if two of its choices now read
-- the same, or if its answer is a shortcut the learner doesn't have.
function keys.askable(item)
  if not ACTIVE or type(item) ~= "table" then return true end
  local function keyless(s)
    local p = type(s) == "string" and ACTIVE[s]
    return p and not p.key
  end
  if item.answer and keyless(item.answer) then return false end
  local seen = {}
  for i, c in ipairs(item.choices or {}) do
    local shown = keys.localize(c)
    if seen[shown] then return false end
    seen[shown] = true
    if i == item.correct and keyless(c) then return false end
  end
  return true
end

-- The questions in a list that can be asked (all of them when nothing is rebound).
function keys.only_askable(items)
  if not ACTIVE then return items or {} end
  local out = {}
  for _, it in ipairs(items or {}) do if keys.askable(it) then out[#out + 1] = it end end
  return out
end

return keys

-- Coach screens (pure: model → ANSI string), drawn like a small app panel:
--
--    🦖 Panes                         2 of 8    title bar (a solid band)
--   ━━━━━ ━━━━━ ━━━━━ ━━━━━ ━━━━━               progress: done, now, to come
--
--     Split pane A to the right                 the one thing to do
--     ▒  ⌘D   or  $ rex split …  ▒              how, in a dark panel; keys as keycaps
--     Why it matters, in a line or two.
--      ⏎  Done                                  the one primary action (a button)
--
--                     h hint  s skip  m menu   status bar, pinned to the bottom
--
-- Colours are explicit wherever there's a background, so it reads on dark and light themes;
-- plain text keeps the terminal's own colour.
local render = {}
local keys = require("lib.keys")

local function fg(r, g, b) return "\27[38;2;" .. r .. ";" .. g .. ";" .. b .. "m" end
local function bg(r, g, b) return "\27[48;2;" .. r .. ";" .. g .. ";" .. b .. "m" end

local C = {
  reset = "\27[0m", bold = "\27[1m", italic = "\27[3m",
  amber = fg(242, 163, 58), moss = fg(123, 196, 127), ember = fg(229, 103, 90), dust = fg(139, 144, 152),
  ink = fg(28, 31, 38), paper = fg(232, 234, 240), muted = fg(154, 161, 174), track = fg(74, 80, 96),
  bar = bg(43, 49, 64), panel = bg(32, 36, 46), key = bg(222, 225, 232), button = bg(242, 163, 58),
  good = bg(46, 84, 56), bad = bg(98, 44, 40), tint = bg(30, 43, 35),
}
C.cap = C.key .. C.ink
render.C = C
local CLEAR = "\27[H\27[2J"
local NBSP = "\194\160"

local CHAR = "[%z\1-\127\194-\244][\128-\191]*"

local function codepoint(ch)
  local b1 = ch:byte(1)
  if b1 < 0x80 then return b1 end
  if b1 < 0xE0 then return (b1 % 0x20) * 0x40 + ch:byte(2) % 0x40 end
  if b1 < 0xF0 then return (b1 % 0x10) * 0x1000 + (ch:byte(2) % 0x40) * 0x40 + ch:byte(3) % 0x40 end
  return (b1 % 0x08) * 0x40000 + (ch:byte(2) % 0x40) * 0x1000 + (ch:byte(3) % 0x40) * 0x40 + ch:byte(4) % 0x40
end

local function char_width(ch)
  local cp = codepoint(ch)
  if cp == 0xFE0F or cp == 0x200D then return 0 end
  if cp >= 0x1F000 then return 2 end                      -- emoji
  if cp >= 0x1100 and (cp <= 0x115F or (cp >= 0x2E80 and cp <= 0xA4CF) or (cp >= 0xAC00 and cp <= 0xD7A3)
    or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFF00 and cp <= 0xFF60)) then return 2 end -- CJK
  return 1
end

-- Between the keys of a chord in a keycap (⇧ ⌘ ↩): a thin space, one cell wide on screen.
local KEYGAP = "\226\128\137"
render.KEYGAP = KEYGAP

local function plain(s)
  return (s:gsub("\27%[[%d;?]*[%a]", ""):gsub("\27%][^\27]*\27\\", ""):gsub(NBSP, " "))
end

-- Plain text: no colours, no escape sequences, keycap padding as ordinary spaces, and a chord's
-- keys back together (⇧⌘↩), as you'd type them.
function render.strip(s)
  return (plain(s):gsub(KEYGAP, ""))
end

function render.width(s)
  local w = 0
  for ch in plain(s):gmatch(CHAR) do w = w + char_width(ch) end
  return w
end

-- Cut text to `cols` columns (by characters, never mid-UTF-8), adding … when cut.
local function fit(text, cols)
  if render.width(text) <= cols then return text end
  local out, w = {}, 0
  for ch in text:gmatch(CHAR) do
    local cw = char_width(ch)
    if w + cw > cols - 1 then break end
    out[#out + 1] = ch; w = w + cw
  end
  return table.concat(out) .. "…"
end

-- Word-wrap text to `width`, prefixing every line with `indent`.
local function wrap(text, width, indent)
  indent = indent or ""
  local out = {}
  for para in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for word in para:gmatch("%S+") do
      local candidate = (line == "") and word or (line .. " " .. word)
      if render.width(indent .. candidate) > width and line ~= "" then
        out[#out + 1] = indent .. line
        line = word
      else
        line = candidate
      end
    end
    out[#out + 1] = indent .. line
  end
  return out
end

local function add(lines, more) for _, l in ipairs(more) do lines[#lines + 1] = l end end

-- A keycap: one light key. NBSP padding keeps it one word when wrapping. `after` restores the
-- surrounding colours (inside a panel, the panel's).
-- Each key in a chord gets its own cell of space (⇧ ⌘ ↩), so the symbols don't run together.
local function cap(text, after)
  local parts = {}
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    -- A key's name after the modifiers (Space, F5) stays one part.
    local prev = parts[#parts]
    if prev and ch:match("^%w$") and prev:match("^%w+$") then parts[#parts] = prev .. ch else parts[#parts + 1] = ch end
  end
  -- A shortcut's keys are spaced (⇧ ⌘ D); a key's name on its own (esc, tab) is one word.
  local spaced = (#parts <= 5 and not text:match("^%a%a+$")) and table.concat(parts, KEYGAP) or text
  return C.cap .. NBSP .. spaced .. NBSP .. C.reset .. (after or "")
end
render.cap = cap

local MODS = keys.MODS
local LONE = { ["⏎"] = true, ["↩"] = true }

-- The learner's own key for a shortcut (lib/keys.lua), drawn straight away: a keycap per chord
-- (⌃A then D), or the action's name if they have no key for it. Never tokenized again, so
-- swapped keys stay swapped and named keys (⌃Space, ⌘F5) stay whole.
local function mine(p, after)
  if not p.key then return p.text end
  local parts = {}
  for chord in (p.text .. " then "):gmatch("(.-) then ") do parts[#parts + 1] = cap(chord, after) end
  return table.concat(parts, " then ")
end

-- Draw every shortcut in a text (⇧⌘D, ⌘1, ⌥⌘, a lone ⏎) as a keycap; the rest stays as is.
-- A shortcut the learner has rebound is drawn as theirs (lib/keys.lua). A key on its own, with no
-- modifier, is written between backticks: `V`, `q`, `Esc`.
function render.keycaps(text, after)
  local chars = {}
  for ch in text:gmatch(CHAR) do chars[#chars + 1] = ch end
  local out, i = {}, 1
  while i <= #chars do
    local ch = chars[i]
    if MODS[ch] then
      local key = ch
      i = i + 1
      while chars[i] and MODS[chars[i]] do key = key .. chars[i]; i = i + 1 end
      -- The key after the modifiers: a letter, a symbol, or punctuation like the . in ⌘. (a modifier
      -- alone never ends a sentence). Not a space or a closing bracket.
      if chars[i] and not chars[i]:match("^%s$") and chars[i] ~= ")" then key = key .. chars[i]; i = i + 1 end
      local p = keys.lookup(key)
      out[#out + 1] = p and mine(p, after) or cap(key, after)
    elseif LONE[ch] then
      out[#out + 1] = cap(ch, after); i = i + 1
    elseif ch == "`" and chars[i + 2] == "`" and chars[i + 1]:match("^%S$") then
      out[#out + 1] = cap(chars[i + 1], after); i = i + 3
    elseif ch == "`" and table.concat(chars, "", i, math.min(i + 4, #chars)) == "`Esc`" then
      out[#out + 1] = cap("Esc", after); i = i + 5
    else
      out[#out + 1] = ch; i = i + 1
    end
  end
  return table.concat(out)
end

-- A full-width band: `left` and `right` on a solid background.
local function band(left, right, width, color)
  right = right or ""
  local room = width - 2 - render.width(right) - (right ~= "" and 2 or 0)
  left = fit(left, math.max(4, room))
  local pad = width - 2 - render.width(left) - render.width(right)
  return color .. C.paper .. " " .. left .. string.rep(" ", math.max(right ~= "" and 1 or 0, pad)) .. right .. " " .. C.reset
end

local PANEL_TEXT = C.panel .. C.paper -- what keycaps restore to inside a panel

-- A dark panel around lines (each within width - 8).
-- Where the learner's keys go: true (the tutor has focus), false (somewhere else), nil (unknown).
-- Set for each screen by render.screen; the cues below only show when it's known.
local FOCUS = nil

-- footer: text for the panel's bottom padding row (a focus cue), so showing it moves nothing.
-- A panel with a footer slot (footer ~= nil, even "") keeps a blank row above and below it, for air.
local function panel(lines, width, footer)
  local out = {}
  local inner = width - 4
  local function row(text)
    local pad = inner - 2 - render.width(text)
    return "  " .. PANEL_TEXT .. "  " .. text .. PANEL_TEXT .. string.rep(" ", math.max(0, pad)) .. C.reset
  end
  out[#out + 1] = row("")
  for _, l in ipairs(lines) do out[#out + 1] = row(l) end
  if footer then out[#out + 1] = row("") end
  out[#out + 1] = row(footer or "")
  if footer then out[#out + 1] = row("") end
  return out
end

-- A task for the learner's pane while the tutor has the keys: say so in the panel's last row.
-- Otherwise "": the row stays reserved, so the cue appearing moves nothing.
local function pane_cue(width)
  if FOCUS ~= true then return "" end
  local text = (width - 8 >= 30) and "Click one of your panes first" or "Click your pane first"
  return C.ember .. "← " .. text .. PANEL_TEXT
end

-- The one primary action, drawn as a button. Without the keyboard (FOCUS == false) it greys out
-- and says to click here first, on the same row. quiet: no cue (⏎ is only a fallback there).
local function button(key, label, quiet)
  if FOCUS == false and not quiet then
    return "  " .. C.panel .. C.muted .. " " .. key .. "  " .. label .. " " .. C.reset .. "  " .. C.amber .. "click here first" .. C.reset
  end
  return "  " .. C.button .. C.ink .. C.bold .. " " .. key .. "  " .. label .. " " .. C.reset
end

-- Progress as segments: done, now, to come.
local function segments(done, total, width)
  if not total or total <= 0 then return nil end
  local cols = width - 2
  local seg = math.max(1, math.floor((cols - (total - 1)) / total))
  local out = {}
  for i = 1, total do
    local c = (i <= done) and C.moss or ((i == done + 1) and C.amber or C.track)
    out[#out + 1] = c .. string.rep("━", seg) .. C.reset
  end
  return " " .. table.concat(out, " ")
end

local function title_bar(m, width)
  local right = ""
  if m.mode == "step" and m.steps_total and m.steps_total > 0 then
    right = C.muted .. math.min((m.steps_done or 0) + 1, m.steps_total) .. " of " .. m.steps_total .. C.paper
  end
  return band(C.bold .. "🦖 " .. (m.chapter_title or "Tutor") .. C.reset .. C.bar .. C.paper, right, width, C.bar)
end

-- The bottom bar: just the keys that work on this screen.
-- The bottom of the screen: a hairline, then the keys that work here as small keycaps with
-- quiet labels, lined up with the content. Returns two rows.
local function status_bar(m, width, keys)
  local parts = {}
  for _, k in ipairs(keys or {}) do parts[#parts + 1] = cap(k[1]) .. " " .. C.muted .. k[2] .. C.reset end
  local row = "  " .. table.concat(parts, "   ")
  if render.width(row) > width then row = "  " .. cap(keys[#keys][1]) .. " " .. C.muted .. keys[#keys][2] .. C.reset end
  return "  " .. C.track .. string.rep("─", width - 4) .. C.reset, row
end

local screens = {}

-- The "why" under a title, in the muted colour.
local function note(out, text, w)
  if text then out[#out + 1] = ""; add(out, wrap(C.dust .. render.keycaps(text, C.dust) .. C.reset, w - 2, "  ")) end
end

local function diagram_lines(out, d, color)
  if not d then return end
  out[#out + 1] = ""
  for l in (d .. "\n"):gmatch("(.-)\n") do out[#out + 1] = "    " .. (color or C.dust) .. l .. C.reset end
end

-- What the learner just did, and why it matters (shown on top of what comes next): a softly
-- tinted card with a green edge, each part apart.
local function done_card(out, m, w)
  -- What the learner just did, and why it matters, on top of the next task (no ⏎ needed:
  -- their keys stay in their pane): a softly tinted card with a green edge, each part apart.
  local CARD = C.tint .. C.paper
  local inner = w - 4
  local function row(text)
    local pad = inner - 4 - render.width(text)
    out[#out + 1] = "  " .. C.tint .. C.moss .. "▌" .. "  " .. CARD .. text .. CARD .. string.rep(" ", math.max(0, pad)) .. " " .. C.reset
  end
  local function para(text, style, label, label_style)
    local lead = label and (label .. " ") or ""
    for i, l in ipairs(wrap(lead .. render.keycaps(text, CARD .. style), inner - 5)) do
      if i == 1 and label then l = label_style .. label .. C.reset .. CARD .. style .. l:sub(#label + 1) end
      row(style .. l)
    end
  end
  row("")
  para("✓ " .. m.done.title, C.moss .. C.bold)
  if m.done.learn then row(""); para(m.done.learn, "") end
  -- On a short pane (m.compact), the extras go so the task and the title bar stay on screen.
  if m.done.example and not m.compact then row(""); para(m.done.example, C.muted, "For example:", C.muted .. C.bold) end
  if m.done.habit and not m.compact then row(""); para(m.done.habit, "", "Good habit:", C.amber .. C.bold) end
  row("")
  out[#out + 1] = ""
end

function screens.step(m, w)
  local s, out = m.step, {}
  out[#out + 1] = ""
  if m.done then
    -- Above a reading page, the card stays short (title and meaning) so the page gets the room.
    local dm = m
    if s.read and not m.compact then dm = {}; for k, v in pairs(m) do dm[k] = v end; dm.compact = true end
    done_card(out, dm, w)
  end
  if m.message then add(out, wrap(C.amber .. render.keycaps(m.message, C.amber) .. C.reset, w - 2, "  ")); out[#out + 1] = "" end
  if s.read then
    -- A reading page: an idea behind Rex, in a few short paragraphs. ⏎ moves on.
    add(out, wrap(C.amber .. C.bold .. render.keycaps(s.title) .. C.reset, w - 2, "  "))
    for _, para in ipairs(s.body or {}) do out[#out + 1] = ""; add(out, wrap(render.keycaps(para), w - 2, "  ")) end
    if s.diagram then diagram_lines(out, s.diagram, C.amber) end
    out[#out + 1] = ""; out[#out + 1] = button("⏎", "Continue")
    return out, { { "m", "menu" } }
  end
  if s.demo then out[#out + 1] = "  " .. C.dust .. "Watch the tabs here" .. C.reset end
  if s.term then
    -- A new word, explained before it's used.
    add(out, wrap(C.amber .. "New: " .. C.bold .. s.term.word .. C.reset, w - 2, "  "))
    add(out, wrap(render.keycaps(s.term.text), w - 2, "  "))
    out[#out + 1] = ""
  end
  if s.where and m.here then
    -- Already in the pane this step needs: say so instead of where to go.
    add(out, wrap(C.moss .. "✓ " .. render.keycaps(s.where.here, C.moss) .. C.reset, w - 2, "  ")); out[#out + 1] = ""
  elseif s.setup then add(out, wrap(C.dust .. render.keycaps(s.setup, C.dust) .. C.reset, w - 2, "  ")); out[#out + 1] = "" end
  add(out, wrap(C.bold .. render.keycaps(s.title) .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  local how = {}
  if s.faded then
    add(how, wrap(C.amber .. "Your call: any way you like." .. PANEL_TEXT, w - 8))
  else
    local app = s.app and render.keycaps(s.app, PANEL_TEXT)
    local cli = s.cli and (C.moss .. "$ " .. PANEL_TEXT .. s.cli)
    local either = app and cli and (app .. "   " .. C.muted .. "or  " .. PANEL_TEXT .. cli)
    -- A short shortcut and its command share a line. Stacked, a keycap crowds the line below,
    -- so a blank row parts the two ways.
    if either and render.width(either) <= w - 8 then add(how, { either })
    else
      if app then add(how, wrap(app, w - 8)) end
      if app and cli then how[#how + 1] = "" end
      if cli then add(how, wrap((app and (C.muted .. "or  " .. PANEL_TEXT) or "") .. cli, w - 8)) end
    end
  end
  local doing = s.in_pane or not (s.self_report or s.demo or s.also_confirm)
  if #how > 0 then add(out, panel(how, w, doing and pane_cue(w) or nil)) end
  -- The why is explained after the step, on top of the next one; a step with its own `learn`
  -- text keeps the why here, as something to know before doing it.
  if s.learn then note(out, s.why, w) end
  if s.diagram then diagram_lines(out, s.diagram) end
  if m.hint then out[#out + 1] = ""; add(out, wrap(C.amber .. "Hint  " .. C.reset .. render.keycaps(m.hint), w - 2, "  ")) end
  if s.self_report or s.demo then
    out[#out + 1] = ""; add(out, wrap(C.amber .. render.keycaps(s.done_text or "When you've done it, press ⏎.") .. C.reset, w - 2, "  "))
    out[#out + 1] = ""; out[#out + 1] = button("⏎", "Done")
  elseif s.also_confirm then
    out[#out + 1] = ""; add(out, wrap(C.dust .. render.keycaps("I'll notice when you've done it. If I don't, press ⏎.", C.dust) .. C.reset, w - 2, "  "))
    out[#out + 1] = ""; out[#out + 1] = button("⏎", "Done", true)
  end
  if m.stuck then
    out[#out + 1] = ""
    add(out, wrap(C.amber .. "Stuck? " .. C.reset .. "Press " .. cap("?") .. " and " .. (m.agent_name or "the AI") .. " will look at what's wrong.", w - 2, "  "))
  end
  return out, { { "h", "hint" }, { "s", "skip" }, { "m", "menu" } }
end

-- Between the last step and the questions.
function screens.quiz_intro(m, w)
  local out = { "" }
  if m.done then done_card(out, m, w) end
  add(out, wrap(C.amber .. C.bold .. "Quick check" .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  local n = m.total or 0
  add(out, wrap(n .. " question" .. (n == 1 and "" or "s") .. " on what you just learned." ..
    (m.doing and " For some, you just do it in any pane." or ""), w - 2, "  "))
  out[#out + 1] = ""
  add(out, wrap(C.dust .. "Any you miss come back later, so they stick." .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  out[#out + 1] = button("⏎", "Start")
  return out, { { "m", "menu" } }
end

function screens.quiz(m, w)
  local it, out = m.item, { "" }
  local count = (m.warmup and "Warm-up " or "Question ") .. (m.n or 1) .. " of " .. (m.total or 1)
  local cue = ""
  if FOCUS == false and it.format ~= "do" then
    -- Answered with a key in the tutor, which doesn't have it: say so on this row.
    local text = (w - 4 - #count >= 22) and "click here to answer" or "click to answer"
    cue = string.rep(" ", math.max(2, w - 4 - #count - #text)) .. C.amber .. text .. C.reset
  end
  out[#out + 1] = "  " .. C.dust .. count .. C.reset .. cue
  out[#out + 1] = ""
  add(out, wrap(C.bold .. render.keycaps(it.prompt, C.bold) .. C.reset, w - 2, "  "))
  if it.diagram then diagram_lines(out, it.diagram, C.amber) end
  out[#out + 1] = ""
  if it.format == "do" then
    local how = (it.via == "cli") and "Type the command in any pane. I'll see it happen."
      or "Press the shortcut in any pane. I'll see it happen."
    add(out, panel(wrap(C.amber .. how .. PANEL_TEXT, w - 8), w, pane_cue(w)))
    out[#out + 1] = ""
    out[#out + 1] = "  " .. C.dust .. "Not sure? " .. C.reset .. cap("⏎") .. C.dust .. " shows choices" .. C.reset
  elseif it.format == "recall" then
    out[#out + 1] = "  " .. C.amber .. "›" .. C.reset .. " " .. C.bold .. (m.typed or "") .. C.reset .. C.amber .. "▏" .. C.reset
    if it.answer and it.answer:find("[⌘⇧⌥⌃]") then
      out[#out + 1] = "  " .. C.dust .. "Type keys as words, like shift cmd d." .. C.reset
    end
    out[#out + 1] = "  " .. C.dust .. render.keycaps("Stuck? ⏎ with nothing typed shows choices.", C.dust) .. C.reset
    if m.attempt_msg then out[#out + 1] = ""; add(out, wrap(C.amber .. render.keycaps(m.attempt_msg, C.amber) .. C.reset, w - 2, "  ")) end
  else
    for i, c in ipairs(it.choices or {}) do
      add(out, wrap(cap(string.char(96 + i)) .. "  " .. render.keycaps(c), w - 2, "  "))
      if i < #it.choices then out[#out + 1] = "" end
    end
  end
  return out, { { "m", "menu" } }
end

function screens.feedback(m, w)
  local out = { "" }
  if m.correct then
    out[#out + 1] = band("✓ Right", "", w, C.good)
  else
    out[#out + 1] = band("✗ Not quite", "", w, C.bad)
  end
  out[#out + 1] = ""
  if not m.correct and m.answer then
    add(out, wrap("The answer: " .. C.bold .. render.keycaps(m.answer) .. C.reset, w - 2, "  ")); out[#out + 1] = ""
  end
  if m.why then add(out, wrap(render.keycaps(m.why), w - 2, "  ")) end
  -- A note is something to do now (zoom back out), so it stands out.
  if m.note then out[#out + 1] = ""; add(out, wrap(C.amber .. render.keycaps(m.note, C.amber) .. C.reset, w - 2, "  ")) end
  out[#out + 1] = ""
  out[#out + 1] = button("⏎", "Next")
  return out, { { "m", "menu" } }
end

local DINO = {
  "               __",
  "              / _)",
  "     _.----._/ /",
  "    /         /",
  " __/ (  | (  |",
  "/__.-'|_|--|_|",
}

function screens.celebrate(m, w)
  local out = { "", band("🎉 " .. (m.title or "Nice!"), "", w, C.good), "" }
  if m.took then
    local mins = math.max(1, math.floor(m.took / 60 + 0.5))
    out[#out + 1] = "  " .. C.dust .. "Done in " .. mins .. " minute" .. (mins == 1 and "" or "s") .. "." .. C.reset
    out[#out + 1] = ""
  end
  -- With a workflow to show, the words get the room.
  if not m.practice then for _, l in ipairs(DINO) do out[#out + 1] = "  " .. C.amber .. l .. C.reset end end
  if m.mastered and #m.mastered > 0 then
    out[#out + 1] = ""
    out[#out + 1] = "  " .. C.bold .. "You can now" .. C.reset
    for _, skill in ipairs(m.mastered) do add(out, wrap(C.moss .. "✓ " .. C.reset .. render.keycaps(skill), w - 2, "  ")) end
  end
  if m.practice then
    -- How it's used in real work: a short recipe to take away.
    out[#out + 1] = ""
    out[#out + 1] = "  " .. C.amber .. C.bold .. "In practice: " .. m.practice.title .. C.reset
    for _, l in ipairs(m.practice.lines or {}) do
      for i, part in ipairs(wrap(render.keycaps(l), w - 6)) do
        out[#out + 1] = (i == 1 and ("  " .. C.amber .. "•" .. C.reset .. " ") or "    ") .. part
      end
    end
    if m.practice.diagram then diagram_lines(out, m.practice.diagram, C.amber) end
  end
  if m.due and m.due > 0 then
    out[#out + 1] = ""
    add(out, wrap(C.dust .. m.due .. " question" .. (m.due == 1 and "" or "s") ..
      " to review later: menu, then r." .. C.reset, w - 2, "  "))
  end
  out[#out + 1] = ""
  out[#out + 1] = button("⏎", "Continue")
  return out, {}
end

-- A chapter's state on the map: done, where you are, or still to come.
local function stars_of(ch)
  if ch.current then return C.amber .. "▸" .. C.reset end
  if ch.done then return C.moss .. "✓" .. C.reset end
  return C.track .. "·" .. C.reset
end

local function menu_rows(out, items)
  for _, i in ipairs(items) do out[#out + 1] = "  " .. cap(i[1]) .. "  " .. i[2]; out[#out + 1] = "" end
end

function screens.map(m, w)
  local out = { "", "  " .. C.bold .. "Your map" .. C.reset, "" }
  for _, tier in ipairs(m.tiers or {}) do
    local only = tier.chapters and #tier.chapters == 1 and tier.chapters[1].title == tier.name and tier.chapters[1]
    if only then
      out[#out + 1] = "  " .. stars_of(only) .. "  " .. C.bold .. tier.name .. C.reset ..
        (only.current and (C.amber .. "  ◂ you are here" .. C.reset) or "")
    else
      out[#out + 1] = "  " .. (tier.locked and C.dust or C.bold) .. tier.name .. C.reset
      for _, ch in ipairs(tier.chapters or {}) do
        local name = ch.current and (C.amber .. C.bold .. ch.title .. C.reset .. C.amber .. "  ◂ you are here" .. C.reset)
          or (ch.locked and (C.dust .. ch.title .. C.reset) or ch.title)
        add(out, wrap(stars_of(ch) .. "  " .. name, w - 2, "    "))
      end
    end
    out[#out + 1] = ""
  end
  out[#out + 1] = button("⏎", "Back to the tutorial")
  return out, {}
end

-- The whole course is done.
function screens.finale(m, w)
  local function center(text, style)
    local pad = math.max(0, math.floor((w - render.width(text)) / 2))
    return string.rep(" ", pad) .. (style or "") .. text .. C.reset
  end
  -- A scatter of confetti around the headline.
  local function confetti(pattern)
    local colours, n, row = { C.amber, C.moss, C.ember, C.paper }, 0, {}
    for ch in pattern:gmatch(CHAR) do
      if ch == " " then row[#row + 1] = " " else n = n + 1; row[#row + 1] = colours[(n - 1) % #colours + 1] .. ch .. C.reset end
    end
    local text = table.concat(row)
    local pad = math.max(0, math.floor((w - render.width(text)) / 2))
    return string.rep(" ", pad) .. text
  end
  local out = { "" }
  out[#out + 1] = confetti("✦   ·    ✧     ·   ✦    ·   ✧")
  out[#out + 1] = center("✦  You did it!  ✦", C.amber .. C.bold)
  out[#out + 1] = confetti("·   ✧    ·   ✦     ·    ✧   ·")
  out[#out + 1] = ""
  local widest = 0
  for _, l in ipairs(DINO) do widest = math.max(widest, render.width(l)) end
  local left = string.rep(" ", math.max(0, math.floor((w - widest) / 2)))
  for _, l in ipairs(DINO) do out[#out + 1] = left .. C.moss .. l .. C.reset end
  out[#out + 1] = ""
  local mins = m.minutes or 0
  local span = mins >= 90 and (math.floor((mins + 30) / 60) .. " hours") or (mins .. " minutes")
  local hours = (m.measured and "" or "about ") .. span
  add(out, wrap(C.bold .. "You finished the Rex tutorial: " .. (m.chapters or 0) .. " chapters, " .. hours .. " of Rex." .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  out[#out + 1] = "  " .. C.dust .. "You can now" .. C.reset
  for _, win in ipairs(m.wins or {}) do
    for i, l in ipairs(wrap(render.keycaps(win), w - 6)) do
      out[#out + 1] = (i == 1 and ("  " .. C.moss .. "✓ " .. C.reset) or "    ") .. l
    end
  end
  out[#out + 1] = ""
  out[#out + 1] = "  " .. C.track .. string.rep("─", w - 4) .. C.reset
  out[#out + 1] = ""
  out[#out + 1] = "  " .. C.amber .. C.bold .. "What next" .. C.reset
  add(out, wrap(C.dust .. "Use Rex for your real work today: a session per project, a tab per job. The docs are at superlogical.com/rex/docs." .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  for _, i in ipairs({ { "r", "review questions" }, { "c", "go back to a chapter" }, { "q", "close the tutor" } }) do
    out[#out + 1] = "  " .. cap(i[1]) .. "  " .. i[2]
  end
  return out, {}
end

function screens.intro(m, w)
  local out = { "" }
  local c = m.course
  if c then
    -- Where this chapter sits: its part, the part's chapters, and the whole course.
    local right = c.part > 0 and ("Part " .. c.part .. " of " .. c.parts) or ""
    local pad = w - 4 - render.width(c.name) - render.width(right)
    out[#out + 1] = "  " .. C.amber .. C.bold .. c.name .. C.reset .. string.rep(" ", math.max(1, pad)) .. C.dust .. right .. C.reset
    if #c.chapters > 1 then
      out[#out + 1] = ""
      for _, x in ipairs(c.chapters) do
        if x.current then
          local mins = x.minutes and ("about " .. x.minutes .. " min") or ""
          local gap = w - 6 - render.width(x.title) - render.width(mins)
          out[#out + 1] = "  " .. C.amber .. "▸ " .. C.bold .. x.title .. C.reset .. string.rep(" ", math.max(2, gap)) .. C.dust .. mins .. C.reset
        elseif x.done then
          out[#out + 1] = "  " .. C.moss .. "✓ " .. C.reset .. C.dust .. x.title .. C.reset
        else
          out[#out + 1] = "  " .. C.track .. "· " .. C.reset .. C.dust .. x.title .. C.reset
        end
      end
    elseif m.minutes then
      out[#out + 1] = "  " .. C.dust .. "About " .. m.minutes .. " minutes" .. C.reset
    end
    -- The whole course, as one thin bar.
    local cols = w - 4
    local filled = c.total > 0 and math.floor(cols * c.done / c.total + 0.5) or 0
    out[#out + 1] = ""
    out[#out + 1] = "  " .. C.moss .. string.rep("━", filled) .. C.track .. string.rep("━", cols - filled) .. C.reset
    out[#out + 1] = "  " .. C.dust .. (c.done > 0 and (c.done .. " of " .. c.total .. " chapters done") or (c.total .. " chapters in all")) .. C.reset
    out[#out + 1] = ""
    out[#out + 1] = "  " .. C.track .. string.rep("─", w - 4) .. C.reset
    out[#out + 1] = ""
  elseif m.minutes then
    out[#out + 1] = "  " .. C.dust .. "About " .. m.minutes .. " minutes" .. C.reset; out[#out + 1] = ""
  end
  if m.keyboard then
    -- Shortcuts are shown for a US keyboard; say so on another layout.
    add(out, wrap(C.amber .. render.keycaps("Your keyboard is set to " .. m.keyboard .. ". Shortcuts here are shown as on a US keyboard, so a few, like ⌘= or ⌘/, may be on other keys. ⇧⌘P shows each action with the shortcut for your keyboard.", C.amber) .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
  end
  if m.own_keys then
    -- Some of the learner's shortcuts differ from Rex's defaults: say the tutor uses theirs.
    add(out, wrap(C.dust .. "Shortcuts here are your own: where you've changed one, I show your key." .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
  end
  for i, l in ipairs(m.lines or {}) do
    add(out, wrap(render.keycaps(l), w - 2, "  "))
    if i < #m.lines then out[#out + 1] = "" end
  end
  diagram_lines(out, m.diagram, C.amber)
  out[#out + 1] = ""
  out[#out + 1] = button("⏎", "Start")
  return out, { { "m", "menu" } }
end

function screens.boss(m, w)
  local out = { band("Final challenge", FOCUS == true and (C.amber .. "click your new tab" .. C.paper) or "", w, C.bar), "" }
  add(out, wrap(C.amber .. render.keycaps("Open a new tab with ⌘T, then build this layout in it.", C.amber) .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  add(out, wrap(C.bold .. render.keycaps(m.goal or "", C.bold) .. C.reset, w - 2, "  "))
  diagram_lines(out, m.diagram, C.amber)
  out[#out + 1] = ""
  out[#out + 1] = "  " .. C.amber .. C.bold .. (m.elapsed or 0) .. "s" .. C.reset ..
    C.dust .. "  aim for " .. (m.target or "?") .. "s or less" .. C.reset
  return out, { { "s", "give up" }, { "m", "menu" } }
end


function screens.menu(m, w)
  local out = { "", "  " .. C.bold .. "Menu" .. C.reset, "" }
  local rows = { { "⏎", "back to the tutorial" }, { "c", "go to a chapter" }, { "r", "review (" .. (m.due or 0) .. " due)" },
    { "p", "your map" } }
  if m.helper then rows[#rows + 1] = { "a", "AI helper" } end
  rows[#rows + 1] = { "q", "close the tutor (progress is saved)" }
  menu_rows(out, rows)
  return out, {}
end

-- Ask the AI: a question box, then "thinking", then the answer (with one action button, if any).
function screens.ask(m, w)
  local out = { "" }
  add(out, wrap(C.amber .. C.bold .. "Ask " .. (m.agent or "the AI") .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  if m.state == "typing" then
    add(out, wrap(C.dust .. "Anything about Rex or this step. It answers here, in a few lines." .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
    add(out, wrap("› " .. (m.text or "") .. C.amber .. "▍" .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
    return out, { { "⏎", "ask" }, { "esc", "back" } }
  end
  add(out, wrap(C.dust .. "› " .. (m.text or "") .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  if m.state == "thinking" then
    out[#out + 1] = "  " .. C.dust .. "Thinking…" .. C.reset
    return out, { { "⏎", "back" } }
  end
  add(out, wrap(m.answer or "", w - 2, "  "))
  out[#out + 1] = ""
  if m.action then out[#out + 1] = button("g", m.action.label or "Do it") end
  return out, { { "⏎", "back" }, { "?", "ask more" } }
end

-- The AI helper offer: what the tutor is (the first time), then one row per agent on this Mac.
function screens.helper(m, w)
  local list = m.agents or {}
  local out = { "" }
  if m.first then
    add(out, wrap(C.amber .. C.bold .. "🦖 Welcome to Rex Tutor" .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
    add(out, wrap("You learn Rex by using it. Each step shows what to try, and I tick it off as soon as you've done it.", w - 2, "  "))
    out[#out + 1] = ""
  end
  add(out, wrap(C.bold .. "Learn with an AI agent?" .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  add(out, wrap("Use an agent installed on this Mac. Press ? any time to ask it something: it knows which step you're on and answers right here. It won't do the steps for you.", w - 2, "  "))
  out[#out + 1] = ""
  for i, a in ipairs(list) do out[#out + 1] = button(tostring(i), "Use " .. a.name) end
  out[#out + 1] = ""
  add(out, wrap(cap("n") .. C.dust .. "  Not now. Press " .. C.reset .. cap("?") .. C.dust .. " later to turn it on." .. C.reset, w - 2, "  "))
  return out, {}
end

-- What's new, once after an update: a few lines, then the new chapter or carry on.
function screens.news(m, w)
  local out = { "" }
  add(out, wrap(C.amber .. C.bold .. "🦖 " .. (m.title or "What's new") .. C.reset, w - 2, "  "))
  for _, l in ipairs(m.lines or {}) do
    out[#out + 1] = ""
    for i, part in ipairs(wrap(render.keycaps(l), w - 6)) do
      out[#out + 1] = (i == 1 and ("  " .. C.amber .. "•" .. C.reset .. " ") or "    ") .. part
    end
  end
  out[#out + 1] = ""
  if m.chapter then
    out[#out + 1] = button("g", "Try it now")
    out[#out + 1] = ""
    add(out, wrap(C.dust .. "When you finish it, you're back where you were." .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
    out[#out + 1] = "  " .. cap("⏎") .. C.dust .. "  not now, carry on" .. C.reset
    return out, {}
  end
  if m.needs then
    local how = m.needs == "install" and " needs the tutor's latest entries in ⇧⌘P. Install the tutor again, and I'll offer it to you."
      or " needs a newer Rex. When you update Rex, I'll offer it to you."
    add(out, wrap(C.dust .. render.keycaps((m.chapter_name or "The new chapter") .. how, C.dust) .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
  end
  if m.ahead then
    add(out, wrap(C.dust .. (m.chapter_name or "The new chapter") .. " is coming up in your course." .. C.reset, w - 2, "  "))
    out[#out + 1] = ""
  end
  out[#out + 1] = button("⏎", "Carry on")
  return out, {}
end

-- A chapter this Rex can't show yet.
local GATE = {
  version = { "This chapter is about panes that aren't terminals: a file browser, a viewer, and blocks you write yourself.",
    "Your Rex doesn't have these yet. Update Rex to get them (Rex Server 1.1 or newer).",
    "Not offered 1.1 yet? It's on the preview channel: Settings, Server, Server Version.",
    "After you update, I'll offer you this chapter." },
  install = { "This chapter is about panes that aren't terminals: a file browser, a viewer, and blocks you write yourself.",
    "It needs the tutor's entries in ⇧⌘P, and they aren't installed, or they're from an older version.",
    "Install the tutor again (its README says how, under Update), and I'll offer you this chapter. Your progress stays." },
}
function screens.gate(m, w)
  local out = { "" }
  add(out, wrap(C.amber .. C.bold .. (m.title or "") .. C.reset, w - 2, "  "))
  for _, l in ipairs(GATE[m.reason] or GATE.version) do
    out[#out + 1] = ""
    add(out, wrap(render.keycaps(l), w - 2, "  "))
  end
  out[#out + 1] = ""
  out[#out + 1] = button("⏎", m.stay and "Back" or "Carry on")
  return out, {}
end

function screens.choose(m, w)
  local out = { "", "  " .. C.bold .. "Go to a chapter" .. C.reset, "  " .. C.dust .. "Your progress stays." .. C.reset, "" }
  for _, ch in ipairs(m.chapters or {}) do
    local title = ch.current and (C.amber .. ch.title .. C.reset) or ch.title
    add(out, wrap(cap(ch.key) .. "  " .. stars_of(ch) .. "  " .. title, w - 2, "  "))
  end
  out[#out + 1] = ""
  out[#out + 1] = "  " .. C.dust .. "Press a letter, or " .. C.reset .. cap("⏎") .. C.dust .. " to go back." .. C.reset
  return out, {}
end

function screens.notice(m, w)
  local out = { "" }
  add(out, wrap(C.amber .. C.bold .. (m.title or "Heads up") .. C.reset, w - 2, "  "))
  out[#out + 1] = ""
  add(out, wrap(render.keycaps(m.text or ""), w - 2, "  "))
  out[#out + 1] = ""
  if m.kind == "missing_fixture" then
    out[#out + 1] = button("⏎", "Rebuild it")
    return out, { { "s", "skip step" } }
  elseif m.kind == "quit" then
    out[#out + 1] = button("q", "Close")
    out[#out + 1] = ""
    out[#out + 1] = "  " .. cap("⏎") .. C.dust .. "  stay" .. C.reset
    return out, {}
  end
  out[#out + 1] = button("⏎", "Continue")
  return out, {}
end

local ASKABLE = { intro = true, step = true, boss = true, celebrate = true, finale = true, map = true }

-- height: the pane's rows, when known; the status bar then sits on the last line.
function render.screen(m, width, height)
  width = width or 48
  FOCUS = m.focused
  local lines = {}
  if m.banner then add(lines, wrap(C.amber .. C.bold .. render.keycaps(m.banner) .. C.reset, width, " ")) end
  lines[#lines + 1] = title_bar(m, width)
  local seg = m.mode == "step" and segments(m.steps_done or 0, m.steps_total, width)
  if seg then lines[#lines + 1] = seg end
  local body = screens[m.mode]
  if not body then error("render: unknown mode " .. tostring(m.mode)) end
  local out, keys = body(m, width)
  -- With an AI agent chosen, ? is in the key bar wherever it works (not in quizzes).
  if m.ask_on and keys and #keys > 0 and ASKABLE[m.mode] then
    local has = false
    for _, k in ipairs(keys) do if k[1] == "?" then has = true end end
    if not has then table.insert(keys, #keys, { "?", "ask AI" }) end
  end
  add(lines, out)
  while #lines > 1 and lines[#lines] == "" do lines[#lines] = nil end
  local need = #lines + ((keys and #keys > 0) and 3 or 0) -- a blank, the hairline, the keys
  if height and need > height and not m.compact and m.done then
    local c = {}
    for k, v in pairs(m) do c[k] = v end
    c.compact = true
    return render.screen(c, width, height)
  end
  -- The bottom bar shows the keys that work here; with none, there's no bar (an empty one looks
  -- broken). It sits on the pane's last line when the height is known.
  if keys and #keys > 0 then
    lines[#lines + 1] = ""
    local rule, row = status_bar(m, width, keys)
    if height then
      for _ = #lines + 1, height - 2 do lines[#lines + 1] = "" end
    end
    lines[#lines + 1] = rule
    lines[#lines + 1] = row
  end
  -- No newline after the last line: a full last line must not scroll the screen.
  return CLEAR .. table.concat(lines, "\n")
end

return render

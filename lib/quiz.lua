-- Quiz answer checking (pure).
local quiz = {}

local MOD_ORDER = { "ctrl", "alt", "shift", "cmd" }
local MOD_ALIAS = {
  cmd = "cmd", command = "cmd", ["⌘"] = "cmd",
  shift = "shift", ["⇧"] = "shift",
  alt = "alt", opt = "alt", option = "alt", ["⌥"] = "alt",
  ctrl = "ctrl", control = "ctrl", ["⌃"] = "ctrl",
}
local KEY_ALIAS = {
  enter = "enter", ["return"] = "enter", ["↩"] = "enter", ["⏎"] = "enter",
  left = "left", ["←"] = "left", right = "right", ["→"] = "right",
  up = "up", ["↑"] = "up", down = "down", ["↓"] = "down",
  tab = "tab", esc = "esc", escape = "esc", space = "space",
  ["−"] = "-", ["-"] = "-", ["="] = "=", ["+"] = "+", ["/"] = "/", ["."] = ".", [","] = ",",
  ["["] = "[", ["]"] = "]",
}
local SYMBOLS = { "⌘", "⇧", "⌥", "⌃", "↩", "⏎", "←", "→", "↑", "↓", "−" }

-- Canonical "mod+mod+key" (modifiers in a fixed order), or nil if `s` isn't a shortcut.
function quiz.normalize_keys(s)
  if type(s) ~= "string" then return nil end
  s = s:lower()
  -- Spread symbols out so they become their own tokens.
  for _, sym in ipairs(SYMBOLS) do s = s:gsub(sym, " " .. sym .. " ") end
  -- A trailing "-" or "+" after a separator is the key itself (cmd+- , ⌘-).
  local trailing
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  local last = s:sub(-1)
  if (last == "-" or last == "+") and #s > 1 then
    trailing = last
    s = s:sub(1, -2)
  end
  s = s:gsub("[%+%-]", " ")
  local mods, key = {}, nil
  for tok in s:gmatch("%S+") do
    if MOD_ALIAS[tok] then
      mods[MOD_ALIAS[tok]] = true
    else
      if key then return nil end
      key = KEY_ALIAS[tok] or ((#tok == 1) and tok) or nil
      if not key then return nil end
    end
  end
  if trailing then
    if key then return nil end
    key = trailing
  end
  if not key then return nil end
  local parts = {}
  for _, m in ipairs(MOD_ORDER) do if mods[m] then parts[#parts + 1] = m end end
  if #parts == 0 and #key == 1 then return nil end -- a bare letter isn't a shortcut answer
  parts[#parts + 1] = key
  return table.concat(parts, "+")
end

local function norm_cmd(s)
  if type(s) ~= "string" then return nil end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):lower())
end

local function choice_index(input)
  if type(input) == "number" then return input end
  if type(input) ~= "string" then return nil end
  local c = input:lower():match("^%s*(%S)%s*$")
  if not c then return nil end
  if c:match("%d") then return tonumber(c) end
  local b = c:byte() - ("a"):byte() + 1
  if b >= 1 and b <= 26 then return b end
  return nil
end
quiz.choice_index = choice_index

local function matches(candidate, input)
  local ck, ik = quiz.normalize_keys(candidate), quiz.normalize_keys(input)
  if ck and ik then return ck == ik end
  return norm_cmd(candidate) == norm_cmd(input)
end

function quiz.check(item, input)
  if item.format == "recall" then
    if matches(item.answer, input) then return true end
    for _, alt in ipairs(item.accept or {}) do
      if matches(alt, input) then return true end
    end
    return false
  end
  return choice_index(input) == item.correct
end

-- A recall item turned into a choice question (after two misses).
function quiz.fallback(item)
  local choices, correct = {}, nil
  for i, c in ipairs(item.choices or {}) do
    choices[i] = c
    if not correct and matches(c, item.answer) then correct = i end
  end
  if not correct then
    choices[#choices + 1] = item.answer
    correct = #choices
  end
  return { id = item.id, chapter = item.chapter, format = "choice", prompt = item.prompt,
    diagram = item.diagram, choices = choices, correct = correct, why = item.why }
end

return quiz

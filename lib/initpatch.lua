-- Add or remove Rex Tutor's block in the learner's init.lua. Pure text edits, plain-text search
-- only (no Lua patterns on the user's config), and remove(add(x)) == x for any x.
local initpatch = {}

local OPEN = "-- >>> rex-tutor (added by Tutor; remove this block or run \"Uninstall Tutor\") >>>\n"
local BODY = 'pcall(dofile, os.getenv("HOME") .. "/.local/share/rex-tutor/plugin.lua")\n'
local CLOSE = "-- <<< rex-tutor <<<\n"
-- When the config didn't end with a newline, add() inserts one before the block and uses this
-- closing marker, so remove() knows to take it back out.
local CLOSE_NL = "-- <<< rex-tutor (newline added) <<<\n"

initpatch.BLOCK = OPEN .. BODY .. CLOSE

-- Blocks are recognised by a stable prefix, never by the full marker line: the wording after it may
-- change between versions, and an older block must still be found (and never duplicated). Blocks
-- from before the rename (rex-quest) count too, so installing replaces them and uninstall removes them.
local KINDS = {
  { open = "-- >>> rex-tutor", close = CLOSE, close_nl = CLOSE_NL },
  { open = "-- >>> rex-quest", close = "-- <<< rex-quest <<<\n", close_nl = "-- <<< rex-quest (newline added) <<<\n" },
}

local function find_kind(text, kind, from)
  local s = text:find(kind.open, from or 1, true)
  while s and s > 1 and text:sub(s - 1, s - 1) ~= "\n" do
    s = text:find(kind.open, s + 1, true)
  end
  if not s then return nil end
  local cs, ce = text:find(kind.close, s, true)
  local ns, ne = text:find(kind.close_nl, s, true)
  if ns and (not cs or ns < cs) then return s, ne, true end
  if ce then return s, ce, false end
  return nil
end

-- The first block of any kind.
local function find_block(text, from)
  local best
  for _, k in ipairs(KINDS) do
    local s, e, nl = find_kind(text, k, from)
    if s and (not best or s < best[1]) then best = { s, e, nl } end
  end
  if best then return best[1], best[2], best[3] end
  return nil
end

function initpatch.has(text)
  return find_block(text) ~= nil
end

-- plugin_path: an absolute path to load instead of the default ~/.local/share/rex-tutor/plugin.lua.
function initpatch.add(text, plugin_path)
  if initpatch.has(text) then return text, false end
  local body = plugin_path and string.format("pcall(dofile, %q)\n", plugin_path) or BODY
  if text ~= "" and text:sub(-1) ~= "\n" then
    return text .. "\n" .. OPEN .. body .. CLOSE_NL, true
  end
  return text .. OPEN .. body .. CLOSE, true
end

-- Remove every Rex Tutor block (current or older wording, duplicates included).
function initpatch.remove(text)
  local changed = false
  while true do
    local s, e, added_nl = find_block(text)
    if not s then break end
    local before, after = text:sub(1, s - 1), text:sub(e + 1)
    -- Take back the newline add() inserted only if nothing was added after the block since;
    -- otherwise the learner's next line would be glued onto their old last line.
    if added_nl and after == "" and before:sub(-1) == "\n" then before = before:sub(1, -2) end
    text, changed = before .. after, true
  end
  return text, changed
end

-- Exactly one current block: drop old or duplicate blocks, then add the current one.
function initpatch.ensure(text, plugin_path)
  local new = initpatch.add((initpatch.remove(text)), plugin_path)
  return new, new ~= text
end

return initpatch

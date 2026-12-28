-- What's new, shown once to someone who already has progress when they first start a newer tutor.
-- Only the latest news is kept: `version` is the release it came with, `chapter` the one it can open.
local news = {}

news.LATEST = {
  version = "1.3.0",
  title = "New in Rex Tutor",
  chapter = "03b-copy",
  lines = {
    "A new chapter, Find and copy: search a long log with ⌘F, then copy from it without the mouse, using Vim's keys. About 8 minutes.",
    "In Tabs: swap two panes, and resize them.",
    "In Panes: Rex can now ask before it closes a busy pane.",
  },
}

local function parts(v)
  local out = {}
  for n in tostring(v or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
  return out
end

-- Is version a older than b?
function news.older(a, b)
  local x, y = parts(a), parts(b)
  for i = 1, math.max(#x, #y) do
    if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) < (y[i] or 0) end
  end
  return false
end

-- Has the learner done anything yet? If not, nothing is new to them.
function news.started(s)
  return s.phase == "done" or #(s.done_chapters or {}) > 0 or (tonumber(s.step) or 1) > 1
end

-- The news to show for this progress, or nil.
function news.due(s)
  if not news.older(s.seen, news.LATEST.version) or not news.started(s) then return nil end
  return news.LATEST
end

return news

-- Spaced review with Leitner boxes, measured in chapters completed (pure).
-- store.leitner[item_id] = {box = 1..5, seen = chapters_done when last answered, priority = bool}
local leitner = {}

-- Chapters to wait before an item in box N is due again. Box 5 is retired.
leitner.INTERVAL = { 1, 2, 4, 8 }

function leitner.record(store, item_id, correct, confident, chapters_done)
  store.leitner = store.leitner or {}
  local e = store.leitner[item_id] or { box = 1 }
  if correct then
    e.box = math.min(e.box + 1, 5)
    e.priority = nil
  else
    e.box = 1
    e.priority = confident and true or nil
  end
  e.seen = chapters_done
  store.leitner[item_id] = e
  return e
end

function leitner.due(store, chapters_done)
  local out = {}
  for id, e in pairs(store.leitner or {}) do
    local wait = leitner.INTERVAL[e.box]
    if wait and chapters_done - (e.seen or 0) >= wait then out[#out + 1] = id end
  end
  local L = store.leitner
  table.sort(out, function(a, b)
    local pa, pb = L[a].priority and 1 or 0, L[b].priority and 1 or 0
    if pa ~= pb then return pa > pb end
    if L[a].box ~= L[b].box then return L[a].box < L[b].box end
    return a < b
  end)
  return out
end

-- Up to n due items for a chapter's warm-up: none from the current chapter, and at most
-- ceil(n/2) from any one chapter, so earlier topics are interleaved.
function leitner.warmup(store, items_by_id, current_chapter, chapters_done, n)
  local cap = math.ceil(n / 2)
  local per, out = {}, {}
  for _, id in ipairs(leitner.due(store, chapters_done)) do
    local item = items_by_id[id]
    if item and item.chapter ~= current_chapter and (per[item.chapter] or 0) < cap then
      out[#out + 1] = item
      per[item.chapter] = (per[item.chapter] or 0) + 1
      if #out >= n then break end
    end
  end
  return out
end

return leitner

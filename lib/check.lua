-- Predicate helpers for chapter steps. ctx = {view = lab session view, lab = {name = block_id}, ev, via}.
local layout = require("lib.layout")

local check = {}

function check.win(ctx, name)
  local id = ctx.lab[name]
  if not id then return nil end
  for _, w in ipairs(ctx.view.windows or {}) do
    if layout.rects(w)[id] then return w end
  end
  return nil
end

function check.count(win)
  local n = 0
  for _ in pairs(win and layout.rects(win) or {}) do n = n + 1 end
  return n
end

-- Does the window's tiled layout contain a split in direction "H" or "V"?
function check.has(win, dir)
  return win ~= nil and layout.skeleton(win):find(dir .. "(", 1, true) ~= nil
end

-- At least n panes, all side by side (only horizontal splits).
function check.row(win, n)
  if not win then return false end
  local sk = layout.skeleton(win)
  return not sk:find("V", 1, true) and check.count(win) >= n
end

function check.windows(ctx) return #(ctx.view.windows or {}) end

function check.window_labeled(ctx, label)
  local want = label:lower()
  for _, w in ipairs(ctx.view.windows or {}) do
    if (w.label or ""):lower() == want then return w end
  end
  return nil
end

-- How many tabs carry this label (and, optionally, hold at least min_panes panes)?
function check.count_labeled(ctx, label, min_panes)
  local want, n = label:lower(), 0
  for _, w in ipairs(ctx.view.windows or {}) do
    if (w.label or ""):lower() == want and check.count(w) >= (min_panes or 0) then n = n + 1 end
  end
  return n
end

function check.same_window(ctx, a, b)
  local wa, wb = check.win(ctx, a), check.win(ctx, b)
  return wa ~= nil and wa == wb
end

function check.label(ctx, name)
  local id = ctx.lab[name]
  for _, w in ipairs(ctx.view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == id then return b.label end
      end
    end
  end
  return nil
end

function check.focused(ctx, name)
  local w = check.win(ctx, name)
  return w and w.focused_block_id or nil
end

function check.present(ctx, name)
  return check.win(ctx, name) ~= nil
end

-- The learner's app displayed (claimed) a fixture pane — they opened its session.
function check.claimed_by_app(ctx, name)
  if ctx.owners then
    for _, o in ipairs(ctx.owners) do
      if o.block_id == ctx.lab[name] and o.app then return true end
    end
    return false
  end
  local ev = ctx.ev
  if not ev or ev.type ~= "block_owner_changed" or ctx.via ~= "app" then return false end
  local p = ev.payload or ev
  return p.block_id == ctx.lab[name]
end

-- The Rex app (re)connected: the "quit and reopen" step. Only app clients reach a step.
function check.app_joined(ctx)
  return ctx.server_ev ~= nil and ctx.server_ev.type == "client_joined"
end

-- One number for "show me" quiz questions, read across every lab tab: how many panes are zoomed,
-- how many panes, side-by-side splits, stacked splits, or tabs there are.
function check.measure(ctx, what)
  local n = 0
  for _, w in ipairs(ctx.view.windows or {}) do
    if what == "zoomed" then
      if w.zoomed_block_id then n = n + 1 end
    elseif what == "panes" then
      n = n + check.count(w)
    elseif what == "hsplits" or what == "vsplits" then
      local _, c = layout.skeleton(w):gsub(what == "hsplits" and "H%(" or "V%(", "")
      n = n + c
    elseif what == "windows" then
      n = n + 1
    else
      error("check.measure: unknown measure " .. tostring(what))
    end
  end
  return n
end

-- Moving and resizing panes, in any tab: note every tab's tree when the step starts, then look for a
-- change that isn't something else (a split, a closed pane, a pane from another tab).
local function pane_set(tree)
  local ids = {}
  for id in tree:gmatch("[^HV(),]+[^(),]*") do ids[#ids + 1] = id end
  table.sort(ids)
  return table.concat(ids, ",")
end

function check.arrangement(ctx)
  local out = {}
  for _, w in ipairs(ctx.view.windows or {}) do
    local tree, ratios = layout.tree(w)
    out[w.window_id] = { tree = tree, ratios = ratios, panes = pane_set(tree) }
  end
  return out
end

-- Did a tab's panes change places since `snap`? The same panes, in another order. A tab whose panes
-- came or went is noted afresh, so what happens there next still counts.
function check.rearranged(ctx, snap)
  for wid, now in pairs(check.arrangement(ctx)) do
    local was = snap[wid]
    if not was or was.panes ~= now.panes then snap[wid] = now
    elseif was.tree ~= now.tree then return true end
  end
  return false
end

-- Did the line between two panes move since `snap`? The same panes in the same places, with
-- another share of the room.
local MOVED = 0.02
function check.resized(ctx, snap)
  for wid, now in pairs(check.arrangement(ctx)) do
    local was = snap[wid]
    if not was or was.tree ~= now.tree then snap[wid] = now
    else
      for i, r in ipairs(now.ratios) do if math.abs(r - (was.ratios[i] or r)) >= MOVED then return true end end
    end
  end
  return false
end

-- What the named pane printed since the step started, without spaces and line breaks, so a line the
-- terminal wrapped still reads as one.
function check.squashed(ctx, name)
  local id = ctx.lab and ctx.lab[name]
  return id and (((ctx.outputs or {})[id] or ""):gsub("%s+", "")) or ""
end

-- A "type this command" step: did a pane print TEXT since the step started? (ctx.output)
function check.output_has(ctx, text)
  return (ctx.output or ""):find(text, 1, true) ~= nil
end

-- How many floating panes the learner has, across the tutor's tabs: all of them, or those in one
-- state ("minimized"). The tutor's own floating window never counts: not the current one
-- (ctx.viewer), nor one it's just replacing while it moves tabs (they're all labelled Tutor).
function check.floating(ctx, state)
  local n = 0
  for _, w in ipairs(ctx.view.windows or {}) do
    for _, l in ipairs(w.layers or {}) do
      if l.kind == "floating" then
        local mine = false
        for _, b in ipairs(l.blocks or {}) do if b.block_id == ctx.viewer or b.label == "Tutor" then mine = true end end
        if not mine and (state == nil or l.state == state) then n = n + #(l.blocks or {}) end
      end
    end
  end
  return n
end

-- How many panes of one type (rex block types) are open in the tutor's tabs.
function check.flavor_count(ctx, flavor)
  local n = 0
  for _, w in ipairs(ctx.view.windows or {}) do
    for _, l in ipairs(w.layers or {}) do
      for _, b in ipairs(l.blocks or {}) do if b.flavor == flavor then n = n + 1 end end
    end
  end
  return n
end

-- The practice block's open cards: { title, items } each. None if they can't be read.
function check.cards(ctx)
  return ctx.cards and ctx.cards() or {}
end

-- Did the named fixture pane print TEXT since the step started?
function check.output_in(ctx, name, text)
  local id = ctx.lab and ctx.lab[name]
  return id ~= nil and ((ctx.outputs or {})[id] or ""):find(text, 1, true) ~= nil
end

-- Did any pane except the named one print TEXT since the step started? (Reading a pane from another.)
function check.output_except(ctx, name, text)
  local skip = ctx.lab and ctx.lab[name]
  for id, out in pairs(ctx.outputs or {}) do
    if id ~= skip and out:find(text, 1, true) then return true end
  end
  return false
end

return check

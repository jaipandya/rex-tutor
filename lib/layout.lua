-- Read layouts from Rex session views (pure functions, no Rex calls).
-- A view is what `session.view` returns: windows[] → layers[] → layout tree of
-- {rect, split = {direction, ratio, before, after}} or {rect, block_id}.
local layout = {}

local EPS = 0.01

function layout.window(view, window_id)
  for _, w in ipairs(view and view.windows or {}) do
    if w.window_id == window_id then return w end
  end
  return nil
end

local function tiled_layer(win)
  for _, layer in ipairs(win and win.layers or {}) do
    if layer.kind == "tiled" then return layer end
  end
  return nil
end

local function walk(node, fn)
  if not node then return end
  if node.block_id then fn(node) return end
  if node.split then
    walk(node.split.before, fn)
    walk(node.split.after, fn)
  end
end

-- {[block_id] = {x, y, w, h}} for blocks in the tiled layer.
function layout.rects(win)
  local out = {}
  local layer = tiled_layer(win)
  if layer then walk(layer.layout, function(n) out[n.block_id] = n.rect end) end
  return out
end

-- The window and layer that hold a block (any layer, tiled or floating), or nil.
function layout.find_block(view, block_id)
  if not block_id then return nil end
  for _, w in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w, layer, b end
      end
    end
  end
  return nil
end

-- Block ids in floating layers, in layer order.
function layout.floating(win)
  local out = {}
  for _, layer in ipairs(win and win.layers or {}) do
    if layer.kind ~= "tiled" then
      for _, b in ipairs(layer.blocks or {}) do out[#out + 1] = b.block_id end
    end
  end
  return out
end

local function labels(win)
  local out = {}
  for _, layer in ipairs(win and win.layers or {}) do
    for _, b in ipairs(layer.blocks or {}) do out[b.block_id] = b.label end
  end
  return out
end

-- Block id for a label (first match), or nil.
function layout.id_of(win, label)
  for _, layer in ipairs(win and win.layers or {}) do
    for _, b in ipairs(layer.blocks or {}) do
      if b.label == label then return b.block_id end
    end
  end
  return nil
end

-- Canonical tree shape using labels, e.g. "H(a,V(b,c))". Ratios are ignored.
function layout.shape(win)
  local names = labels(win)
  local function node_shape(node)
    if not node then return "" end
    if node.block_id then return names[node.block_id] or "?" end
    local s = node.split
    local tag = (s.direction == "horizontal") and "H" or "V"
    return tag .. "(" .. node_shape(s.before) .. "," .. node_shape(s.after) .. ")"
  end
  local layer = tiled_layer(win)
  return layer and node_shape(layer.layout) or ""
end

-- Structure only, every leaf as "x", e.g. "H(x,V(x,x))" (bosses: learner panes have any label).
function layout.skeleton(win)
  local function node_shape(node)
    if not node then return "" end
    if node.block_id then return "x" end
    local s = node.split
    return ((s.direction == "horizontal") and "H" or "V") .. "(" .. node_shape(s.before) .. "," .. node_shape(s.after) .. ")"
  end
  local layer = tiled_layer(win)
  return layer and node_shape(layer.layout) or ""
end

-- The tab's tree by pane ID, "H(block:1,V(block:2,block:3))", and its split ratios in the same
-- order: together they tell a swap (same panes, other places) from a resize (same tree, other ratios).
function layout.tree(win)
  local ratios = {}
  local function walk_tree(node)
    if not node then return "" end
    if node.block_id then return node.block_id end
    local s = node.split
    ratios[#ratios + 1] = s.ratio or 0.5
    return ((s.direction == "horizontal") and "H" or "V") .. "(" .. walk_tree(s.before) .. "," .. walk_tree(s.after) .. ")"
  end
  local layer = tiled_layer(win)
  return layer and walk_tree(layer.layout) or "", ratios
end

local function close(a, b) return math.abs(a - b) < EPS end

-- Is block a directly on `side` of block b, sharing the full edge?
function layout.adjacent(win, a, b, side)
  local r = layout.rects(win)
  local ra, rb = r[a], r[b]
  if not ra or not rb then return false end
  local ax, ay, aw, ah = ra[1], ra[2], ra[3], ra[4]
  local bx, by, bw, bh = rb[1], rb[2], rb[3], rb[4]
  if side == "left" then
    return close(ax + aw, bx) and close(ay, by) and close(ah, bh)
  elseif side == "right" then
    return close(bx + bw, ax) and close(ay, by) and close(ah, bh)
  elseif side == "above" then
    return close(ay + ah, by) and close(ax, bx) and close(aw, bw)
  elseif side == "below" then
    return close(by + bh, ay) and close(ax, bx) and close(aw, bw)
  end
  error("layout.adjacent: unknown side " .. tostring(side))
end

return layout

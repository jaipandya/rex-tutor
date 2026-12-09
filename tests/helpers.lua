-- Shared test helpers: load JSON fixtures, build synthetic views.
local H = {}

function H.fixture(name)
  local f = assert(io.open(rex.root .. "/tests/fixtures/" .. name, "r"))
  local s = f:read("*a"); f:close()
  return rex.json.decode(s)
end

-- Build a one-window view from a flat list of {label=, id=, rect={x,y,w,h}}.
-- Leaves are placed as a degenerate tree; layout.rects only needs leaves with rects.
function H.view_from_rects(leaves, extra)
  local blocks, nodes = {}, {}
  for _, l in ipairs(leaves) do
    blocks[#blocks + 1] = { block_id = l.id, label = l.label }
    nodes[#nodes + 1] = { rect = l.rect, block_id = l.id }
  end
  local function chain(i)
    if i == #nodes then return nodes[i] end
    return { rect = { 0, 0, 1, 1 }, split = { direction = "horizontal", ratio = 0.5, before = nodes[i], after = chain(i + 1) } }
  end
  local win = { window_id = "window:w1", focused_block_id = leaves[1].id,
    layers = { { kind = "tiled", bounds = { 0, 0, 1, 1 }, blocks = blocks, layout = chain(1) } } }
  for k, v in pairs(extra or {}) do win[k] = v end
  return { session_id = "session:s1", active_window_id = "window:w1", windows = { win } }
end

return H

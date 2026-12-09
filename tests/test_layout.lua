local t = require("tests.t")
local H = require("tests.helpers")
local layout = require("lib.layout")

t.describe("layout", function()
  local split3 = H.fixture("view_split3.json")
  local win = layout.window(split3, split3.windows[1].window_id)

  t.it("finds a window by id and returns nil for unknown ids", function()
    t.ok(win ~= nil, "window found")
    t.eq(layout.window(split3, "window:nope"), nil)
  end)

  t.it("returns one rect per tiled block", function()
    local n = 0
    for _ in pairs(layout.rects(win)) do n = n + 1 end
    t.eq(n, 3)
  end)

  t.it("describes the tree shape with labels, ignoring ratios", function()
    t.eq(layout.shape(win), "H(a,V(b,c))")
  end)

  t.it("lists no floating blocks for a tiled-only window", function()
    t.eq(layout.floating(win), {})
  end)

  t.it("does not call B left of C when they only touch at a corner column (prototype step-6 bug)", function()
    local v = H.view_from_rects({
      { label = "B", id = "block:B", rect = { 0, 0, 0.6, 0.7 } },
      { label = "C", id = "block:C", rect = { 0.6, 0, 0.4, 0.5 } },
    })
    t.eq(layout.adjacent(v.windows[1], "block:B", "block:C", "left"), false)
  end)

  t.it("calls B left of C when they share the full edge", function()
    local v = H.view_from_rects({
      { label = "B", id = "block:B", rect = { 0.6, 0, 0.2, 0.5 } },
      { label = "C", id = "block:C", rect = { 0.8, 0, 0.2, 0.5 } },
    })
    local w = v.windows[1]
    t.eq(layout.adjacent(w, "block:B", "block:C", "left"), true)
    t.eq(layout.adjacent(w, "block:C", "block:B", "right"), true)
    t.eq(layout.adjacent(w, "block:B", "block:C", "right"), false)
  end)

  t.it("handles above/below adjacency", function()
    local w = layout.window(split3, split3.windows[1].window_id)
    local ids = {}
    for _, b in ipairs(w.layers[1].blocks) do ids[b.label] = b.block_id end
    t.eq(layout.adjacent(w, ids.b, ids.c, "above"), true)
    t.eq(layout.adjacent(w, ids.c, ids.b, "below"), true)
  end)

  t.it("resolves labels to block ids", function()
    t.ok(layout.id_of(win, "c"):find("^block:"), "label c resolves")
    t.eq(layout.id_of(win, "zzz"), nil)
  end)
end)

t.describe("layout.skeleton", function()
  t.it("describes structure with every leaf as x", function()
    local split3 = H.fixture("view_split3.json")
    t.eq(layout.skeleton(split3.windows[1]), "H(x,V(x,x))")
  end)
end)

-- An in-memory stand-in for lib/rexio.lua. It keeps real-shaped session views (split trees with
-- rects) so chapter predicates and the flow can be tested without a server, and it records calls.
local fake = {}

local function rects(node, x, y, w, h)
  node.rect = { x, y, w, h }
  if node.split then
    local r = node.split.ratio
    if node.split.direction == "horizontal" then
      rects(node.split.before, x, y, w * r, h); rects(node.split.after, x + w * r, y, w * (1 - r), h)
    else
      rects(node.split.before, x, y, w, h * r); rects(node.split.after, x, y + h * r, w, h * (1 - r))
    end
  end
end

local DIRS = { right = { "horizontal", "after" }, left = { "horizontal", "before" },
  below = { "vertical", "after" }, above = { "vertical", "before" } }

function fake.new(opts)
  opts = opts or {}
  local f = { calls = { view = 0 }, sessions = {}, n = 0, written = {} }

  local function id(kind) f.n = f.n + 1; return kind .. ":fake-" .. f.n end

  local function new_session(label)
    local s = { session_id = id("session"), label = label, windows = {}, active_window_id = nil }
    f.sessions[s.session_id] = s
    return s
  end

  local function add_window(s, label, block_label, focus)
    local b = id("block")
    local w = { window_id = id("window"), label = label, focused_block_id = b,
      layers = { { kind = "tiled", bounds = { 0, 0, 1, 1 }, blocks = { { block_id = b, label = block_label } },
        layout = { block_id = b } } } }
    s.windows[#s.windows + 1] = w
    if focus or not s.active_window_id then s.active_window_id = w.window_id end
    return w, b
  end

  local function find(s, block_id)
    for _, w in ipairs(s.windows) do
      local function walk(node, parent, side)
        if node.block_id == block_id then return node, parent, side end
        if node.split then
          local a, b, c = walk(node.split.before, node, "before"); if a then return a, b, c end
          return walk(node.split.after, node, "after")
        end
      end
      local node, parent, side = walk(w.layers[1].layout)
      if node then return w, node, parent, side end
    end
  end

  local function split(s, anchor, dir, label, share, given_id)
    local w, node = find(s, anchor)
    assert(w, "fake: unknown anchor " .. tostring(anchor))
    local d = DIRS[dir]
    local b = given_id or id("block")
    local old = { block_id = node.block_id }
    local new = { block_id = b }
    local before_ratio = (d[2] == "before") and (share or 0.5) or (1 - (share or 0.5))
    node.block_id = nil
    node.split = { direction = d[1], ratio = before_ratio,
      before = d[2] == "before" and new or old, after = d[2] == "before" and old or new }
    table.insert(w.layers[1].blocks, { block_id = b, label = label })
    return b
  end

  function f.ensure_sessions(store, labels)
    local label = (labels and labels.lab) or "Tutor"
    local sid = store.owned.sessions.lab
    if not (sid and f.sessions[sid]) then
      local s = new_session(label)
      add_window(s, "Home", "home", true)
      sid = s.session_id
      store.owned.sessions.lab = sid
    end
    f.ids = { lab = sid }
    return f.ids
  end

  -- The learner's own sessions (names only); tests set f.other_sessions = {"paperplane"}.
  function f.other_session(store) return (f.other_sessions or {})[1] end
  -- Every session's id and label (names only), as rexio.sessions gives them.
  function f.list_sessions()
    local out = {}
    for id, s in pairs(f.sessions) do out[#out + 1] = { id = id, label = s.label } end
    for _, label in ipairs(f.other_sessions or {}) do out[#out + 1] = { id = "session:user-" .. label, label = label } end
    return out
  end
  -- A session made by someone else (the learner's rex new, another program).
  function f.act_new_session(label)
    local s = new_session(label)
    f.sessions[s.session_id] = s
    return s.session_id
  end
  function f.own_session(store, role, id) store.owned.sessions[role] = id end

  function f.view(session_id)
    f.calls.view = f.calls.view + 1
    local s = assert(f.sessions[session_id], "fake: unknown session " .. tostring(session_id))
    for _, w in ipairs(s.windows) do rects(w.layers[1].layout, 0, 0, 1, 1) end
    -- The app shows the active tab and claims its panes, unless a rex command made that tab
    -- active behind the app's back (f.act_cli_window), which the app doesn't switch to.
    if f.app_shows ~= false and session_id ~= f.not_shown then
      for _, w in ipairs(s.windows) do
        if w.window_id == s.active_window_id and not w.cli_made then
          for _, b in ipairs(w.layers[1].blocks) do b.owner = b.owner or "client:app" end
        end
      end
    end
    -- Like the real server, a view can be a snapshot that later changes don't touch.
    if f.snapshot_views then
      local function copy(x) if type(x) ~= "table" then return x end local o = {}; for k, v in pairs(x) do o[k] = copy(v) end; return o end
      return copy(s)
    end
    return s
  end

  function f.make_fixture(store, session_id, spec)
    local s = f.sessions[session_id]
    local ids = {}
    for _, x in ipairs(spec) do
      if x.kind == "window" then
        local w, b = add_window(s, x.window_label, x.label, false)
        ids[x.name] = b
        store.owned.windows[w.window_id] = true
      else
        ids[x.name] = split(s, x.anchor_id or ids[x.of], x.dir, x.label, x.ratio)
      end
      store.owned.blocks[ids[x.name]] = true
    end
    return ids
  end

  function f.missing(store, view, fixture)
    local present = {}
    for _, w in ipairs(view.windows) do for _, l in ipairs(w.layers) do for _, b in ipairs(l.blocks) do present[b.block_id] = true end end end
    local out = {}
    for name, bid in pairs(fixture) do if not present[bid] then out[#out + 1] = name end end
    table.sort(out)
    return out
  end

  f.apps = { [100] = true }
  f.cids = { ["client:app"] = 100, ["client:cli"] = 200 }
  function f.app_pids() local out = {}; for k, v in pairs(f.apps) do out[k] = v end; return out end
  function f.client_pid(cid) return f.cids[cid] end
  function f.status(state, msg) f.written[#f.written + 1] = { state = state, msg = msg } end
  -- What this Rex offers: fake.new{ blocks = false } is an older server, "install" one without the
  -- tutor's palette entries. Tests may change f.blocks later, as an update would.
  f.blocks = opts.blocks == nil and true or opts.blocks
  function f.supports(feature)
    if f.blocks == true then return true end
    return false, f.blocks == "install" and "install" or "version"
  end
  function f.close_owned(store, kind, xid)
    local owned = (kind == "block" and store.owned.blocks or store.owned.windows)[xid]
    if not owned then error("not owned: " .. tostring(xid), 0) end
    local s = f.sessions[store.owned.sessions.lab]
    if kind == "block" then
      f.act_close(s.session_id, xid); store.owned.blocks[xid] = nil
    else
      for i, w in ipairs(s.windows) do if w.window_id == xid then table.remove(s.windows, i) break end end
      if s.active_window_id == xid then s.active_window_id = s.windows[1] and s.windows[1].window_id end
      store.owned.windows[xid] = nil
    end
  end

  -- A new floating layer holding one block (the coach's viewer). Never takes focus.
  function f.new_floating(store, session_id, window_id, bounds, spec)
    local s = f.sessions[session_id]
    f.calls.new_floating = (f.calls.new_floating or 0) + 1
    for _, w in ipairs(s.windows) do
      if w.window_id == window_id then
        local b = id("block")
        w.layers[#w.layers + 1] = { layer_id = id("layer"), kind = "floating", bounds = bounds,
          blocks = { { block_id = b, label = spec.label } }, layout = { block_id = b } }
        store.owned.blocks[b] = true
        return b
      end
    end
    error("fake: unknown window " .. tostring(window_id))
  end
  function f.zoom(store, session_id, block_id, on) f.act_zoom(session_id, block_id, on) end
  -- Terminal output: what each block has printed, as one growing string (format + blob_read).
  f.output = {}
  function f.act_print(session_id, block_id, text) f.output[block_id] = (f.output[block_id] or "") .. text end
  function f.act_clear_output(session_id, block_id) f.output[block_id] = "" end
  function f.read_since(store, session_id, block_id, from)
    assert(session_id == store.owned.sessions.lab, "fake: read only the tutor's session")
    local all = f.output[block_id] or ""
    f.calls.read = (f.calls.read or 0) + 1
    if from > #all then from = 0 end
    return all:sub(from + 1), #all
  end

  -- The learner floats a tiled pane (⌥⌘↩): it leaves the layout for a floating layer of its own.
  function f.act_float(session_id, block_id)
    local s = f.sessions[session_id]
    local w = find(s, block_id)
    f.act_close(session_id, block_id)
    w.layers[#w.layers + 1] = { layer_id = id("layer"), kind = "floating", bounds = { 0.2, 0.2, 0.5, 0.5 },
      blocks = { { block_id = block_id, label = "float" } }, layout = { block_id = block_id } }
    w.focused_block_id = block_id
  end
  function f.act_new_floating(session_id, window_id)
    local s = f.sessions[session_id]
    for _, w in ipairs(s.windows) do
      if w.window_id == (window_id or s.active_window_id) then
        local b = id("block")
        w.layers[#w.layers + 1] = { layer_id = id("layer"), kind = "floating", bounds = { 0.2, 0.2, 0.5, 0.5 },
          blocks = { { block_id = b, label = "floating" } }, layout = { block_id = b } }
        return b
      end
    end
  end
  -- Minimize or restore the floating layer holding block_id (the learner's ⌥⌘M, or a click).
  function f.act_layer_state(session_id, block_id, state)
    for _, w in ipairs(f.sessions[session_id].windows) do
      for _, l in ipairs(w.layers) do
        for _, b in ipairs(l.blocks) do if b.block_id == block_id then l.state = (state ~= "normal") and state or nil end end
      end
    end
  end
  function f.set_layer_state(store, session_id, layer_id, state)
    f.calls.set_layer_state = (f.calls.set_layer_state or 0) + 1
    for _, w in ipairs(f.sessions[session_id].windows) do
      for _, l in ipairs(w.layers) do if l.layer_id == layer_id then l.state = (state ~= "normal") and state or nil end end
    end
  end

  -- Move or resize a floating layer (session.resize_layer).
  function f.resize_layer(store, session_id, layer_id, bounds)
    f.calls.resize_layer = (f.calls.resize_layer or 0) + 1
    for _, w in ipairs(f.sessions[session_id].windows) do
      for _, l in ipairs(w.layers) do if l.layer_id == layer_id then l.bounds = bounds; return end end
    end
    error("fake: unknown layer " .. tostring(layer_id))
  end

  function f.unzoom(store, session_id, window_id)
    for _, w in ipairs(f.sessions[session_id].windows) do if w.window_id == window_id then w.zoomed_block_id = nil end end
  end

  -- The coach moves focus to a pane in the lab (session.focus_block).
  function f.focus(store, session_id, block_id)
    assert(session_id == store.owned.sessions.lab, "fake: focus only in the lab")
    f.calls.focus = (f.calls.focus or 0) + 1
    if find(f.sessions[session_id], block_id) then f.act_focus(session_id, block_id)
    else f.act_click_floating(session_id, block_id) end
  end

  -- Panes that aren't terminals: rex block new FLAVOR, beside the focused pane.
  function f.act_block(session_id, flavor)
    local s = f.sessions[session_id]
    local w = s.windows[1]
    for _, x in ipairs(s.windows) do if x.window_id == s.active_window_id then w = x end end
    local b = split(s, w.layers[1].blocks[1].block_id, "right", "block", 0.5)
    for _, x in ipairs(w.layers[1].blocks) do if x.block_id == b then x.flavor = flavor end end
    return b
  end
  local function of_flavor(session_id, flavor)
    local out = {}
    for _, w in ipairs(f.sessions[session_id].windows) do
      for _, l in ipairs(w.layers) do for _, b in ipairs(l.blocks) do if b.flavor == flavor then out[#out + 1] = b.block_id end end end
    end
    return out
  end
  -- The practice block's card: f.card is what it shows; rexio.cards reads it from the open panes.
  f.card = { title = "Today", items = { "Try a block" } }
  function f.act_card(session_id) return f.act_block(session_id, "com.rextutor.today.card") end
  function f.cards(store)
    local out = {}
    for _ in ipairs(of_flavor(store.owned.sessions.lab, "com.rextutor.today.card")) do
      out[#out + 1] = { title = f.card.title, items = f.card.items }
    end
    return out
  end
  function f.count_flavor(session_id, flavor) return #of_flavor(session_id, flavor) end
  function f.close_cards(store)
    local lab = store.owned.sessions.lab
    if not f.sessions[lab] then return end
    for _, id in ipairs(of_flavor(lab, "com.rextutor.today.card")) do f.act_close(lab, id) end
  end

  -- Learner actions (what the app or CLI would do).
  function f.act_split(session_id, anchor, dir, label)
    local s = f.sessions[session_id]
    local b = split(s, anchor, dir, label, 0.5)
    local w = find(s, b); w.focused_block_id = b
    return b
  end
  function f.act_zoom(session_id, block_id, on)
    local w = find(f.sessions[session_id], block_id)
    w.zoomed_block_id = on and block_id or nil
    if on then w.focused_block_id = block_id end
  end
  function f.act_focus(session_id, block_id)
    local s = f.sessions[session_id]
    local w = find(s, block_id)
    w.focused_block_id = block_id
    s.active_window_id = w.window_id
  end
  function f.act_close(session_id, block_id)
    local s = f.sessions[session_id]
    local w, node, parent, side = find(s, block_id)
    if w then
      for _, b in ipairs(w.layers[1].blocks) do
        if b.block_id == block_id then f.last_closed = { block_id = block_id, label = b.label, window_id = w.window_id } end
      end
    end
    if not w then
      -- A floating block: it leaves its layer; an emptied layer goes.
      for _, win in ipairs(s.windows) do
        for i = #win.layers, 2, -1 do
          local layer = win.layers[i]
          for j, b in ipairs(layer.blocks) do
            if b.block_id == block_id then
              table.remove(layer.blocks, j)
              if #layer.blocks == 0 then table.remove(win.layers, i)
              else layer.layout = { block_id = layer.blocks[1].block_id } end
              if win.focused_block_id == block_id then
                -- As the real server does (spiked): focus falls back to a pane in the tab.
                win.focused_block_id = nil
                for id in pairs(require("lib.layout").rects(win)) do win.focused_block_id = id break end
              end
              if win.zoomed_block_id == block_id then win.zoomed_block_id = nil end
              return
            end
          end
        end
      end
      return
    end
    for i, b in ipairs(w.layers[1].blocks) do if b.block_id == block_id then table.remove(w.layers[1].blocks, i) break end end
    if not parent then
      for i, x in ipairs(s.windows) do if x == w then table.remove(s.windows, i) break end end
      if s.active_window_id == w.window_id then s.active_window_id = s.windows[1] and s.windows[1].window_id end
      return
    end
    local sibling = (side == "before") and parent.split.after or parent.split.before
    parent.split = sibling.split; parent.block_id = sibling.block_id
    if w.zoomed_block_id == block_id then w.zoomed_block_id = nil end
  end
  -- Undo Close (⇧⌘T): the last closed pane comes back, as the same block, beside a pane of its tab.
  function f.act_undo_close(session_id)
    local s, lc = f.sessions[session_id], f.last_closed
    assert(lc, "fake: nothing to undo")
    for _, w in ipairs(s.windows) do
      if w.window_id == lc.window_id then
        local anchor
        for bid in pairs(require("lib.layout").rects(w)) do anchor = bid break end
        split(s, anchor, "right", lc.label, 0.5, lc.block_id)
        f.last_closed = nil
        return lc.block_id
      end
    end
    error("fake: the closed pane's tab is gone")
  end

  function f.act_rename_block(session_id, block_id, label)
    local w = find(f.sessions[session_id], block_id)
    for _, b in ipairs(w.layers[1].blocks) do if b.block_id == block_id then b.label = label end end
  end
  function f.act_rename_window(session_id, window_id, label)
    for _, w in ipairs(f.sessions[session_id].windows) do if w.window_id == window_id then w.label = label end end
  end
  function f.act_close_window(session_id, window_id)
    local s = f.sessions[session_id]
    for i, w in ipairs(s.windows) do if w.window_id == window_id then table.remove(s.windows, i) break end end
    if s.active_window_id == window_id then s.active_window_id = s.windows[1] and s.windows[1].window_id end
  end
  function f.act_focus_window(session_id, window_id) f.sessions[session_id].active_window_id = window_id end
  -- Move a pane next to an anchor (any tab); an emptied tab closes, like the real server.
  function f.act_move(session_id, block_id, dir, anchor)
    local s = f.sessions[session_id]
    local w = find(s, block_id)
    local label
    for _, b in ipairs(w.layers[1].blocks) do if b.block_id == block_id then label = b.label end end
    f.act_close(session_id, block_id)
    local aw, node = find(s, anchor)
    local d = DIRS[dir]
    local old = { block_id = node.block_id }
    local new = { block_id = block_id }
    node.block_id = nil
    node.split = { direction = d[1], ratio = 0.5, before = d[2] == "before" and new or old, after = d[2] == "before" and old or new }
    table.insert(aw.layers[1].blocks, { block_id = block_id, label = label })
    aw.focused_block_id = block_id
    s.active_window_id = aw.window_id
  end
  -- Swap two panes' places (⌥⇧⌘ and an arrow, or rex swap): the tree keeps its shape.
  function f.act_swap(session_id, a, b)
    local s = f.sessions[session_id]
    local _, na = find(s, a)
    local _, nb = find(s, b)
    na.block_id, nb.block_id = b, a
  end
  -- Drag the line beside a pane: its split gets another ratio.
  function f.act_resize(session_id, block_id, ratio)
    local _, _, parent = find(f.sessions[session_id], block_id)
    parent.split.ratio = ratio
  end
  function f.act_owner(session_id, block_id, owner)
    for _, w in ipairs(f.sessions[session_id].windows) do
      for _, l in ipairs(w.layers) do
        for _, b in ipairs(l.blocks) do if b.block_id == block_id then b.owner = owner end end
      end
    end
  end
  -- A shortcut pressed while the tutor has focus: ⌘D splits the tutor's floating window.
  function f.act_split_floating(session_id, block_id, dir)
    for _, w in ipairs(f.sessions[session_id].windows) do
      for i = 2, #w.layers do
        local layer = w.layers[i]
        if layer.blocks[1].block_id == block_id then
          local b = id("block")
          local d = DIRS[dir]
          local old, new = { block_id = block_id }, { block_id = b }
          layer.layout = { split = { direction = d[1], ratio = 0.5,
            before = d[2] == "before" and new or old, after = d[2] == "before" and old or new } }
          layer.blocks[#layer.blocks + 1] = { block_id = b, label = "shell" }
          w.focused_block_id = b
          return b
        end
      end
    end
  end

  -- The learner clicks a floating pane (the coach), which focuses it.
  function f.act_click_floating(session_id, block_id)
    local s = f.sessions[session_id]
    for _, w in ipairs(s.windows) do
      for i = 2, #w.layers do
        if w.layers[i].blocks[1].block_id == block_id then
          w.focused_block_id = block_id; s.active_window_id = w.window_id
        end
      end
    end
  end
  function f.act_destroy(session_id) f.sessions[session_id] = nil end
  function f.act_new_window(session_id, label, block_label)
    local s = f.sessions[session_id]
    local w, b = add_window(s, label, block_label or "shell", true)
    return w.window_id, b
  end
  -- A tab made by a rex command (rex run, rex window new): the server makes it active, the app
  -- doesn't switch to it, so nothing claims its pane.
  function f.act_cli_window(session_id, label, block_label)
    local s = f.sessions[session_id]
    local w, b = add_window(s, label, block_label or "shell", true)
    w.cli_made = true
    return w.window_id, b
  end

  return f
end

return fake

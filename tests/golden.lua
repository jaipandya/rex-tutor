-- Learner actions that complete each chapter step (used by tests/test_chapters.lua).
local layout = require("lib.layout")
local check = require("lib.check")

local function view(f, lab) return f.view(lab) end
local function ctx(f, lab, fx) return { view = view(f, lab), lab = fx } end
local function win_labeled(f, lab, label)
  for _, w in ipairs(view(f, lab).windows) do if (w.label or ""):lower() == label:lower() then return w end end
end
local function other_block(w)
  for id in pairs(layout.rects(w)) do if id ~= w.focused_block_id then return id end end
end
local function any_block(w) for id in pairs(layout.rects(w)) do return id end end

return {
  ["express"] = {
    split = function(f, lab, fx) local w = view(f, lab).windows[1]; f.act_split(lab, w.focused_block_id, "right", "shell") end,
    zoom = function(f, lab, fx) local w = view(f, lab).windows[1]; f.act_zoom(lab, w.focused_block_id, true) end,
    unzoom = function(f, lab, fx) local w = view(f, lab).windows[1]; f.act_zoom(lab, w.zoomed_block_id, false) end,
    new_tab = function(f, lab, fx) f.act_new_window(lab, "shell", "shell") end,
    goto_far = function(f, lab, fx) f.act_focus(lab, fx.FAR) end,
    palette = function(f, lab, fx) local w = view(f, lab).windows[1]; local b; for id in pairs(layout.rects(w)) do b = id end; f.act_split(lab, b, "below", "x") end,
    unkillable = function(f, lab, fx) return { server_ev = { type = "client_joined" }, via = "app" } end,
    boss = function(f, lab, bfx) local b = f.act_split(lab, bfx.BOSS, "right", "x"); f.act_split(lab, b, "right", "x") end,
  },
  ["01-panes"] = {
    split_right = function(f, lab, fx) f.act_split(lab, fx.A, "right", "shell") end,
    split_down = function(f, lab, fx) f.act_split(lab, fx.A, "below", "shell") end,
    focus = function(f, lab, fx) local w = win_labeled(f, lab, "Panes"); f.act_focus(lab, other_block(w)) end,
    zoom = function(f, lab, fx) local w = win_labeled(f, lab, "Panes"); f.act_zoom(lab, w.focused_block_id, true) end,
    unzoom = function(f, lab, fx) local w = win_labeled(f, lab, "Panes"); f.act_zoom(lab, w.zoomed_block_id, false) end,
    close = function(f, lab, fx)
      local w = win_labeled(f, lab, "Panes")
      for id in pairs(layout.rects(w)) do if id ~= fx.A then f.act_close(lab, id) return end end
    end,
    undo_close = function(f, lab, fx) f.act_undo_close(lab) end,
    challenge = function(f, lab, fx) f.act_split(lab, fx.A, "below", "shell"); f.act_split(lab, fx.A, "right", "shell") end,
    boss = function(f, lab, bfx) local b = f.act_split(lab, bfx.BOSS, "right", "x"); f.act_split(lab, b, "below", "x") end,
  },
  ["02-tabs"] = {
    new_tab = function(f, lab, fx) f.act_new_window(lab, "shell", "shell") end,
    -- Switching to the Hello tab gives its pane focus; it renames itself "visited".
    switch = function(f, lab, fx) f.act_rename_block(lab, fx.HELLO, "visited") end,
    rename = function(f, lab, fx) f.act_rename_window(lab, view(f, lab).windows[1].window_id, "Notes") end,
    move = function(f, lab, fx) f.act_move(lab, fx.M, "right", fx.T) end,
    swap = function(f, lab, fx) f.act_swap(lab, fx.M, fx.T) end,
    resize = function(f, lab, fx) f.act_resize(lab, fx.M, 0.7) end,
    close_tab = function(f, lab, fx) local w = win_labeled(f, lab, "shell"); f.act_close_window(lab, w.window_id) end,
    challenge = function(f, lab, fx)
      local wid, b = f.act_new_window(lab, "shell", "shell")
      f.act_rename_window(lab, wid, "Logs"); f.act_split(lab, b, "right", "shell")
    end,
    boss = function(f, lab, bfx) local b = f.act_split(lab, bfx.BOSS, "below", "x"); f.act_split(lab, b, "right", "x") end,
  },
  ["03-palette"] = {
    goto_far = function(f, lab, fx) f.act_focus(lab, fx.FAR) end,
    rename_pane = function(f, lab, fx) f.act_rename_block(lab, fx.N, "mine") end,
    -- App-only changes, seen through the tutor's window size (ctx.signals).
    font = function() return { signals = { font_bigger = 1, font_smaller = 1, wider = 0, narrower = 0 } } end,
    sidebar = function() return { signals = { wider = 1, narrower = 1, font_bigger = 0, font_smaller = 0 } } end,
  },
  ["03b-copy"] = {
    line = function(f, lab, fx) return { outputs = { [fx.PASTE] = "  > error: build failed, ticket QX7341\n" } } end,
    word = function(f, lab, fx) return { outputs = { [fx.PASTE] = "  > QX7341\n" } } end,
    challenge = function(f, lab, fx) return { outputs = { [fx.PASTE] = "  > release code: MANGO58\n" } } end,
  },
  ["04-sessions"] = {
    list = function() return { output = "LABEL                   ID\nTutor   782726\n" } end,
    make = function(f) f.act_new_session("practice") end,
    close = function(f, lab, fx)
      for id, sess in pairs(f.sessions) do if sess.label == "practice" then f.act_destroy(id) end end
    end,
  },
  ["05-running"] = {
    run = function(f, lab) f.act_new_window(lab, "ls", "shell") end,
    send = function(f, lab, fx) return { outputs = { [fx.NOTES] = "❯ echo $((6*7))" } } end,
    key = function(f, lab, fx) return { outputs = { [fx.NOTES] = "❯ echo $((6*7))\n42\n" } } end,
    capture = function(f, lab, fx) return { outputs = { ["block:mine"] = "  The secret word is: velociraptor\n" } } end,
  },
  ["06-floating"] = {
    float = function(f, lab, fx) f.act_float(lab, fx.R) end,
    minimize = function(f, lab, fx) f.act_layer_state(lab, fx.R, "minimized") end,
    restore = function(f, lab, fx) f.act_layer_state(lab, fx.R, "normal") end,
    new = function(f, lab, fx)
      local v = f.view(lab)
      for _, w in ipairs(v.windows) do if w.label == "Float" then f.act_new_floating(lab, w.window_id) end end
    end,
    close = function(f, lab, fx) f.act_close(lab, fx.R) end,
  },
  ["tier2-boss"] = {
    boss = function(f, lab, bfx) local b = f.act_split(lab, bfx.BOSS, "below", "x"); f.act_split(lab, b, "below", "x") end,
  },
  ["07-server"] = {
    status = function() return { output = "version: 1.0.1\nlistener: unix:///x (unix, primary)\n" } end,
    clients = function() return { output = "LABEL  CLIENT  KIND  PRINCIPAL  AGE  ID\n" } end,
  },
  ["08-everywhere"] = {
    hosts = function() return { output = "No hosts. Add one with: rex hosts add LABEL ENDPOINT\n" } end,
  },
  ["09-agents"] = {
    skill_status = function() return { output = "Claude Code (found)\n  skill  missing\n  hook   missing\n" } end,
    watch = function(f, lab, fx) return { outputs = { [fx.BUILDER] = "\n  All done.\n" } } end,
  },
  ["tier3-boss"] = {
    boss = function(f, lab, bfx) local b = f.act_split(lab, bfx.BOSS, "right", "x"); f.act_split(lab, b, "below", "x") end,
  },
  ["10-script"] = {
    oneliner = function() return { output = "42\n" } end,
    run = function(f, lab) f.act_new_window(lab, "Dev", "editor") end,
    args = function(f, lab) f.act_new_window(lab, "Work", "editor") end,
    api = function() return { output = "session.new_window   Create a window\n" } end,
  },
  ["11-actions"] = {
    try = function() return { output = "\"Hello from your own action!\"\n" } end,
    check = function() return { output = "path: x\nexists: yes\nactions: 1\n" } end,
  },
  ["12-events"] = {
    start = function() return { output = "Listening. Press ⌘T to open a tab; Ctrl-C to stop.\n" } end,
    react = function(f, lab) f.act_new_window(lab, "Tab 1", "shell") end,
    stop = function() return { output = "^CError: interrupted\n" } end,
  },
  ["13-blocks"] = {
    types = function() return { output = "com.superlogical.viewer.file   Viewer   available\n" } end,
    browser = function(f, lab) f.act_block(lab, "com.superlogical.fs.browser") end,
    viewer = function(f, lab) f.act_block(lab, "com.superlogical.viewer.file") end,
    card = function(f, lab) f.act_card(lab) end,
    edit = function() return { cards = function() return { { title = "My day", items = { "Try a block" } } } end } end,
    add = function() return { cards = function() return { { title = "My day", items = { "Try a block", "Ship it" } } } end } end,
  },
  ["tier4-boss"] = {
    boss = function(f, lab, bfx)
      local b = f.act_split(lab, bfx.BOSS, "right", "x"); f.act_split(lab, bfx.BOSS, "below", "x"); f.act_split(lab, b, "below", "x")
    end,
  },
  ["tier1-boss"] = {
    boss = function(f, lab, bfx)
      local b = f.act_split(lab, bfx.BOSS, "right", "x")
      f.act_split(lab, bfx.BOSS, "below", "x"); f.act_split(lab, b, "below", "x")
    end,
  },
}

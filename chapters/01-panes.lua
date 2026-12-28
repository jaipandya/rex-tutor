-- Chapter 1 · Panes — split, focus, zoom, close, undo.
local check = require("lib.check")
local layout = require("lib.layout")

local function panes(ctx) return check.window_labeled(ctx, "Panes") end
local snap = {}

return {
  id = "01-panes", tier = 1, title = "Panes", minutes = 10,
  intro = {
    "A pane is one terminal. Split a tab into panes to watch two things at once: an editor and a server, logs and tests.",
    "You'll learn to split, move focus, zoom, close and undo. Everything happens in the Panes tab.",
  },
  diagram = table.concat({
    "┌────────┐  ⌘D   ┌────┬───┐",
    "│   A    │ ────▶ │ A  │   │",
    "└────────┘       └────┴───┘",
  }, "\n"),
  fixture = {
    { name = "A", kind = "window", window_label = "Panes", label = "A" },
  },
  steps = {
    { id = "split_right", kind = "split_right", title = "Split pane A to the right",
      setup = "I've opened a new tab called Panes. Click it, then click pane A.",
      where = { pane = "A", here = "You're in pane A, in the Panes tab." },
      app = "⌘D", cli = "rex split --split=right", done_title = "Split pane A",
      why = "Run rex commands inside pane A: rex acts on the pane you type in.",
      learn = "Shortcuts and rex commands both act on the pane you're in, so rex split in pane A splits pane A.",
      habit = "Put what you type in on the left and what you watch on the right. Your eyes learn where to look.",
      hint = "The Panes tab is in your tab bar. Click pane A in it, then press ⌘D.",
      -- Side by side: splitting downward is the next step.
      pass = function(ctx) return check.has(panes(ctx), "H") end },
    { id = "split_down", kind = "split_down", title = "Now split a pane downward",
      app = "⇧⌘D", cli = "rex split --split=below",
      done_title = "Split a pane downward",
      why = "Directions are right, left, above and below. The layout is a tree of splits.",
      habit = "Wide output, like logs or a test run, reads best in a pane that runs the full width along the bottom.",
      hint = "Click either pane, then ⇧⌘D.",
      pass = function(ctx) return check.has(panes(ctx), "V") end },
    { id = "focus", kind = "focus", title = "Move focus to another pane",
      app = "⌥⌘ + an arrow key",
      done_title = "Moved focus",
      why = "Focus decides where your typing goes. Clicking a pane focuses it too.",
      habit = "Keep your hands on the keyboard: ⌥⌘ and an arrow is quicker than reaching for the mouse.",
      hint = "Hold ⌥⌘ and press an arrow. Or just click another pane.",
      on_arm = function(ctx) local w = panes(ctx); snap.focus = w and w.focused_block_id end,
      pass = function(ctx) local w = panes(ctx); return w ~= nil and w.focused_block_id ~= snap.focus end },
    { id = "zoom", kind = "zoom", title = "Zoom the focused pane",
      app = "⇧⌘↩", cli = "rex zoom --on",
      done_title = "Zoomed the focused pane",
      why = "Zoom changes the view, not the layout. Every other pane keeps running underneath.",
      hint = "⇧⌘↩ is shift, command and return together.",
      pass = function(ctx) local w = panes(ctx); return w ~= nil and w.zoomed_block_id ~= nil end },
    { id = "unzoom", kind = "unzoom", title = "Unzoom it", done_title = "Unzoomed it",
      app = "⇧⌘↩ again", cli = "rex zoom --off",
      why = "The layout comes back exactly as it was.",
      hint = "The same key toggles zoom.",
      pass = function(ctx) local w = panes(ctx); return w ~= nil and w.zoomed_block_id == nil end },
    { id = "close", kind = "close_pane", title = "Close one pane",
      app = "⌘W", cli = 'rex block close "$REX_BLOCK"',
      why = "$REX_BLOCK is the ID of the pane you're typing in. Every Rex terminal has one.",
      done_title = "Closed a pane",
      learn = "Closing a pane ends the program in it. If that program is busy, Rex may ask first: press ⌘W again to say yes. Closed the wrong one? That's the next step.",
      habit = "Close panes you've finished with. A tab with fewer panes is easier to read.",
      hint = "Click a pane you don't need and press ⌘W.", closes = { "A" },
      on_arm = function(ctx)
        snap.count = check.count(panes(ctx))
        snap.ids = {}
        for id in pairs(layout.rects(panes(ctx) or {})) do snap.ids[id] = true end
      end,
      pass = function(ctx) return check.count(panes(ctx)) < snap.count end },
    { id = "undo_close", kind = "undo_close", title = "Bring the pane back",
      app = "⇧⌘T (Undo Close)", also_confirm = true,
      done_title = "Brought the pane back",
      why = "Closed something by mistake? Undo Close reopens it.",
      learn = "Undo Close reopens the pane you closed most recently. Press it again to reopen the one before. It only works for a while after you close something, so don't wait too long.",
      hint = "Press ⇧⌘T while you're in the Panes tab. Nothing came back? You may have waited too long, or turned Undo Close off in Settings (⌘,). Press ⏎ to carry on.",
      -- The pane the last step closed, back again (the same pane, not a new split).
      on_arm = function(ctx)
        snap.gone = {}
        for id in pairs(snap.ids or {}) do if not check.present({ view = ctx.view, lab = { x = id } }, "x") then snap.gone[id] = true end end
      end,
      pass = function(ctx)
        for id in pairs(snap.gone or {}) do
          if check.present({ view = ctx.view, lab = { x = id } }, "x") then return true end
        end
        return false
      end },
    { id = "how_many", kind = "read", read = true, title = "How many panes?",
      body = {
        "Most work needs two or three: one where you type, one where something runs, maybe one to keep an eye on.",
        "Past four, every pane gets too small to read. That's the moment for a new tab.",
      },
      diagram = table.concat({
        "┌──────────┬─────────┐",
        "│          │ server  │",
        "│  editor  ├─────────┤",
        "│          │ logs    │",
        "└──────────┴─────────┘",
      }, "\n") },
    { id = "challenge", kind = "panes_challenge", title = "Challenge: give the Panes tab four panes", faded = true,
      done_title = "Four panes, your way",
      why = "Any way you like: shortcuts, rex commands, or both.",
      hint = "⌘D and ⇧⌘D, or rex split.",
      -- Measured from the start of the step, so arriving with 4+ panes still needs a change.
      on_arm = function(ctx) snap.start = check.count(panes(ctx)) end,
      pass = function(ctx) return check.count(panes(ctx)) >= math.max(4, snap.start + 1) end },
  },
  quiz = {
    { id = "panes.zoomkey", taught = "zoom", chapter = "01-panes", format = "do", measure = "zoomed", undo = "unzoom",
      prompt = "Show me: zoom a pane.", answer = "⇧⌘↩",
      choices = { "⌘D", "⇧⌘↩", "⌥⌘↩", "⌘K" },
      why = "⇧⌘↩ toggles zoom. ⌘D splits; ⌘K switches sessions." },
    { id = "panes.zoompredict", taught = "zoom", chapter = "01-panes", format = "predict",
      prompt = "You zoom pane A. What happens to the other panes?",
      choices = { "They close", "They keep running, just hidden", "They move to a new tab", "They pause" }, correct = 2,
      why = "Zoom only changes what you see. Programs and layout are untouched." },
    { id = "panes.undo", taught = "undo_close", chapter = "01-panes", format = "choice",
      prompt = "You closed a pane by mistake. What brings it back?",
      choices = { "⇧⌘T, Undo Close", "⌘Z", "⌘T", "Nothing: it's gone" }, correct = 1,
      why = "⇧⌘T reopens the pane you closed most recently. ⌘T opens a new, empty tab." },
    { id = "panes.diagram", taught = "split_right, split_down", chapter = "01-panes", format = "diagram",
      prompt = "Pane A was alone. Which commands, run in A, made this?",
      diagram = table.concat({ "┌────┬────┐", "│    │ B  │", "│ A  ├────┤", "│    │ C  │", "└────┴────┘" }, "\n"),
      choices = { "split right, then split down in the new pane", "split down twice", "split right twice", "zoom, then split" },
      correct = 1, why = "B came from splitting A right; C came from splitting B down." },
    { id = "panes.split", taught = "split_right", chapter = "01-panes", format = "do", measure = "hsplits",
      prompt = "Show me: split a pane to the right.", answer = "⌘D",
      choices = { "⌘D", "⇧⌘D", "⌘T", "⌘N" },
      why = "⌘D splits right; ⇧⌘D splits down." },
  },
  boss = {
    goal = "Build this layout.",
    diagram = table.concat({ "┌─────┬─────┐", "│     │     │", "│     ├─────┤", "│     │     │", "└─────┴─────┘" }, "\n"),
    skeleton = "H(x,V(x,x))", target_seconds = 40,
  },
  practice = { title = "a coding layout", lines = {
    "Editor on the left. ⌘D for the dev server beside it, ⇧⌘D under that for its logs.",
    "⌥⌘ and the arrows to move between them.",
    "An error scrolls past? Zoom with ⇧⌘↩, read it, zoom back.",
    "Closed the wrong pane? ⇧⌘T.",
  } },
  reflect = { mastered = { "split right and down", "focus", "zoom", "close and undo" } },
}

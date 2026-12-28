-- Chapter 2 · Tabs — new, switch, rename, move a pane between tabs, swap and resize panes, close.
local check = require("lib.check")

local snap = {}

-- The Hello tab's pane: it asks the terminal to report focus, and renames itself "visited" the
-- first time it gets focus, which is what happens when the learner switches to its tab. The app
-- doesn't tell the server when you switch tabs with ⌘1–⌘9, but a pane's rename it does.
local HELLO = table.concat({
  "stty -icanon -echo min 1 2>/dev/null",
  "printf '\\033[?1004h\\033[?25l\\033[2J\\033[H'",
  "printf '\\n  👋 You switched to the Hello tab.\\n\\n  Now go back to the tutor'\\''s tab: ⇧⌘[ steps\\n  back one tab at a time, or click it.\\n'",
  "e=$(printf '\\033'); a=; b=; seen=",
  "while :; do",
  "  c=$(dd bs=1 count=1 2>/dev/null; echo x); c=${c%x}",
  "  [ -z \"$c\" ] && break",
  "  if [ -z \"$seen\" ] && [ \"$a$b$c\" = \"$e[I\" ]; then seen=1; rex block rename visited >/dev/null 2>&1; fi",
  "  a=$b; b=$c",
  "done",
}, "\n")

-- Switching tabs. ⌘1–⌘9 count tabs across every session in the app's tab list, so the tutor
-- can't name Hello's number; it says how the numbers work instead.
local switch = { id = "switch", kind = "switch_tab", title = "Switch to the Hello tab, then come back",
  setup = "I've opened a tab called Hello in this session.",
  app = "⇧⌘] shows the next tab and ⇧⌘[ the one before: press until you reach Hello. Or click it.", also_confirm = true,
  done_title = "Switched tabs",
  why = "⇧⌘] and ⇧⌘[ step through tabs. ⌘1 to ⌘8 jump by place in your tab list, across all your sessions; ⌘9 jumps to the last one.",
  habit = "Keep the tabs you use most near the top of the list: ⌘1 and ⌘2 are the easiest to reach.",
  hint = "⇧⌘] moves one tab along. Keep pressing it; Hello is in this session's tabs.",
  pass = function(ctx) return check.label(ctx, "HELLO") == "visited" end }

-- Swapping and resizing work in any tab with two panes. After the step before, M and T share one, so
-- the steps name them; if they don't (it was skipped, or this is a resumed session), they say how to
-- get two panes first.
local swap = { id = "swap", kind = "swap_panes", title = "Swap two panes", app = "⌥⇧⌘ + an arrow key",
  hint = "The arrow has to point at another pane in the same tab.",
  done_title = "Swapped two panes",
  why = "⌥⇧⌘ and an arrow swaps your pane with its neighbour on that side. Both programs keep running.",
  learn = "The panes traded places and nothing restarted. ⌥⌘ and an arrow moves you; with shift added, it moves the pane.",
  habit = "Split on the wrong side? Swap the panes instead of closing one and starting again.",
  pass = function(ctx) return check.rearranged(ctx, snap.tabs or {}) end }
swap.on_arm = function(ctx)
  snap.tabs = check.arrangement(ctx)
  local w = check.same_window(ctx, "M", "T") and check.win(ctx, "M")
  if w then
    local tab = (w.label and w.label ~= "") and ("the " .. w.label .. " tab") or "the same tab"
    swap.title = "Swap panes M and T"
    swap.setup = "M and T are both in " .. tab .. " now. Click pane M."
    swap.where = { pane = "M", here = "You're in pane M, with T next to it." }
    swap.app = "⌥⇧⌘ + the arrow towards T"
    swap.cli = "rex swap M T"
    swap.hint = "Click pane M, hold ⌥⇧⌘ and press the arrow that points at pane T."
  else
    swap.title = "Swap two panes"
    swap.setup = "In a tab with two panes, click one of them. No such tab? Split a pane first, with ⌘D."
    swap.where = nil
    swap.app = "⌥⇧⌘ + an arrow key"
    swap.cli = nil
    swap.hint = "The arrow has to point at another pane in the same tab. ⌘D makes one on the right: then ⌥⇧⌘ and the left arrow swaps them."
  end
end

local resize = { id = "resize", kind = "resize_pane", title = "Make one pane bigger",
  app = "Drag the line between two panes",
  done_title = "Resized two panes",
  why = "What one pane gains, the other gives up.",
  learn = "Drag the line any time. To make them all even again: ⇧⌘P, Balance Splits.",
  habit = "Give the room to the pane you're reading. A log you only glance at can be narrow.",
  hint = "Move the pointer onto the gap between the two panes until it changes shape, then drag.",
  pass = function(ctx) return check.resized(ctx, snap.tabs or {}) end }
resize.on_arm = function(ctx)
  snap.tabs = check.arrangement(ctx)
  local two = false
  for _, w in ipairs(ctx.view.windows or {}) do if check.count(w) >= 2 then two = true end end
  resize.setup = (not two) and "You need a tab with two panes. Split one first, with ⌘D." or nil
  resize.hint = (two and "" or "No line to drag? Press ⌘D to split your pane. ") ..
    "Move the pointer onto the gap between the two panes until it changes shape, then drag."
end

return {
  id = "02-tabs", tier = 1, title = "Tabs", minutes = 12,
  intro = {
    "Tabs group panes for one activity, such as Code, Server or Tests. Every session has its own tabs. You'll also move panes between tabs, swap them and resize them.",
    "In the rex CLI a tab is called a window. That's the only naming surprise, promise.",
  },
  diagram = table.concat({
    "session Tutor",
    " ├─ tab Home",
    " ├─ tab Mover   ── pane M",
    " └─ tab Target  ── pane T",
  }, "\n"),
  fixture = {
    { name = "M", kind = "window", window_label = "Mover", label = "M", at = "move" },
    { name = "T", kind = "window", window_label = "Target", label = "T", at = "move" },
    { name = "HELLO", kind = "window", window_label = "Hello", label = "hello", at = "switch",
      command = { "sh", "-c", HELLO } },
  },
  steps = {
    { id = "new_tab", kind = "new_tab", title = "Open a new tab",
      app = "⌘T", cli = "rex window new",
      done_title = "Opened a tab",
      why = "A new tab starts with one shell. Give it a name with: rex window new Server",
      habit = "One job per tab. If you can't name a tab in a word, it's probably doing two.",
      hint = "⌘T opens it next to the tab you're on.",
      on_arm = function(ctx) snap.windows = check.windows(ctx) end,
      pass = function(ctx) return check.windows(ctx) > snap.windows end },
    switch,
    { id = "tab_or_session", kind = "read", read = true, title = "A tab or a session?",
      body = {
        "A tab is one job inside a project: Code, Server, Tests.",
        "A session is the whole project. Starting on something unrelated? Give it its own session with ⌘N, not another tab. ⌘K switches between them.",
        "Rule of thumb: if two things share a codebase, they share a session.",
      } },
    { id = "rename", kind = "rename_tab", title = "Rename any tab to Notes",
      app = "⇧⌘P, type rename tab", cli = "rex window rename <tab> Notes",
      done_title = "Renamed a tab",
      why = "<tab> is the tab's number, name or ID. Names make tabs easy to find and to target.",
      habit = "Name a tab for its job, not its command: Server, not npm run dev.",
      hint = "Try: rex window rename 2 Notes (2 is the second tab).",
      on_arm = function(ctx) snap.notes = check.count_labeled(ctx, "notes") end,
      pass = function(ctx) return check.count_labeled(ctx, "notes") > snap.notes end },
    { id = "move", kind = "move_pane", title = "Move pane M into the tab that holds pane T",
      setup = "I've opened two tabs: Mover, with pane M, and Target, with pane T. Click the Mover tab, then pane M.",
      where = { pane = "M", here = "You're in pane M, in the Mover tab." },
      app = "⇧⌘P, Move Pane to Tab…", cli = "rex move M right T",
      done_title = "Moved pane M next to T",
      why = "Moving keeps the program running. A tab left empty closes by itself.",
      habit = "Move a pane instead of restarting its program somewhere else. It keeps running, history and all.",
      hint = "M and T are pane labels; rex move accepts labels.",
      pass = function(ctx) return check.same_window(ctx, "M", "T") end },
    swap,
    resize,
    { id = "close_tab", kind = "close_tab", title = "Close a tab you don't need",
      app = "⌥⌘W", cli = "rex window close <tab>",
      done_title = "Closed a tab",
      why = "Closing a tab ends every program in it. ⇧⌘T, Undo Close, can bring it back.",
      habit = "Close a tab when its job is done. A short tab bar is a quick one.",
      hint = "The tab you opened in the first step is a good candidate.", closes = { "M", "T", "HELLO" },
      on_arm = function(ctx) snap.windows = check.windows(ctx) end,
      pass = function(ctx) return check.windows(ctx) < snap.windows end },
    { id = "challenge", kind = "tabs_challenge", title = "Challenge: a tab named Logs with two panes", faded = true,
      done_title = "Made a Logs tab with two panes",
      why = "Mix tabs and panes, any way you like.",
      hint = "rex window new Logs, then split it.",
      on_arm = function(ctx) snap.logs = check.count_labeled(ctx, "logs", 2) end,
      pass = function(ctx) return check.count_labeled(ctx, "logs", 2) > snap.logs end },
  },
  quiz = {
    { id = "tabs.new", taught = "new_tab", chapter = "02-tabs", format = "do", measure = "windows",
      prompt = "Show me: open a new tab.", answer = "⌘T",
      choices = { "⌘T", "⌘N", "⇧⌘N", "⌘D" },
      why = "⌘T: new tab. ⌘N: new session. ⇧⌘N: new window." },
    { id = "tabs.last", taught = "switch", chapter = "02-tabs", format = "choice",
      prompt = "What does ⌘9 do?",
      choices = { "Shows the last tab", "Shows the ninth pane", "Opens nine tabs", "Moves this pane to the last tab" }, correct = 1,
      why = "⌘1 to ⌘8 jump to tabs by their place in your tab list, across all sessions; ⌘9 jumps to the last one." },
    { id = "tabs.close", taught = "close_tab", chapter = "02-tabs", format = "predict",
      prompt = "You close a tab that has three panes. What happens to their programs?",
      choices = { "They move to another tab", "They all end", "Only the focused one ends", "Nothing" }, correct = 2,
      why = "Closing a tab closes every pane in it. ⇧⌘T can undo it." },
    { id = "tabs.fix", taught = "new_tab", chapter = "02-tabs", format = "fix",
      prompt = "This fails: rex tab new Logs. Which is right?",
      choices = { "rex window new Logs", "rex new Logs", "rex tab create Logs", "rex split Logs" }, correct = 1,
      why = "In the CLI a tab is a window. rex new makes a whole session." },
    { id = "tabs.swap", taught = "swap", chapter = "02-tabs", format = "predict",
      prompt = "Two panes are side by side and you're in the left one. You press ⌥⇧⌘ and the right arrow. What happens?",
      choices = { "They swap places", "You move to the right pane", "The left pane closes", "A third pane opens" }, correct = 1,
      why = "⌥⇧⌘ and an arrow moves the pane itself. ⌥⌘ and an arrow only moves you." },
    { id = "tabs.balance", taught = "resize", chapter = "02-tabs", format = "fix",
      prompt = "After some dragging, your panes are all different sizes. What makes them even again?",
      choices = { "⇧⌘P, Balance Splits", "⌘0", "⇧⌘↩", "Closing the tab and starting again" }, correct = 1,
      why = "Balance Splits, in ⇧⌘P, evens them out. ⌘0 resets the text size and ⇧⌘↩ zooms one pane." },
  },
  boss = {
    goal = "Build this layout.",
    diagram = table.concat({ "┌───────────┐", "│           │", "├─────┬─────┤", "│     │     │", "└─────┴─────┘" }, "\n"),
    skeleton = "V(x,H(x,x))", target_seconds = 40,
  },
  practice = { title = "tabs for a web project", lines = {
    "Code: your editor, with a shell beside it for git.",
    "Server: the dev server, with its logs below.",
    "Tests: a test watcher.",
    "⌘1, ⌘2 and ⌘3 take you to each. ⇧⌘P finds them by name.",
  } },
  reflect = { mastered = { "new tab", "switch tabs", "rename", "move a pane between tabs", "swap and resize panes", "close a tab" } },
}

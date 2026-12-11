-- The introduction (id "express"): ten minutes, one step per essential, a quick quiz, a 30-second boss,
-- then the next chapter follows: one tutorial, no choices along the way.
local check = require("lib.check")

local snap = {}

-- Switching sessions names one of the learner's own sessions, so they visit a real project.
local sessions = { id = "sessions", kind = "switch_session", self_report = true,
  title = "Switch to another session, then come back", app = "⌘K → another session, then ⌘K → Tutor",
  done_title = "Switched sessions and came back",
  why = "Switching is instant, and nothing stops in the session you leave.",
  hint = "⌘K lists every session. Type a few letters of its name, then ⏎.",
  done_text = "Back in Tutor? Press ⏎.",
  term = { word = "session", text = "A session is one workspace, usually one project. It has its own tabs. Tutor is a session." },
  learn = "Both sessions kept running the whole time. Switching only changes which one you're looking at.",
  example = "Come back to a project after lunch: every tab is where you left it.",
  habit = "One session per project. Switching sessions then means switching projects, with everything in its place." }
sessions.on_arm = function(ctx)
  local other = ctx.other_session and ctx.other_session()
  if other then
    sessions.title = "Switch to " .. other .. ", then come back"
    sessions.app = "⌘K, type " .. other .. ", ⏎. Then ⌘K, type Tutor, ⏎."
    sessions.done_text = "Back in Tutor? Press ⏎."
  else
    sessions.title = "Look at your sessions"
    sessions.app = "⌘K, look at the list, then Esc"
    sessions.done_title = "Looked at your sessions"
    sessions.done_text = "Seen the list? Press ⏎."
  end
end

return {
  id = "express", tier = 0, title = "Introduction", minutes = 10,
  intro = {
    "Ten minutes to feel at home in Rex. 🦖",
    "One idea runs through Rex: your terminals live in Rex's server, and the app is a window onto them. Quit the app and your work keeps running. You'll see it.",
    "I float here and follow you around. Drag me anywhere. To press a key in me, click me first; when there's something to do, I hand the keyboard back to your pane.",
    "Rex organises your work in three layers:",
  },
  diagram = table.concat({
    "Session      one project, like Tutor",
    " └ Tab       one job: code, server, tests",
    "    └ Pane   one terminal",
  }, "\n"),
  fixture = {
    { name = "FAR", kind = "window", window_label = "Far away", label = "far", at = "goto_far" },
  },
  steps = {
    sessions,
    { id = "split", kind = "split_right", title = "Split this pane",
      term = { word = "pane", text = "A pane is one terminal. Splitting a pane puts a second one beside it, in the same tab." },
      app = "⌘D", cli = "rex split --split=right",
      done_title = "Split a pane",
      why = "Two terminals side by side, in one tab.",
      example = "Your editor on the left, the dev server on the right.",
      habit = "Split to watch two things at once. Only switching between them? A tab gives each more room.",
      hint = "Click the pane you're working in, then press ⌘D.",
      -- Side by side, as the step says: a downward split comes later, with the palette.
      on_arm = function(ctx) snap.split = check.measure(ctx, "hsplits") end,
      pass = function(ctx) return check.measure(ctx, "hsplits") > snap.split end },
    { id = "zoom", kind = "zoom", title = "Zoom a pane to full size",
      app = "⇧⌘↩", cli = "rex zoom --on",
      done_title = "Zoomed a pane",
      why = "Zoom changes only the view. Everything else keeps running.",
      example = "Zoom a pane to read a long error, then zoom back.",
      habit = "Need room for a moment? Zoom instead of closing panes: one key brings the layout back.",
      hint = "Shift, command and return together.",
      on_arm = function(ctx) snap.zoomed = check.measure(ctx, "zoomed") end,
      pass = function(ctx) return check.measure(ctx, "zoomed") > snap.zoomed end },
    { id = "unzoom", kind = "unzoom", title = "Zoom back out", done_title = "Zoomed back out",
      app = "⇧⌘↩ again", cli = "rex zoom --off",
      why = "Your layout comes back exactly as it was.",
      hint = "Same key.",
      on_arm = function(ctx) snap.unzoomed = check.measure(ctx, "zoomed") end,
      pass = function(ctx) return check.measure(ctx, "zoomed") < snap.unzoomed end },
    { id = "new_tab", kind = "new_tab", title = "Open a new tab",
      term = { word = "tab", text = "A tab holds one or more panes, for one job. Each session has its own tabs, along the top." },
      app = "⌘T", cli = "rex window new",
      done_title = "Opened a tab",
      why = "Tabs group panes for one job.",
      example = "A tab for code, one for the server, one for tests.",
      habit = "Give each tab one job. If you can't name a tab in a word, it's probably doing two.",
      hint = "⌘T in your main window.",
      on_arm = function(ctx) snap.windows = check.windows(ctx) end,
      pass = function(ctx) return check.windows(ctx) > snap.windows end },
    { id = "tidy", kind = "read", read = true, title = "A layout that stays tidy",
      body = {
        "A session is a project. A tab is one job in it. A pane is one terminal for that job.",
        "A crowded tab is usually two jobs: give the second its own tab. Starting a different project? Give it its own session, and switch with ⌘K.",
      },
      diagram = table.concat({
        "webapp       a session",
        " ├ Code      editor │ shell",
        " ├ Server    server │ logs",
        " └ Tests     test watcher",
      }, "\n") },
    { id = "goto_far", kind = "goto", title = "Jump to the pane named far",
      term = { word = "command palette", text = "⇧⌘P opens the command palette: one search box for every pane, tab and action in Rex." },
      setup = "I've made a pane named far, in a new tab called Far away. Don't click its tab: jump there by name.",
      app = "⇧⌘P, type far, ⏎",
      why = "Type far, press ⏎, and you land in that pane, in the Far away tab.",
      done_title = "Jumped to a pane by name",
      learn = "You can reach any pane this way, in any tab, without clicking around.",
      example = "Name a pane logs, then ⇧⌘P, logs, ⏎ from anywhere.",
      habit = "After a jump, ⌥⌘[ takes you back to the pane you came from, in any tab or session.",
      hint = "Type just the name, far. The pane shows up in the list.",
      pass = function(ctx)
        local w = check.win(ctx, "FAR")
        return w ~= nil and ctx.view.active_window_id == w.window_id and w.focused_block_id == ctx.lab.FAR
      end },
    { id = "palette", kind = "palette", title = "Split a pane downward, using the command palette",
      app = "⇧⌘P, type split down, ⏎",
      why = "Every action in Rex is in this list, with its shortcut beside it. Forget a key? Look in ⇧⌘P.",
      done_title = "Split down from the command palette",
      learn = "Every action in Rex is in ⇧⌘P, with its shortcut beside it. You just used Split Pane Down; its shortcut is ⇧⌘D.",
      habit = "Don't learn shortcuts up front. Use ⇧⌘P, and the ones you need often will stick.",
      hint = "As you type, Split Pane Down appears at the top, with its shortcut next to it.",
      on_arm = function(ctx) snap.vsplits = check.measure(ctx, "vsplits") end,
      pass = function(ctx) return check.measure(ctx, "vsplits") > snap.vsplits end },
    { id = "unkillable", kind = "unkillable", title = "Quit Rex with ⌘Q, then open it again",
      app = "⌘Q, then reopen Rex", also_confirm = true, server = { client_joined = true },
      why = "I run on the Rex server, not in the app. Quitting the app doesn't stop me, or your work.",
      learn = "Quitting the app closed only the window. Every shell, build and server in Rex kept running, and I'm still here.",
      done_title = "Welcome back: nothing stopped",
      example = "Start a long build, quit Rex, come back later: it's still going.",
      habit = "Quit or restart the app whenever you like, to update it or start fresh. Your work doesn't depend on it.",
      hint = "Really: quit the whole app. I'll be right here, on this step.",
      pass = check.app_joined },
    { id = "different", kind = "read", read = true, title = "What makes Rex different",
      body = {
        "Most terminals run your shells inside the app. Rex runs them on a server, and the app is a window onto it. Quit the app and everything keeps running; after an update or a reboot, every session, tab and pane comes back.",
        "That server can be your Mac, a dev box or a cloud VM, reached over SSH or Tailscale, and your phone can connect too. The rex command, your scripts and AI agents all drive it the way you do. The rest of the tutorial shows you how.",
      } },
  },
  quiz = {
    { id = "express.zoom", taught = "zoom", chapter = "express", format = "do", measure = "zoomed", undo = "unzoom",
      prompt = "Show me: zoom any pane.", answer = "⇧⌘↩",
      choices = { "⌘D", "⇧⌘↩", "⌘T", "⌘K" },
      why = "⇧⌘↩ toggles zoom; ⌘D splits; ⌘T opens a tab; ⌘K switches sessions." },
    { id = "express.split", taught = "split", chapter = "express", format = "do", measure = "hsplits",
      prompt = "Show me: split any pane to the right.", answer = "⌘D",
      choices = { "⌘D", "⇧⌘D", "⌘N", "⌘P" },
      why = "⌘D splits right, ⇧⌘D splits down." },
    { id = "express.quit", taught = "unkillable", chapter = "express", format = "predict",
      prompt = "A long build runs in a pane. You quit the Rex app. What happens to the build?",
      choices = { "It stops", "It keeps running on the server", "It pauses until you reopen", "It restarts" }, correct = 2,
      why = "The Rex server runs every program. The app is only a window onto it." },
    { id = "express.find", taught = "goto_far", chapter = "express", format = "choice",
      prompt = "You want a pane called logs, somewhere in some tab. Fastest way?",
      choices = { "⇧⌘P, type logs, ⏎", "⌘T, type logs", "⌘K, type logs", "Click every tab" }, correct = 1,
      why = "⇧⌘P finds panes by name as well as actions. ⌘K switches sessions." },
  },
  boss = {
    goal = "Make three panes side by side.",
    diagram = table.concat({ "┌───┬───┬───┐", "│   │   │   │", "└───┴───┴───┘" }, "\n"),
    skeleton = { "H(x,H(x,x))", "H(H(x,x),x)" }, target_seconds = 30,
  },
  practice = { title = "a day in Rex", lines = {
    "Open your project's session with ⌘K. Every tab is where you left it.",
    "Keep a tab per job: Code, Server, Tests.",
    "Split to watch two things at once. Zoom with ⇧⌘↩ to read one closely.",
    "Lost something? ⇧⌘P and its name.",
    "Quit the app whenever you like. The work keeps running.",
  } },
  reflect = { mastered = { "split, zoom and tabs", "jump to any pane by name", "⇧⌘P for any action", "⌘K for sessions", "your work survives quitting the app" } },
}

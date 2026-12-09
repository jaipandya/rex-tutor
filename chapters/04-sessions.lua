-- Chapter 4 · Sessions — list them, make one, visit it, close it; and why they keep running.
local check = require("lib.check")

-- The session the learner makes: the tutor picks a name nobody uses, and claims the session only
-- if it appears with exactly that name (another program's session is never taken).
local snap = { label = "practice" }

-- After a restart mid-chapter, find the session made earlier (saved as owned) and its name.
local function recall(ctx)
  local id = ctx.owned_session and ctx.owned_session("practice")
  if not id then return end
  snap.id = id
  for _, s in ipairs(ctx.sessions()) do if s.id == id then snap.label = s.label end end
end

local function free_label(ctx)
  local used = {}
  for _, s in ipairs(ctx.sessions()) do used[s.label or ""] = true end
  local n, label = 1, "practice"
  while used[label] do n = n + 1; label = "practice-" .. n end
  return label
end

local make = { id = "make", kind = "new_session", title = "Make a session called practice",
  cli = "rex new practice", server = { session_created = true },
  done_title = "Made a session",
  why = "rex new makes a session and gives it a name. ⌘N makes one in the app too.",
  learn = "It's running already, with one tab and a shell, though you haven't opened it.",
  habit = "Name a session after its project. The name is how ⌘K and rex commands find it.",
  hint = "Type it in one of the Tutor session's panes, then press ⏎." }
make.on_arm = function(ctx)
  snap.label = free_label(ctx)
  snap.before = {}
  for _, s in ipairs(ctx.sessions()) do snap.before[s.id] = true end
  make.title = "Make a session called " .. snap.label
  make.cli = "rex new " .. snap.label
end
make.pass = function(ctx)
  for _, s in ipairs(ctx.sessions()) do
    if s.label == snap.label and not (snap.before or {})[s.id] then
      ctx.own_session("practice", s.id)
      snap.id = s.id
      return true
    end
  end
  return false
end

local visit = { id = "visit", kind = "switch_session", title = "Visit practice, then come back", self_report = true,
  app = "⌘K, type practice, ⏎. Then ⌘K, type Tutor, ⏎.",
  done_title = "Visited it",
  why = "⌘K lists every session. Type a few letters of a name to pick it.",
  learn = "Each session keeps its own tabs. Switching only changes which one you're looking at.",
  done_text = "Back in Tutor? Press ⏎.",
  hint = "⌘K, then start typing the name." }
visit.on_arm = function(ctx)
  recall(ctx)
  visit.title = "Visit " .. snap.label .. ", then come back"
  visit.app = "⌘K, type " .. snap.label .. ", ⏎. Then ⌘K, type Tutor, ⏎."
end

local close = { id = "close", kind = "close_session", title = "Close the practice session",
  cli = "rex kill practice", app = "In practice: ⇧⌘P, Close Session",
  server = { session_destroyed = true },
  done_title = "Closed a session",
  why = "rex kill ends a session and every program running in it.",
  learn = "Your other sessions weren't touched. Closing is for when a project is done; until then, just switch away.",
  habit = "Leave a project's session running while you're still on it. It costs nothing, and it's all there when you come back.",
  hint = "rex kill takes the session's name." }
close.on_arm = function(ctx)
  recall(ctx)
  close.title = "Close the " .. snap.label .. " session"
  close.cli = "rex kill " .. snap.label
  close.app = "⌘K to " .. snap.label .. ", then ⇧⌘P, Close Session"
end
close.pass = function(ctx)
  if not snap.id then return false end
  for _, s in ipairs(ctx.sessions()) do if s.id == snap.id then return false end end
  return true
end

return {
  id = "04-sessions", tier = 2, title = "Sessions", minutes = 8,
  intro = {
    "A session is a whole project: its tabs, its panes, and everything running in them. You've been in one called Tutor all along.",
    "Here you'll list your sessions, make one, visit it and close it, from the command line and the app.",
  },
  diagram = table.concat({
    "Rex server",
    " ├ Tutor      this tutorial",
    " ├ practice   the one you'll make",
    " └ …          your own projects",
  }, "\n"),
  fixture = {},
  steps = {
    { id = "list", kind = "type", title = "List every session", cli = "rex ls", reads = true,
      setup = "From here on, type commands in a pane of this session, Tutor: those are the ones I can read.",
      done_title = "Listed your sessions",
      why = "rex ls lists every session on this Mac's server, with its name and ID.",
      learn = "Tutor is on that list, next to your own sessions. Each has an ID that never changes, and a name you can.",
      habit = "Scripts and agents use rex ls to find the session they need, so clear names help them too.",
      hint = "Click a pane in this tab, type rex ls and press ⏎.",
      pass = function(ctx) return check.output_has(ctx, "LABEL") end },
    make,
    visit,
    { id = "keep_running", kind = "read", read = true, title = "Sessions keep running",
      body = {
        "Quit the app and every session keeps running on the server. After an update or a reboot, Rex brings them all back: every session, tab and pane.",
        "Programs that support it come back too. Claude Code can return in the same conversation; others get a fresh shell in the folder they were in.",
      } },
    close,
  },
  quiz = {
    { id = "sessions.ls", taught = "list", chapter = "04-sessions", format = "choice",
      prompt = "Which command lists every session?",
      choices = { "rex ls", "rex window ls", "rex new", "rex kill" }, correct = 1,
      why = "rex ls lists sessions. rex window ls lists one session's tabs." },
    { id = "sessions.new", taught = "make", chapter = "04-sessions", format = "choice",
      prompt = "How do you make a session called api from the command line?",
      choices = { "rex new api", "rex session api", "rex window new api", "rex run api" }, correct = 1,
      why = "rex new makes a session; rex window new makes a tab in one." },
    { id = "sessions.restart", taught = "keep_running", chapter = "04-sessions", format = "predict",
      prompt = "Rex restarts after an update. What happens to your sessions?",
      choices = { "They're gone", "They come back: every session, tab and pane", "Only the last one comes back", "They come back empty" }, correct = 2,
      why = "The server saves your sessions and brings them back when it starts again." },
    { id = "sessions.kill", taught = "close", chapter = "04-sessions", format = "predict",
      prompt = "You run rex kill api. What happens to the programs running in it?",
      choices = { "They all end", "They keep running in the background", "They move to another session", "Only the focused one ends" }, correct = 1,
      why = "rex kill ends a session and every program in it. Switch away instead if you'll come back." },
    { id = "sessions.fix", taught = "close", chapter = "04-sessions", format = "fix",
      prompt = "You want to close the session called practice. Which command does it?",
      choices = { "rex kill practice", "rex close practice", "rex session practice --kill", "rex window close practice" }, correct = 1,
      why = "rex kill takes a session's name or ID. rex window close closes tabs." },
  },
  practice = { title = "a session per project", lines = {
    "rex new api and rex new web: one session for each project.",
    "⌘K to switch between them. Each keeps its own tabs.",
    "Lost track? rex ls lists them all.",
    "Finished a project for good? rex kill closes its session.",
  } },
  reflect = { mastered = { "list sessions with rex ls", "make one with rex new", "switch with ⌘K", "close one with rex kill" } },
}

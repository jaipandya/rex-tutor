-- Chapter 9 · Agents — AI coding agents in Rex: the skill and hook (the learner's own choice to
-- install), how agents use rex commands, program status (a pretend agent reports working, then
-- done), and resuming after a restart.
local check = require("lib.check")

-- A pretend agent: it tells Rex it's working (OSC 7501), waits, then says it's done.
local AGENT = table.concat({
  "printf '\\033]7501;state=working:app=builder\\033\\\\'",
  "printf '\\n  🤖 A pretend agent, building something...\\n'",
  "sleep 20",
  "printf '\\033]7501;state=done:app=builder\\033\\\\'",
  "printf '\\n  All done.\\n'",
  "while :; do sleep 3600; done",
}, "; ")

return {
  id = "09-agents", tier = 3, title = "Agents", minutes = 8,
  intro = {
    "AI coding agents like Claude Code and Codex run in Rex panes like any program.",
    "With Rex's agent setup they can also open panes, run things beside you and read the results, with the same rex commands you've learned.",
  },
  fixture = {
    { name = "BUILDER", kind = "window", window_label = "Builder", label = "builder", at = "watch",
      command = { "sh", "-c", AGENT } },
  },
  steps = {
    { id = "skill_status", kind = "type", title = "See which agents Rex found", cli = "rex skill status", reads = true,
      also_confirm = true,
      done_title = "Checked your agents",
      why = "rex skill status lists the agents on this Mac, and whether each has Rex's skill and hook.",
      learn = "Each agent Rex found is listed, with whether it has the skill and hook yet. Next: what they are, and whether you want them.",
      hint = "Type it in a pane in this session and press ⏎.",
      -- "(found)" and "hook" are in its report; plain "found" would also match "command not found".
      pass = function(ctx) return check.output_has(ctx, "found)") or check.output_has(ctx, "hook") end },
    { id = "setup", kind = "setup_agents", title = "Set up your agents, if you'd like", self_report = true,
      term = { word = "skill and hook",
        text = "The skill teaches an agent the rex commands: split a pane beside itself, run your tests in a new tab, read the output. The hook tells it, each time it starts, that it's in Rex." },
      app = "⇧⌘P, Install Rex for Agents", cli = "rex skill setup",
      done_title = "Agent setup",
      why = "Why: with them an agent uses Rex well from its first message, instead of working it out as it goes, and Claude Code can resume its conversation after Rex restarts.",
      learn = "If you set it up, they're in the settings of the agents you have (Claude Code, Codex, OpenCode, Pi), and rex skill remove takes them out. Claude Code runs hooks only in folders you trust; Codex asks before a new one.",
      done_text = "Set up, or decided not to? Press ⏎.",
      hint = "It's your choice: nothing in the rest of this chapter needs it." },
    { id = "how", kind = "read", read = true, title = "How agents use Rex",
      body = {
        "An agent in a Rex pane knows where it is. Ask it to run the tests beside you and fix whatever fails, or to start the dev server in another tab and tell you when it's ready.",
        "It does that with rex split, rex run and rex capture: the commands from Running things.",
      } },
    { id = "watch", kind = "watch", title = "Watch an agent work", reads = true, also_confirm = true,
      setup = "I've started a pretend agent in a tab called Builder. It tells Rex what it's doing, the way real agents do.",
      app = "Look at the Builder tab: a spinner while it works. ⌘. opens Activity.",
      done_title = "Watched an agent finish",
      why = "Programs tell Rex whether they're working, done, or blocked waiting for you.",
      learn = "Tabs show a spinner while something works, the session picker marks sessions that need you, and Activity (⌘.) lists them all.",
      habit = "Running several agents? Glance at Activity instead of checking every tab.",
      hint = "It takes about 20 seconds. Keep an eye on the Builder tab.",
      pass = function(ctx) return check.output_in(ctx, "BUILDER", "All done.") end },
    { id = "resume", kind = "read", read = true, title = "When Rex restarts",
      body = {
        "After an update or a reboot, Claude Code comes back in the same pane, in the same conversation. The hook from the agent setup is what makes that work.",
        "Agents can also name a session after their task: turn on Let agents name sessions in Rex's settings. For an agent to change what the app shows, like opening a link, Remote Control must be on too.",
      } },
  },
  quiz = {
    { id = "agents.setup", taught = "setup", chapter = "09-agents", format = "choice",
      prompt = "Which command sets up Claude Code and Codex to use Rex?",
      choices = { "rex skill setup", "rex agents install", "rex do agents", "rex new claude" }, correct = 1,
      why = "rex skill setup, or ⇧⌘P, Install Rex for Agents. rex skill remove undoes it." },
    { id = "agents.status", taught = "skill_status", chapter = "09-agents", format = "fix",
      prompt = "You want to know whether Codex has Rex's skill. rex skill fails on its own. What works?",
      choices = { "rex skill status", "rex skill show codex", "rex client ls", "rex server status" }, correct = 1,
      why = "rex skill status lists each agent and whether its skill and hook are installed." },
    { id = "agents.beside", taught = "how", chapter = "09-agents", format = "predict",
      prompt = "You ask an agent in a Rex pane to run the tests beside you. Where do they run?",
      choices = { "In a new pane next to the agent", "In a new session", "On a remote server", "Inside the agent's own output" }, correct = 1,
      why = "'Beside you' means the agent's own session and pane, so it splits next to itself." },
    { id = "agents.activity", taught = "watch", chapter = "09-agents", format = "choice",
      prompt = "Several agents work in different tabs. Where do you see which ones need you?",
      choices = { "Activity, with ⌘.", "rex ls", "⇧⌘P", "The Undo Close menu" }, correct = 1,
      why = "Programs report working, done or blocked; Activity lists them all." },
    { id = "agents.resume", taught = "resume", chapter = "09-agents", format = "predict",
      prompt = "Rex restarts while Claude Code is mid-conversation, with the agent setup done. Then?",
      choices = { "It comes back in the same pane and conversation", "The conversation is lost", "It starts a new chat", "It moves to a new session" }, correct = 1,
      why = "The hook from the agent setup lets Claude Code resume where it was." },
  },
  practice = { title = "working with agents", lines = {
    "Give each agent its own tab, named for its task.",
    "Ask it to run things beside it, and to read the results itself.",
    "Watch Activity (⌘.) to see which agent needs you next.",
  } },
  reflect = { mastered = { "Rex's agent skill and hook", "how agents use rex commands", "program status and Activity", "resuming after a restart" } },
}

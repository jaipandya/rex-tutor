-- Tier 4 recap — scripts, actions and events, mixed up. The last chapter.
return {
  id = "tier4-boss", tier = 4, tier_end = 4, title = "Final recap", minutes = 5,
  intro = {
    "Scripts, actions and events, mixed up: a few questions, then one last layout.",
  },
  steps = {},
  quiz = {
    { id = "tier4.script", taught = "10-script:run", chapter = "tier4-boss", format = "choice",
      prompt = "You build the same three-pane tab every morning. What saves you the splitting?",
      choices = { "A layout script you run with rex do", "A new session each time", "Zooming", "rex capture" }, correct = 1,
      why = "A script builds the same layout in one command." },
    { id = "tier4.action", taught = "11-actions:keep", chapter = "tier4-boss", format = "predict",
      prompt = "You add an action to init.lua and run rex config reload. Where does it appear?",
      choices = { "In ⇧⌘P, and rex do runs it by name", "Only in the file", "In every pane's prompt", "Nowhere until you restart the Mac" }, correct = 1,
      why = "Config actions show in the palette and run from the CLI." },
    { id = "tier4.bind", taught = "11-actions:keep", chapter = "tier4-boss", format = "fix",
      prompt = "You want ⇧⌘L to run your dev action. What goes in init.lua?",
      choices = { "rex.bind(\"cmd+shift+l\", \"dev\")", "rex.action(\"cmd+shift+l\")", "rex.on(\"cmd+shift+l\", \"dev\")", "rex.call(\"dev\")" }, correct = 1,
      why = "rex.bind gives any action a key; rex.on is for events." },
    { id = "tier4.events", taught = "12-events:stop", chapter = "tier4-boss", format = "predict",
      prompt = "A script with rex.on is running in a pane. How long does it keep listening?",
      choices = { "Until you stop it with Ctrl-C, or it calls rex.stop", "Until the next event", "For one minute", "Until you open a new tab" }, correct = 1,
      why = "A listening script runs until you stop it, or until it stops itself with rex.stop." },
  },
  boss = {
    goal = "One last build: a 2×2 grid.",
    diagram = table.concat({ "┌─────┬─────┐", "│     │     │", "├─────┼─────┤", "│     │     │", "└─────┴─────┘" }, "\n"),
    skeleton = { "H(V(x,x),V(x,x))", "V(H(x,x),H(x,x))" }, target_seconds = 45,
  },
  practice = { title = "where to go from here", lines = {
    "The docs at superlogical.com/rex/docs cover every command, action and event.",
    "rex api list, rex events and rex actions show what's there on your own server.",
    "Start small: one script, one action, one key. Keep what you use.",
  } },
  reflect = { mastered = { "scripts, actions and events, together" } },
}

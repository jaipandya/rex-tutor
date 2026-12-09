-- Tier 1 boss — everything from chapters 0–3, mixed up. No new ideas, no hints.
return {
  id = "tier1-boss", tier = 1, tier_end = 1, title = "Recap", minutes = 5,
  intro = {
    "Everything so far, mixed up: a few questions, then one last layout to build.",
  },
  steps = {},
  quiz = {
    { id = "tier1.splitdown", taught = "01-panes:split_down", chapter = "tier1-boss", format = "do", measure = "vsplits",
      prompt = "Show me: split a pane downward.", answer = "⇧⌘D",
      choices = { "⇧⌘D", "⌘D", "⇧⌘↩", "⌘T" },
      why = "⇧⌘D splits down; ⌘D splits right." },
    { id = "tier1.session", taught = "express:sessions", chapter = "tier1-boss", format = "choice",
      prompt = "Which is the best use of a session?",
      choices = { "One per pane", "One per project", "One per command", "One per window" }, correct = 2,
      why = "A session is a workspace: one project's tabs, panes and running programs." },
    { id = "tier1.move", taught = "02-tabs:move", chapter = "tier1-boss", format = "predict",
      prompt = "You move the only pane out of a tab. What happens to that tab?",
      choices = { "It stays, empty", "It closes by itself", "It gets a new shell", "The move is refused" }, correct = 2,
      why = "Rex closes a tab once nothing is left in it." },
    { id = "tier1.watch", taught = "express:split", chapter = "tier1-boss", format = "choice",
      prompt = "You want to keep an eye on your server's logs while you code. Best move?",
      choices = { "Split your pane with ⌘D", "Start a new session", "Zoom your editor", "Quit and reopen Rex" }, correct = 1,
      why = "Split to watch two things at once. A new session is for a different project." },
  },
  boss = {
    goal = "Final build: a 2×2 grid.",
    diagram = table.concat({ "┌─────┬─────┐", "│     │     │", "├─────┼─────┤", "│     │     │", "└─────┴─────┘" }, "\n"),
    skeleton = { "H(V(x,x),V(x,x))", "V(H(x,x),H(x,x))" }, target_seconds = 60,
  },
  practice = { title = "make it stick", lines = {
    "Use Rex for your real work today, with a tab per job.",
    "Each time you reach for the mouse, try the shortcut instead.",
    "Forgot one? ⇧⌘P shows it.",
  } },
  reflect = { mastered = { "panes, tabs and the palette, all together" } },
}

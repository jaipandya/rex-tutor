-- Chapter 8 · Beyond this Mac — Rex servers on other machines, reached over SSH or the Tailscale
-- built into Rex; links that open where you are; Rex on iPhone and iPad. Nothing here changes the
-- learner's setup: they look, and read how to add a server when they want one.
local check = require("lib.check")

return {
  id = "08-everywhere", tier = 3, title = "Beyond this Mac", minutes = 7,
  intro = {
    "A Rex server can run on any machine you work on: a dev box, a build server, a cloud VM, a homelab.",
    "The app on your Mac connects to them all, and each one feels like it's on your Mac.",
  },
  fixture = {},
  steps = {
    { id = "servers", kind = "read", read = true, title = "Servers everywhere",
      body = {
        "Rex servers also run on Linux, FreeBSD and Windows. Your app connects over SSH, using the keys you already have, or over Tailscale, which is built into Rex: a server can join your tailnet without Tailscale installed.",
        "Its sessions and programs run over there; you see and type in them on your Mac. Name a server once, then use it with -S: rex -S build ls lists its sessions.",
      } },
    { id = "hosts", kind = "type", title = "See which servers you've added", cli = "rex hosts", reads = true,
      also_confirm = true, -- with hosts added, the list's exact heading isn't verified here
      done_title = "Listed your hosts",
      why = "rex hosts lists the other Rex servers you've added, by name. Rex calls them hosts.",
      learn = "To add one later: ⇧⌘P, Add Remote Host…, or rex hosts add build ssh://you@build.example.com, with your own user and machine.",
      habit = "Name hosts for what they are, like build or gpu, so rex -S build reads like a sentence.",
      hint = "Just rex hosts. If you haven't added any, it says so.",
      pass = function(ctx) return check.output_has(ctx, "No hosts.") or check.output_has(ctx, "LABEL") end },
    { id = "open", kind = "open", title = "Open a link from a pane", self_report = true, reads = true,
      cli = "rex open https://www.superlogical.com/rex/docs",
      done_title = "Opened a link from a pane",
      why = "rex open asks the app to open a link or file on the computer you're using. The app takes requests like this only once you allow it: Settings, General, Remote Control.",
      reacts = { { text = "Remote Control",
        say = "The app said no: Remote Control is off. To allow it, open ⇧⌘P, Settings…, and turn on Remote Control under General, then run the command again. Or skip this step with s." } },
      learn = "Even when the command runs on a server far away, the page opens on your Mac. Rex sets BROWSER to rex-open, so programs that open links do the same.",
      done_text = "Did the Rex docs open in your browser? Press ⏎. (Rather not turn on Remote Control? Press s to skip.)",
      hint = "Type it in a pane in this session and press ⏎." },
    { id = "more", kind = "read", read = true, title = "Phones, ports and files",
      body = {
        "Rex for iPhone and iPad connects to the same servers, so your sessions come with you. ⇧⌘P, Pair Device with QR Code… helps set one up.",
        "rex forward reaches a port on a server, like ssh -L. rex cp copies files, and a path on the server starts with a colon: rex cp app.log :/tmp/",
      } },
  },
  quiz = {
    { id = "everywhere.add", taught = "hosts", chapter = "08-everywhere", format = "choice",
      prompt = "You can already ssh to a machine called build. How do you add it to Rex?",
      choices = { "rex hosts add build ssh://you@build", "rex new build", "rex server start build", "rex -S build" }, correct = 1,
      why = "rex hosts add takes a name and an address; ssh:// uses your usual SSH setup." },
    { id = "everywhere.s", taught = "servers", chapter = "08-everywhere", format = "choice",
      prompt = "You added a host called build. Which lists the sessions over there?",
      choices = { "rex -S build ls", "rex ls build", "rex hosts build", "rex client ls build" }, correct = 1,
      why = "-S picks the server for any rex command." },
    { id = "everywhere.tailscale", taught = "servers", chapter = "08-everywhere", format = "predict",
      prompt = "Does a machine need the Tailscale app for its Rex server to join your tailnet?",
      choices = { "No: Tailscale is built into Rex", "Yes, always", "Only on Linux", "Only for iPhone" }, correct = 1,
      why = "Rex has Tailscale built in, so the server joins your tailnet as its own device." },
    { id = "everywhere.open", taught = "open", chapter = "08-everywhere", format = "predict",
      prompt = "A program on a remote Rex server opens a link. Where does it open?",
      choices = { "In the browser on the computer you're using", "On the server", "Nowhere", "In a new Rex tab" }, correct = 1,
      why = "Rex sets BROWSER to rex-open, which opens links where you are." },
    { id = "everywhere.cp", taught = "more", chapter = "08-everywhere", format = "fix",
      prompt = "You want app.log copied to /tmp on the server. Which works?",
      choices = { "rex cp app.log :/tmp/", "rex cp app.log /tmp/", "rex send app.log /tmp/", "rex forward app.log" }, correct = 1,
      why = "A path on the server starts with a colon; without it, both paths are on this machine." },
  },
  practice = { title = "a build server", lines = {
    "rex hosts add build ssh://you@build.example.com, once.",
    "rex -S build new api starts a session over there.",
    "Run the heavy work there; read it on your Mac. Links it opens come to your browser.",
  } },
  reflect = { mastered = { "servers on other machines, over SSH or Tailscale", "rex hosts and rex -S", "rex open", "rex forward and rex cp" } },
}

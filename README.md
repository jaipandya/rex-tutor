<h1 align="center">Rex Tutor 🦖</h1>

<p align="center">
  Learn the <a href="https://www.superlogical.com/rex">Rex</a> terminal by using it: a tutor that floats beside your panes,<br>
  tells you what to try, and notices when you've done it.
</p>

<p align="center">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-7bc47f?style=flat-square"></a>
  <img alt="Rex 1.0.1 or newer" src="https://img.shields.io/badge/Rex-1.0.1%2B-f2a33a?style=flat-square">
  <img alt="macOS" src="https://img.shields.io/badge/macOS-Rex%20app-8b9098?style=flat-square">
</p>

<p align="center">
  <img src="docs/media/learn.gif" width="900" alt="The tutor floats beside the panes in a Rex tab. The learner presses ⌘D, then types rex split --split=below, then moves focus and zooms; after each one the tutor ticks the step off, explains what happened and a good habit, and shows the next step.">
</p>

Rex Tutor runs **inside Rex**. Each step shows the app shortcut and, where there is one, the `rex`
command that does the same, and you use whichever you like. When you've done it, the tutor explains what just happened, why it
matters and a good habit to keep, then moves on.

It takes you from your first split to your first script in 19 chapters, about two hours in all,
and you can stop and resume at any point.

## Questions that stick

Each chapter ends with a few short questions, only about what it taught. Some you answer by doing
the thing in a pane. Anything you miss comes back later.

<p align="center">
  <img src="docs/media/quiz.gif" width="900" alt="End-of-chapter questions in the tutor: a shortcut question answered correctly, then a question about zoom answered wrongly, with the right answer and why.">
</p>

## Ask the AI, if you like

Have Claude Code or Codex on your Mac? The tutor offers it once, when it first starts. Say yes,
and you can press **?** on any screen to ask something: "why did zoom do that?", "what's the
shortcut again?", "I know this, skip ahead to sessions". The answer appears in the tutor, in a
few lines.

- **It knows where you are.** Each question goes with your chapter and step, a short list of what
  you've done so far, your last few questions, and the names of the tabs and panes in the Tutor
  session. So "why?" makes sense as a follow-up. Shortcuts in it are your own, if you've changed
  any.
- **It won't do the steps for you.** Ask it to skip a step, show the hint or go to a chapter and it
  offers a button; nothing moves until you press **g**. It's off during the end-of-chapter
  questions.
- **It notices when you're stuck.** After a hint, or two minutes on one step, the step offers to
  ask what's wrong, with the question already typed.
- **It's light.** One short call per question, and only when you ask. Claude Code runs with its
  smallest model, low effort and no tools; Codex runs in its read-only sandbox. It uses your own
  sign-in: the tutor adds no keys or accounts.

Change your mind any time: **m**, then **a**. Without it, the tutor works exactly the same.

## Your own shortcuts

Rebound a key? The tutor shows yours. If you've moved the command palette off ⇧⌘P, in
`~/.config/rex/init.lua` or in the app's Settings, every step, hint and question names your key
instead, and it updates as soon as you change it. A question that no longer makes sense with
your keys (say, "which shortcut opens the palette?" when you've removed that shortcut) is
skipped. Shortcuts you set in the Mac app's Settings count when the tutor runs on the same Mac
as the app; on a remote server, it goes by that server's config file.

## What you'll learn

| Part | Chapters |
|---|---|
| Introduction | Sessions, panes, tabs and the command palette in ten minutes, and why your work survives quitting the app |
| 1 · Getting around | Panes · Tabs (and swapping and resizing panes) · Palette & polish · Find and copy (⌘F, and copy mode with Vim's keys) · Recap |
| 2 · Sessions and running things | Sessions · Running things (`rex run`, `send`, `send-key`, `capture`, `--wait`) · Floating panes · Recap |
| 3 · Rex everywhere | The server · Beyond this Mac (SSH, Tailscale, `rex hosts`, `rex -S`, `rex open`, `forward`, `cp`, iPhone and iPad) · Agents (skill and hook, program status, Activity) · Recap |
| 4 · Make Rex yours | Your first script · Your own actions and keys · Reacting to events · Beyond the terminal (file browser, viewer and Lua blocks; needs Rex Server 1.1) · Final recap |

## Requirements

Rex 1.0.1 or newer, with the Mac app. Nothing else to install.

One chapter, Beyond the terminal, needs Rex Server 1.1 or newer, which is still a preview. The tutor
asks your Rex what it can do. If it can't show the chapter yet, the tutor says so and carries on, then
offers you the chapter once your Rex can.

Optional: [Claude Code](https://claude.com/claude-code) or [Codex](https://github.com/openai/codex),
signed in, to [ask the AI](#ask-the-ai-if-you-like) while you learn.

One step (opening a link with `rex open`) needs **Remote Control** turned on in Rex's Settings,
under General; the tutor explains this when you get there, and you can skip it.

## Install

```sh
git clone https://github.com/jaipandya/rex-tutor.git
rex do rex-tutor/dist/rex-tutor.lua install=true
```

The installer copies the tutor to `~/.local/share/rex-tutor/` and adds the palette entries (see
[What it touches](#what-it-touches)), so you can delete the clone afterwards.

## Update

Close the tutor first (palette, **Close Tutor**), then get the latest version and install it over the
old one. Your progress stays.

```sh
curl -fL -o /tmp/rex-tutor.lua https://github.com/jaipandya/rex-tutor/releases/latest/download/rex-tutor.lua
rex do /tmp/rex-tutor.lua install=true
```

The next time you start it, the tutor tells you what's new, once. If a new chapter is behind you, one
key opens it, and finishing it brings you back to where you were. The tutor never checks for updates
itself: to hear about them, watch this repository's releases on GitHub. What changed in each version
is in the [changelog](CHANGELOG.md).

## Start

Press **⇧⌘P**, type **Tutor**, and choose **Tutor: Start or Resume**.

Rex switches to a session called **Tutor**, and the tutor floats in the tab you're in. It follows
you from tab to tab; drag or resize it and it remembers. Progress saves after every step: start
again any time to carry on where you left off.

The palette also has:

- **Close Tutor**, while it's running (or press **q** twice in the tutor).
- **Reset Tutor Progress**, to start over or to restart at any chapter while keeping your progress.
- **Uninstall Tutor**.

Inside the tutor, **m** opens a menu: jump to a chapter, review questions, see your map, or turn
Ask the AI on or off. **?** asks the AI, once it's on.

## What it touches

- **Sessions:** it makes one session, `Tutor`, and works inside it. In the Sessions chapter you
  make a practice session yourself, under a name the tutor picks; it only ever closes that one.
  It never renames, closes or reads inside your own sessions (it lists their names in two places,
  to suggest a session to visit and to pick a free name).
- **Panes:** it reads the output of the panes in its own session, to notice when a command you
  typed has run.
- **Files:** progress and a log in `~/.local/state/rex-tutor/`, the tutor itself in
  `~/.local/share/rex-tutor/`, and small practice scripts in the state folder for the scripting
  chapters. The state folder also holds `context.json` (where you are, for AI agents to read) and,
  with Ask the AI on, `ask/`: this run's questions and answers, cleared each time the tutor starts.
- **Config:** the installer adds one marked block to `~/.config/rex/init.lua` (keeping a backup)
  so the palette entries exist, and **Uninstall Tutor** removes exactly that block. The tutor
  reloads your config when it starts and closes, so Close Tutor appears only while it runs. It
  never edits your config otherwise: the actions chapter uses a practice file.
- **A practice block:** while the Beyond the terminal chapter is open, Rex also runs a small card the
  tutor wrote (`blocks/rex_tutor_today.lua` in the state folder). When you leave the chapter or close
  the tutor, it closes the card and Rex stops running it.
- **Settings:** none. Agent setup (`rex skill setup`) is offered in the Agents chapter, and only
  happens if you run it.
- It reads your Mac's keyboard layout, to mention when a shortcut may be on another key.
- **Shortcuts:** it asks your Rex server what each key does (`client.keymap`, which reads
  nothing new and changes nothing) and, when the app runs on this Mac, reads the shortcuts you set
  in its Settings (`~/Library/Application Support/com.superlogical.rex/Shortcuts/shortcuts.json`).
  It only reads them, and only to show your keys.
- **Agents:** when it starts, it checks which of Claude Code and Codex are installed
  (`rex skill status`, and running `--version`), to offer Ask the AI.

The tutor itself talks only to your own Rex server. With Ask the AI on, each question you ask, with
the context above, goes to the agent you chose, and from there to its provider (Anthropic or
OpenAI) under your own account. Nothing is sent unless you ask.

## Reset or remove

Use the palette, or:

```sh
rex do ~/.local/share/rex-tutor/rex-tutor.lua reset=true      # asks, then deletes progress and the tutor's sessions
rex do ~/.local/share/rex-tutor/rex-tutor.lua uninstall=true  # removes the palette entries and files; keeps progress
```

Without the palette, `rex do ~/.local/share/rex-tutor/rex-tutor.lua` starts it (then ⌘K, Tutor).
Add `goto=04-sessions` (any id from `chapters/index.lua`) to start at a chapter.

## Development

```sh
rex do tests/run.lua                      # unit tests (no changes to your server)
rex do tests/run.lua integration=true     # live tests: throwaway sessions, removed afterwards
rex do tests/playtest.lua                 # a scripted run of the Panes chapter through the bundle
tests/blocks_live.sh "$(which rex)"       # the blocks chapter on a Rex server of its own
rex do tools/bundle.lua                   # rebuild dist/rex-tutor.lua
rex do rex-tutor.lua                      # run from the source tree
```

The GIFs above are drawn from the tutor's real screens (the chapter runs against the in-memory Rex
the tests use) inside a mock window, so they show nothing from a real machine. To redraw them
(needs Chrome and ffmpeg):

```sh
rex do tools/demo/frames.lua height=26    # the tutor's screens → tools/demo/build/
CHROME=/path/to/chrome node tools/demo/record.mjs   # → docs/media/*.gif
```

The live tests never touch your real config or install: they use temporary folders and pass
`reload=false`.

How it's built:

```
rex-tutor.lua       launcher: install, uninstall, start, close, reset
coach.lua           the tutor program (runs hidden in the Tutor session)
lib/driver.lua      runs a chapter: fixtures, following you between tabs, focus, reading output
lib/flow.lua        one chapter: intro → steps → questions → final build → done
lib/render.lua      every screen, drawn to fit 48 columns
lib/keys.lua        your own shortcuts: which of the course's keys you've rebound, and to what
lib/rexio.lua       the only module that talks to Rex, and only to what the tutor owns
lib/ask.lua         Ask the AI: the prompt it sends, the commands that run it, plain-text answers
lib/news.lua        what's new, shown once after an update
lib/agents.lua      which AI agents are on this Mac
lib/context.lua     context.json: where the learner is, for AI agents to read
chapters/*.lua      the course; chapters/index.lua sets the order
tests/              unit tests against an in-memory Rex, plus live tests
tools/              the bundler, the README demos (tools/demo/), and the data for the vimninja.com page (tools/site/)
```

Each chapter is a Lua table of steps (with how to detect each one), short reading pages, a
practice workflow and questions; every question names the step that taught it, and a test
checks it. See `chapters/01-panes.lua` for the shape. The states around the blocks chapter are drawn in
[docs/blocks-statechart.md](docs/blocks-statechart.md), and a test walks all of them.

## License

[MIT](LICENSE) © 2026 Jai Pandya.

Rex Tutor is an independent project and is not affiliated with or endorsed by Superlogical, the
makers of Rex.

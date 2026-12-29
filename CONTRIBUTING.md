# Contributing

Thanks for helping make Rex easier to learn. Bug reports, ideas for lessons and pull requests are
all welcome.

## Before you start

For anything bigger than a small fix, open an issue first so we can agree on the shape.

## Working on it

You need Rex 1.0.1 or newer with the Mac app. Everything runs through `rex do`:

```sh
rex do tests/run.lua                      # unit tests (no changes to your server)
rex do tests/run.lua integration=true     # live tests: throwaway sessions, removed afterwards
rex do tests/playtest.lua                 # a scripted run of the Panes chapter through the bundle
rex do tools/bundle.lua                   # rebuild dist/rex-tutor.lua
rex do dist/rex-tutor.lua install=true    # install your build, then ⇧⌘P → Tutor: Start or Resume
```

Commit the rebuilt `dist/rex-tutor.lua` with your change: the install steps use it.

## Writing lessons

The course lives in `chapters/`, one Lua table per chapter (see `chapters/01-panes.lua`). A few
rules keep it good to learn from:

- **Ask only what a step taught.** Every question names the step that taught it, and a test checks
  that.
- **Teach a habit, not just a key.** After each step, say what happened, why it matters and a good
  habit to keep.
- **Never undo the learner's work behind their back.** The tutor works only in its own session and
  the practice session it names.
- **Name shortcuts by their default keys.** The tutor swaps in the learner's own keys where
  they've rebound one (`lib/keys.lua`). A shortcut new to the course goes in its table, with the
  action it runs, or on its list of keys left as written; a test checks every one.
- **Say what a chapter needs.** If it uses something only newer Rex servers offer, give it `requires`
  and teach `rexio.supports` to ask the running Rex for it. Never go by the version. The tutor then
  tells people without it, carries on, and offers the chapter later.
- **Note it in the changelog.** `CHANGELOG.md` has a section per version, and vimninja.com shows it.
- **Keep it narrow.** Screens are drawn for the floating tutor, 48 columns by default and anywhere
  from 36 to 72 (`lib/render.lua`); check yours at 36.

If a change alters what the tutor shows, redraw the README GIFs (see the README's Development
section).

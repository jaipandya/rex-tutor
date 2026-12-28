-- Find and copy — search what a pane has printed, and copy from it without the mouse (copy mode).
local check = require("lib.check")

-- A long build log, so the lines to find are far above what fits on screen. It stays put: typing in
-- it shows nothing, and ctrl+c doesn't end it. Lines are short, because the tutor covers the right
-- of the tab. "error", "ticket" and "release" each appear once.
local LOG = table.concat({
  "trap '' INT; stty -echo 2>/dev/null",
  "i=1; while [ $i -le 300 ]; do",
  "  case $((i % 5)) in 0) w=linked;; 1) w=compiled;; 2) w=checked;; 3) w=bundled;; *) w=copied;; esac",
  "  echo \"[$i/300] $w part $i\"",
  "  [ $i -eq 90 ] && echo 'error: build failed, ticket QX7341'",
  "  [ $i -eq 190 ] && echo 'release code: MANGO58'",
  "  i=$((i+1))",
  "done",
  "echo 'build finished with 1 problem'",
  "while :; do sleep 3600; done",
}, "\n")

-- Somewhere to paste. It isn't a shell: it only shows what arrives, so nothing pasted can run.
local PASTE = table.concat({
  "trap '' INT; stty -icanon -echo min 1 time 1 2>/dev/null",
  "printf '\\n  Paste here. I only show what you paste; nothing runs.\\n\\n'",
  "while :; do",
  "  c=$(dd bs=4096 count=1 2>/dev/null | LC_ALL=C tr -d '\\000-\\010\\013-\\037\\177')",
  "  if [ -n \"$c\" ]; then printf '  > %s\\n' \"$c\"; else sleep 0.2; fi",
  "done",
}, "\n")

-- What the tutor floats over, so the log's own search box (top right of its pane) stays in view.
local WEB = "trap '' INT; stty -echo 2>/dev/null; printf '\\n  web server ready on http://localhost:3000\\n'; while :; do sleep 3600; done"

local LINE, TICKET, CODE = "error:buildfailed,ticketQX7341", "QX7341", "MANGO58"

-- The ticket number on its own: not as the end of the whole line.
local function ticket_alone(text)
  local from = 1
  while true do
    local a, b = text:find(TICKET, from, true)
    if not a then return false end
    if text:sub(math.max(1, a - 6), a - 1) ~= "ticket" then return true end
    from = b + 1
  end
end

return {
  id = "03b-copy", tier = 1, title = "Find and copy", minutes = 8,
  intro = {
    "The line you need has usually scrolled away. Here you'll search everything a pane has printed, then copy from it without touching the mouse.",
    "The keys for copying are Vim's. Never used Vim? You only need a few, and I'll show you each one.",
  },
  diagram = table.concat({
    "┌───────────┬──────┐",
    "│ build     │ web  │",
    "│ a log     │      │",
    "├───────────┴──────┤",
    "│ paste            │",
    "└──────────────────┘",
  }, "\n"),
  fixture = {
    { name = "LOG", kind = "window", window_label = "Build", label = "build", command = { "sh", "-c", LOG } },
    { name = "PASTE", kind = "split", of = "LOG", dir = "below", ratio = 0.25, label = "paste", command = { "sh", "-c", PASTE } },
    { name = "WEB", kind = "split", of = "LOG", dir = "right", ratio = 0.42, label = "web", command = { "sh", "-c", WEB } },
  },
  steps = {
    { id = "find", kind = "find", title = "Find the error in the build log", self_report = true, in_pane = true, closes = { "WEB" },
      setup = "I've opened a tab called Build, with a long log in the pane build. Click that pane.",
      where = { pane = "LOG", here = "You're in the pane build, in the Build tab." },
      app = "⌘F, type error, ⏎",
      done_title = "Found the error",
      why = "⌘F searches everything the pane has printed, not only what's on screen.",
      learn = "The search went back through everything the pane had printed, about 200 lines up. Upper or lower case makes no difference.",
      habit = "Search for the word you expect, like error or failed, instead of scrolling and hoping.",
      done_text = "Found it? Press `Esc` to close the search, then click me and press ⏎.",
      hint = "The search box opens at the top right of the pane you're in. If it's in the wrong pane, press `Esc`, click the pane build and try again." },
    { id = "walk", kind = "walk", title = "Move around the log with the keyboard", self_report = true, in_pane = true, closes = { "WEB" },
      term = { word = "copy mode", text = "In copy mode your keys move a cursor through the pane's text instead of typing." },
      where = { pane = "LOG", here = "You're in the pane build, in the Build tab." },
      setup = "Click the pane build, in the Build tab.",
      app = "⇧⌘C, then `h` `j` `k` `l`",
      done_title = "Moved around in copy mode",
      why = "`h` and `l` go left and right, `j` and `k` go down and up. The arrow keys work too. Press `q` to leave.",
      learn = "While you're in copy mode the corner of the pane says COPY. `q` or `Esc` leaves it, and your keys type again.",
      habit = "`j` is down and `k` is up in many terminal programs, like less and man, so these are worth learning once.",
      done_text = "Tried it? Click me and press ⏎.",
      hint = "Nothing moves? Look for COPY in the pane's bottom corner. If it isn't there, click the pane build and press ⇧⌘C again." },
    { id = "line", kind = "copy_line", title = "Copy the whole error line and paste it", reads = true, closes = { "WEB" },
      setup = "In the pane build, start copy mode, search with `/`, select the line and copy it.",
      app = "⇧⌘C, then `/` error ⏎, then `V`, then `y`. Click the pane paste and press ⌘V.",
      done_title = "Copied a line without selecting it by hand",
      why = "`/` searches, `V` selects the whole line, and `y` copies it to the clipboard and leaves copy mode.",
      learn = "`/` searches, `V` takes the whole line, `y` copies. Vim calls copying yanking, which is why it's `y`.",
      habit = "Copy an error with `V` and `y`, and it comes out whole, with no stray spaces.",
      hint = "`V` is a capital: shift and v. After `/`, type error with no space before it. The pane paste is along the bottom of the Build tab.",
      pass = function(ctx) return check.squashed(ctx, "PASTE"):find(LINE, 1, true) ~= nil end },
    { id = "word", kind = "copy_word", title = "Now copy only the ticket number, and paste it", reads = true, closes = { "WEB" },
      setup = "It's at the end of the same line: QX7341.",
      app = "⇧⌘C, then `/` ticket ⏎, then `w` `v` `e` `y`. Click the pane paste and press ⌘V.",
      done_title = "Copied one word",
      why = "`w` jumps to the next word, `v` starts selecting there, and `e` goes to the end of the word.",
      learn = "Small `v` selects from the cursor, and any move stretches it: `e` to the end of the word, `w` to the next one, `l` one letter.",
      example = "To copy a file's path from an error: search for it with `/`, press `v`, then `e` until it's all selected, then `y`.",
      hint = "One key at a time. Took too much? Press `Esc` and start again with ⇧⌘C.",
      reacts = { { text = "ticket " .. TICKET, say = "That's the whole line. This time take only the number: after the search, press `w` `v` `e` `y`." } },
      pass = function(ctx) return ticket_alone(check.squashed(ctx, "PASTE")) end },
    { id = "when", kind = "read", read = true, title = "Mouse or copy mode?", closes = { "WEB" },
      body = {
        "The mouse still works: drag over some text, then ⌘C. For something right in front of you, that's fine.",
        "Copy mode is better when the text is far up, longer than the screen, or your hands are already on the keyboard.",
        "Like these keys? They're Vim's. VimNinja, by the maker of this tutor, teaches the rest: vimninja.com",
      } },
    { id = "challenge", kind = "copy_challenge", title = "Challenge: find the release code and paste it", faded = true, reads = true, closes = { "WEB" },
      setup = "It's in the same log, on a line that starts with release. Put the code in the pane paste, without the mouse if you can.",
      done_title = "Found it, copied it, pasted it",
      why = "Search, select, copy: the same few keys for any text in any pane.",
      hint = "In the pane build: ⇧⌘C, then `/` release ⏎, then `V`, then `y`. ⌥⌘ and the down arrow takes you to the pane paste.",
      pass = function(ctx) return check.squashed(ctx, "PASTE"):find(CODE, 1, true) ~= nil end },
  },
  quiz = {
    { id = "copy.find", taught = "find", chapter = "03b-copy", format = "choice",
      prompt = "Your server has been printing for an hour. What finds the word timeout in all of it?",
      choices = { "⌘F, then timeout", "⇧⌘P, then timeout", "⌘K, then timeout", "Scrolling is the only way" }, correct = 1,
      why = "⌘F searches everything the pane has printed. ⇧⌘P finds actions and panes, not text in them." },
    { id = "copy.start", taught = "walk", chapter = "03b-copy", format = "choice",
      prompt = "Which shortcut starts copy mode?",
      choices = { "⇧⌘C", "⌘F", "⌘T", "⇧⌘↩" }, correct = 1,
      why = "⇧⌘C starts copy mode in the pane you're in. ⌘F only searches." },
    { id = "copy.leave", taught = "walk", chapter = "03b-copy", format = "fix",
      prompt = "You type ls, but nothing appears, and the corner of the pane says COPY. What do you do?",
      choices = { "Press `q` or `Esc`", "Close the pane", "Quit Rex and reopen it", "Press ⏎ twice" }, correct = 1,
      why = "The pane is in copy mode, so your keys move the cursor. `q` or `Esc` leaves it." },
    { id = "copy.line", taught = "line", chapter = "03b-copy", format = "predict",
      prompt = "In copy mode you press `V`, then `y`. What's on the clipboard?",
      choices = { "The whole line the cursor was on", "One letter", "Everything in the pane", "Nothing until you press ⌘C" }, correct = 1,
      why = "`V` selects the whole line; `y` copies it and leaves copy mode." },
    { id = "copy.word", taught = "word", chapter = "03b-copy", format = "predict",
      prompt = "The cursor is on the first letter of a word. You press `v`, then `e`, then `y`. What did you copy?",
      choices = { "That word", "The whole line", "The word before it", "The rest of the pane" }, correct = 1,
      why = "`v` starts selecting at the cursor and `e` goes to the end of the word." },
  },
  practice = { title = "an error, from log to search box", lines = {
    "A build fails and the error has scrolled away: ⇧⌘C, then `/` error ⏎.",
    "`V`, then `y`, takes the whole line. Paste it in your search or your AI agent.",
    "Only want to read it? ⌘F is quicker.",
  } },
  reflect = { mastered = { "find text in a pane with ⌘F", "copy mode, and how to leave it", "copy a line with `V` and `y`", "copy a word with `v`, `e` and `y`" } },
}

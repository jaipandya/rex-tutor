-- Keyboard input for the coach. The coach pane's command runs a tiny background reader that
-- appends raw keys to a file (see docs/spike-notes.md §2); the coach polls that file.
local input = {}

local NAMES = { ["\n"] = "enter", ["\r"] = "enter", ["\127"] = "backspace", ["\8"] = "backspace", [" "] = "space", ["\t"] = "tab",
  ["\1"] = "focus_in", ["\2"] = "focus_out" }

-- opts.from_end: skip what's already in the file (keys pressed before this coach started).
function input.reader(path, opts)
  local r = { path = path, offset = 0 }
  if opts and opts.from_end then
    local f = io.open(path, "rb")
    if f then r.offset = f:seek("end") or 0; f:close() end
  end
  function r:read()
    local f = io.open(self.path, "rb")
    if not f then return {} end
    f:seek("set", self.offset)
    local data = f:read("*a") or ""
    f:close()
    -- An escape sequence cut off at the end waits for the next read, so it arrives whole.
    local tail = data:match("\27%[?[%d;]*$") or data:match("\27O$")
    -- A lone Esc that's still alone a read later (0.1 s) is the Esc key, not the start of a sequence.
    if tail == "\27" and data == tail and self.held_esc then
      self.offset, self.held_esc = self.offset + 1, nil
      return { "esc" }
    end
    self.held_esc = tail == "\27" or nil
    if tail then data = data:sub(1, #data - #tail) end
    self.offset = self.offset + #data
    -- Focus reports (the viewer turns them on): ESC [ I when the tutor gains focus, ESC [ O when
    -- it loses it.
    data = data:gsub("\27%[I", "\1"):gsub("\27%[O", "\2")
    data = data:gsub("\27%[[%d;]*[%a~]", ""):gsub("\27O%a", ""):gsub("\27", "")
    local keys = {}
    for ch in data:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
      keys[#keys + 1] = NAMES[ch] or ch
    end
    return keys
  end
  return r
end

-- The shell command for the coach pane: start the key reader, then exec the coach.
function input.pane_command(keyfile, coach_argv)
  local q = function(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
  local argv = {}
  for i, a in ipairs(coach_argv) do argv[i] = q(a) end
  return { "sh", "-c", "stty -icanon -echo min 1; : > " .. q(keyfile) ..
    "; (while dd bs=1 count=1 2>/dev/null; do :; done) </dev/tty >> " .. q(keyfile) ..
    " & exec " .. table.concat(argv, " ") }
end

-- The shell command for the floating coach (the viewer): hide the cursor, send keys to the same
-- key file, and redraw the coach's screen whenever its sequence file changes. "quit" ends it.
-- Plain sh, read and cat only: no extra tools.
function input.viewer_command(keyfile, screenfile, seqfile)
  local q = function(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
  return { "sh", "-c", "stty -icanon -echo min 1 2>/dev/null; printf '\\033[?25l\\033[?1004h'; " ..
    "(while dd bs=1 count=1 2>/dev/null; do :; done) </dev/tty >> " .. q(keyfile) .. " & " ..
    "last=; while :; do s=; read s < " .. q(seqfile) .. " 2>/dev/null; " ..
    "if [ \"$s\" = quit ]; then exit 0; fi; " ..
    "if [ \"$s\" != \"$last\" ]; then last=$s; cat " .. q(screenfile) .. " 2>/dev/null; fi; sleep 0.15; done" }
end

return input

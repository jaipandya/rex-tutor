-- Ask the AI: one short, cheap call to an agent on this Mac (Claude Code, Codex or OpenCode),
-- answered in the tutor's panel. Each call sends a small record the tutor keeps: what happened,
-- the last few questions, where the learner is now, then the question. What changes least comes
-- first, so the agent's prompt cache (Claude's especially) reuses everything before the question.
local ask = {}

ask.MAX_JOURNAL = 24 -- lines of "what happened"
ask.MAX_QA = 4       -- recent questions and answers

ask.SYSTEM = table.concat({
  "You are the helper inside Rex Tutor, a hands-on tutorial for the Rex terminal (a terminal multiplexer: a Mac app plus the rex command).",
  "The learner pressed ? to ask you something while learning.",
  "Answer in at most 60 words, plain text, no headings or lists unless they truly help.",
  "Use the shortcut and command given for the current step. Don't invent other Rex shortcuts or commands; if you're unsure, say which `rex <command> --help` to check.",
  "Never do the step for them. Never give the answer to a quiz question.",
  "If they ask to skip this step, see the hint, or go to a chapter, end with one last line, exactly one of:",
  "ACTION: skip",
  "ACTION: hint",
  "ACTION: goto <chapter id>",
}, "\n")

-- info: {chapters, journal = {lines}, qa = {{q, a}}, where = text, question = text}.
-- Returns the system prompt and the prompt.
function ask.prompt(info)
  local out = { "Chapters (id: title):" }
  for _, c in ipairs(info.chapters or {}) do out[#out + 1] = "- " .. c.id .. ": " .. c.title end
  out[#out + 1] = ""
  out[#out + 1] = "What has happened so far:"
  for _, l in ipairs(info.journal or {}) do out[#out + 1] = "- " .. l end
  if #(info.qa or {}) > 0 then
    out[#out + 1] = ""
    out[#out + 1] = "Their earlier questions:"
    for _, x in ipairs(info.qa) do
      out[#out + 1] = "Q: " .. x.q
      out[#out + 1] = "A: " .. x.a
    end
  end
  out[#out + 1] = ""
  out[#out + 1] = "Where they are now:"
  out[#out + 1] = info.where or ""
  out[#out + 1] = ""
  out[#out + 1] = "Their question: " .. (info.question or "")
  return ask.SYSTEM, table.concat(out, "\n")
end

-- Where the learner is, from a driver model and its chapter, in a few lines.
function ask.where(model, ch)
  local l = { "Chapter: " .. (ch and (ch.id .. " (" .. ch.title .. ")") or "?") .. ". Screen: " .. tostring(model.mode) .. "." }
  if model.mode == "gate" then
    l[#l + 1] = "The tutor is explaining that the chapter " .. tostring(model.title) .. (model.reason == "install"
      and " needs the tutor to be installed again." or " needs a newer Rex (Rex Server 1.1 or newer).") .. " They can carry on without it."
  end
  local s = model.step
  if model.mode == "step" and s then
    l[#l + 1] = "Step: " .. tostring(s.title) .. (s.app and (". Shortcut: " .. s.app) or "") .. (s.cli and (". Command: " .. s.cli) or "") .. "."
    if s.why then l[#l + 1] = "Why: " .. s.why end
    if s.hint then l[#l + 1] = "Hint: " .. s.hint end
  end
  return table.concat(l, "\n")
end

-- The learner's tabs in the tutor's session, briefly: what the agent needs to see what's wrong.
function ask.layout(view)
  local out = { "Their tabs:" }
  for _, w in ipairs(view and view.windows or {}) do
    local names, n = {}, 0
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        n = n + 1
        local lab = b.label or "pane"
        if b.block_id == w.focused_block_id then lab = lab .. " (focused)" end
        if b.block_id == w.zoomed_block_id then lab = lab .. " (zoomed)" end
        if layer.kind ~= "tiled" then lab = lab .. " (floating)" end
        names[#names + 1] = lab
      end
    end
    out[#out + 1] = "- " .. tostring(w.label) .. (w.window_id == view.active_window_id and " (showing)" or "") ..
      ": " .. n .. " pane" .. (n == 1 and "" or "s") .. (n > 0 and (": " .. table.concat(names, ", ")) or "")
  end
  return table.concat(out, "\n")
end

-- Plain text only: the answer is drawn in the learner's terminal, so no escape sequence (colours,
-- links, clipboard writes, titles) and no control character but a newline gets through.
local function strip(s)
  s = s:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\27]*\27\\", "") -- OSC, ended by BEL or ST
  s = s:gsub("\27%[[\48-\63]*[\32-\47]*[\64-\126]", "")             -- CSI
  s = s:gsub("\27[PX^_][^\27]*\27\\", ""):gsub("\27.?", "")          -- DCS and the like, then any other ESC
  s = s:gsub("\t", " "):gsub("[%z\1-\9\11-\31\127]", "")
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The answer, and an action if its last line asks for one the tutor can do.
-- chapter_ids: {[id] = true}.
function ask.parse(raw, chapter_ids)
  local text = strip(raw or "")
  local body, last = text:match("^(.-)\n?%s*(ACTION:[^\n]*)%s*$")
  if not last then return { text = text } end
  local action
  local kind, arg = last:match("^ACTION:%s*(%a+)%s*(%S*)")
  if kind == "skip" or kind == "hint" then
    action = { kind = kind }
  elseif kind == "goto" and chapter_ids and chapter_ids[arg] then
    action = { kind = "goto", id = arg }
  end
  return { text = strip(body), action = action }
end

-- The shell script that runs one question for `agent` in the folder holding system.txt and
-- prompt.txt, writing the answer to answer.tmp. Small model and low effort where the agent has
-- them; no tools; nothing kept between calls (the tutor sends its own record each time).
function ask.script(agent)
  if agent == "claude" then
    return 'claude -p --model haiku --effort low --tools "" --no-session-persistence --strict-mcp-config ' ..
      '--disable-slash-commands --system-prompt "$(cat system.txt)" "$(cat prompt.txt)" > answer.tmp 2>/dev/null'
  elseif agent == "codex" then
    return 'codex exec --ephemeral --skip-git-repo-check -s read-only -c model_reasoning_effort=low ' ..
      '-o answer.tmp "$(cat system.txt; echo; cat prompt.txt)" > /dev/null 2>&1'
  end
end

return ask

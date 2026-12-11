-- AI coding agents the tutor can offer for Ask the AI: only ones it can run with no tools that
-- change anything (Claude Code with no tools, Codex in its read-only sandbox). Rex knows some (`rex skill status --json`);
-- the rest are found by running them once (`--version`), so a leftover shim doesn't count.
local agents = {}

agents.LIST = {
  { id = "claude", name = "Claude Code", bin = "claude" },
  { id = "codex", name = "Codex", bin = "codex" },
}

function agents.find(id)
  for _, a in ipairs(agents.LIST) do if a.id == id then return a end end
end

-- status_json: `rex skill status --json`; works: lines of ids whose `--version` ran. Ordered as LIST.
function agents.detect_from(status_json, works)
  local found = {}
  local ok, st = pcall(rex.json.decode, status_json or "")
  if ok and type(st) == "table" then
    for _, h in ipairs(st.harnesses or {}) do if h.detected then found[h.id] = true end end
  end
  for id in (works or ""):gmatch("%S+") do found[id] = true end
  local out = {}
  for _, a in ipairs(agents.LIST) do if found[a.id] then out[#out + 1] = a end end
  return out
end

-- Look once, at start. The check runs in the learner's login shell, where their PATH is.
function agents.detect()
  local okst, st = pcall(rex.exec, { "rex", "skill", "status", "--json" })
  local known = {}
  local ok, parsed = pcall(rex.json.decode, okst and st and st.stdout or "")
  if ok and type(parsed) == "table" then
    for _, h in ipairs(parsed.harnesses or {}) do if h.detected then known[h.id] = true end end
  end
  local try = {}
  for _, a in ipairs(agents.LIST) do if not known[a.id] then try[#try + 1] = a.bin end end
  local works = ""
  if #try > 0 then
    local script = "for b in " .. table.concat(try, " ") ..
      "; do command -v \"$b\" >/dev/null 2>&1 && \"$b\" --version >/dev/null 2>&1 </dev/null && echo \"$b\"; done"
    local okw, r = pcall(rex.exec, { os.getenv("SHELL") or "/bin/zsh", "-lc", script })
    works = okw and r and r.stdout or ""
  end
  return agents.detect_from(okst and st and st.stdout or "", works)
end

return agents

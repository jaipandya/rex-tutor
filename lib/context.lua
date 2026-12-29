-- context.json: where the learner is, for AI agents to read (Claude Code, Codex...). Schema 1:
-- fields may be added; renaming or removing one bumps the schema. A quiz question goes out without
-- its choices or answer. Nothing in the tutor reads this file.
local context = {}
local keys = require("lib.keys")

context.SCHEMA = 1

function context.build(model, store, info)
  local c = {
    schema = context.SCHEMA, version = info.version, running = info.running, updated_at = info.now,
    coach_block = info.coach_block, lab_session = info.lab_session, chapter = info.chapter,
    phase = model.mode, done_chapters = store.done_chapters or {},
    agent = (store.agent ~= "none") and store.agent or nil,
  }
  local s = model.step
  if model.mode == "step" and s then
    c.step = { id = s.id, title = s.title, app = s.app, cli = s.cli, why = s.why, hint = s.hint,
      learn = s.learn, habit = s.habit, setup = s.setup,
      index = (model.steps_done or 0) + 1, total = model.steps_total,
      hint_shown = model.hint ~= nil and model.hint ~= false }
  end
  if model.mode == "gate" then c.gate = { title = model.title, reason = model.reason } end
  if (model.mode == "quiz" or model.mode == "feedback") and model.item then
    c.question = { prompt = model.item.prompt, n = model.n, total = model.total }
  end
  -- Shortcuts as the learner has them (lib/keys.lua), as on their screen.
  local L = keys.localize
  if c.step then for _, k in ipairs({ "title", "app", "why", "hint", "learn", "habit", "setup" }) do c.step[k] = L(c.step[k]) end end
  if c.question then c.question.prompt = L(c.question.prompt) end
  return c
end

function context.write(path, tbl)
  local f = io.open(path .. ".tmp", "wb")
  if not f then return false end
  f:write(rex.json.encode(tbl, { indent = true })); f:close()
  return os.rename(path .. ".tmp", path)
end

return context

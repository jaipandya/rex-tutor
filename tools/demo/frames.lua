-- Walks a real chapter through the real driver against the in-memory Rex (tests/fake_rex.lua) and
-- writes every tutor screen to tools/demo/build/<chapter>.json, for the README's demo GIFs.
-- Nothing touches your server or your files. Usage: rex do tools/demo/frames.lua [chapter=01-panes]
local here = debug.getinfo(1, "S").source:gsub("^@", "")
local root = here:match("^(.*)/tools/demo/[^/]*$") or "."
package.path = root .. "/?.lua;" .. package.path
rex.root = rex.root or root

local fake = require("tests.fake_rex")
local driver = require("lib.driver")
local store_mod = require("lib.store")
local render = require("lib.render")
local golden = require("tests.golden")
local index = require("chapters.index")

local id = rex.args.chapter or "01-panes"
local W, H = rex.args.width or 48, rex.args.height or 30
local chapters = index.load()
local ch; for _, c in ipairs(chapters) do if c.id == id then ch = c end end
assert(ch, "no chapter " .. id)

local f = fake.new()
local s = store_mod.default(); s.chapter = id
local d = driver.new({ io = f, store = s, chapters = chapters, save = function() end, now = function() return 0 end })
d:start()

local frames = {}
-- focused: whether the tutor has the keyboard (the intro and questions) or your pane does (steps).
local function shot(tag, focused)
  local m = {}; for k, v in pairs(d:model()) do m[k] = v end
  m.focused = focused
  frames[#frames + 1] = { tag = tag, mode = m.mode, step = m.step and m.step.id, ansi = render.screen(m, W, H) }
end
local ev = { type = "session_view_changed" }
local function poke() d:event(d.ids.lab, "client:cli", ev) end

shot("intro", true)
d:key("enter")
local acts = golden[id] or {}
for _ = 1, 60 do
  local m = d:model()
  if m.mode ~= "step" then break end
  local step = m.step
  -- After a step, its "✓ Done" card sits on top of the next one; the learner just carries on.
  shot((m.done and "done+" or "step:") .. step.id, false)
  local act = acts[step.id]
  if act then act(f, d.ids.lab, d.fx); poke() end
  if d:model().step == step then d:key("enter") end
  if d:model().step == step then d:key("enter") end
end
-- The questions: answer the second one wrong, to show both kinds of feedback.
local asked = 0
for _ = 1, 60 do
  local m = d:model()
  local mode = m.mode
  if mode == "quiz" then
    local it = m.item
    if it.format ~= "recall" and it.format ~= "do" or it.correct then
      asked = asked + 1
      shot("quiz", true)
      local pick = it.correct
      if asked == 2 then pick = (it.correct % #it.choices) + 1 end
      d:key(string.char(96 + pick))
    else
      shot("quiz:typed", true); d:key("enter") -- ⏎ with nothing typed shows choices
    end
  elseif mode == "feedback" or mode == "celebrate" or mode == "quiz_intro" then shot(mode, true); d:key("enter")
  else shot(mode or "?", true); break end
end
d:key("m"); shot("menu", true)

-- file=PATH writes the frames somewhere else (tools/site/export.lua uses it); by default they go to tools/demo/build.
local path = rex.args.file or (root .. "/tools/demo/build/" .. id .. ".json")
rex.exec({ "mkdir", "-p", (path:match("^(.*)/[^/]*$")) or "." })
local out = assert(io.open(path, "wb"))
out:write(rex.json.encode({ chapter = id, width = W, height = H, frames = frames })); out:close()
local tags = {}; for _, fr in ipairs(frames) do tags[#tags + 1] = fr.tag end
print(#frames .. " frames: " .. table.concat(tags, ", "))

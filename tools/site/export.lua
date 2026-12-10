-- Exports what the Rex Tutor page on vimninja.com shows, from the tutor itself, so the page can't drift from the
-- course: the chapters (part, title, minutes, step titles, question count) as course.json, and the first chapter's
-- real tutor screens as panes-frames.json (the same walk as the README's GIFs, tools/demo/frames.lua).
-- Nothing touches your server. Usage: rex do tools/site/export.lua out=../vimninja-v2/src/content/rex-tutor
local here = debug.getinfo(1, "S").source:gsub("^@", "")
local root = here:match("^(.*)/tools/site/[^/]*$") or "."
package.path = root .. "/?.lua;" .. package.path
rex.root = rex.root or root

local out = assert(rex.args.out, "out=DIR is required")
local index = require("chapters.index")
local driver = require("lib.driver")

local chapters = {}
for _, c in ipairs(index.load()) do
  local steps = {}
  for _, s in ipairs(c.steps or {}) do steps[#steps + 1] = { id = s.id, title = s.title } end
  -- a recap has no steps of its own: questions from its part, then one build from memory (its boss goal)
  if #steps == 0 and c.boss and c.boss.goal then steps[1] = { id = "build", title = c.boss.goal } end
  chapters[#chapters + 1] = {
    id = c.id, tier = c.tier, part = driver.TIER_NAMES[c.tier] or ("Part " .. c.tier), title = c.title,
    minutes = c.minutes, recap = c.tier_end ~= nil, steps = steps, questions = #(c.quiz or {}),
  }
end
rex.exec({ "mkdir", "-p", out })
local f = assert(io.open(out .. "/course.json", "wb"))
f:write(rex.json.encode({ chapters = chapters })); f:close()
print(#chapters .. " chapters → " .. out .. "/course.json")

-- the first chapter's screens, through the README's own walk
rex.args.chapter, rex.args.height, rex.args.file = "01-panes", 26, out .. "/panes-frames.json"
dofile(root .. "/tools/demo/frames.lua")

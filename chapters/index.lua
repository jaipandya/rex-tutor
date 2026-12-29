-- The ordered list of chapters. Each id is a module under chapters/.
local index = {}

index.IDS = { "express", "01-panes", "02-tabs", "03-palette", "03b-copy", "tier1-boss",
  "04-sessions", "05-running", "06-floating", "tier2-boss",
  "07-server", "08-everywhere", "09-agents", "tier3-boss",
  "10-script", "11-actions", "12-events", "13-blocks", "tier4-boss" }

function index.load()
  local out = {}
  for _, id in ipairs(index.IDS) do out[#out + 1] = require("chapters." .. id) end
  return out
end

return index

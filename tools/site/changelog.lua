-- CHANGELOG.md as a table: { { version, date, changes = { "..." } } }, newest first.
local changelog = {}

function changelog.parse(text)
  local out, cur = {}, nil
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local version, date = line:match("^## (%S+) %((%S+)%)")
    if version then
      cur = { version = version, date = date, changes = {} }; out[#out + 1] = cur
    elseif cur and line:match("^%- ") then
      cur.changes[#cur.changes + 1] = line:sub(3)
    elseif cur and line:match("^  %S") and #cur.changes > 0 then
      cur.changes[#cur.changes] = cur.changes[#cur.changes] .. " " .. line:match("^%s*(.*)$")
    end
  end
  return out
end

return changelog

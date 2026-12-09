-- A tiny one-chapter course for live smoke tests of the coach.
local layout = require("lib.layout")
local check = {}

local function lab_win(ctx)
  for _, w in ipairs(ctx.view.windows) do if layout.rects(w)[ctx.lab.A] then return w end end
end

local chapter = {
  id = "smoke", tier = 1, title = "Smoke test", minutes = 1, intro = { "Smoke test chapter." },
  fixture = { { name = "A", kind = "window", window_label = "Smoke", label = "A" } },
  steps = {
    { id = "split", kind = "split_right", title = "Split pane A", app = "⌘D", cli = "rex split", why = "w", xp = 20, hint = "Split it.",
      pass = function(ctx) local w = lab_win(ctx); local n = 0; for _ in pairs(w and layout.rects(w) or {}) do n = n + 1 end; return n >= 2 end },
    { id = "confirm", kind = "confirm", title = "Press enter", app = "⏎", why = "w", xp = 10, hint = "h", self_report = true },
  },
  quiz = {},
}

return { load = function() return { chapter } end }

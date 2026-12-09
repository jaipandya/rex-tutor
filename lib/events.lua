-- Turns the raw `rex.on` firehose into one "burst" per session per debounce window.
-- Events from sessions the coach doesn't care about are dropped before anything is scheduled,
-- so a busy machine costs almost nothing. A burst keeps every event type it saw, every owner
-- change, the first acting client, and its most important event as `primary`.
local events = {}

events.PRIORITY = { session_destroyed = 7, block_owner_changed = 6, block_created = 5, window_created = 4,
  block_closed = 3, window_closed = 3, session_view_changed = 2, active_window_changed = 1 }

-- Server events carry no session (or name one the coach doesn't watch): an app connecting, a
-- session made or ended elsewhere, the config reloaded. They're forwarded one by one, straight
-- away, and only when the current step asks for that event (d:wants_server); the rest are dropped
-- before anything is fetched.
events.SERVER = { client_joined = true, client_left = true, session_created = true, session_destroyed = true,
  keymap_changed = true }

function events.new(d, schedule, dispatch, delay, dispatch_server)
  local pending = {}
  return function(name, ctx, ev)
    local p = ev and ev.payload or {}
    local sid = ctx.session_id or p.session_id or (ev and ev.session_id)
    if events.SERVER[name] and not (sid and d:wants(sid)) then
      if dispatch_server and d.wants_server and d:wants_server(name, ev) then dispatch_server(name, ev) end
      return
    end
    if not sid or not d:wants(sid) then return end
    local b = pending[sid]
    if not b then
      b = { types = {}, owners = {}, rank = -1 }
      pending[sid] = b
      schedule(delay or 0.15, function()
        pending[sid] = nil
        dispatch(sid, b)
      end)
    end
    b.types[name] = true
    local rank = events.PRIORITY[name] or 0
    if rank > b.rank then
      b.rank = rank
      b.primary = ev or {}
      b.primary.type = name
    end
    if not b.client and ctx.client_id then b.client = ctx.client_id end
    if name == "block_owner_changed" then
      b.owners[#b.owners + 1] = { block_id = p.block_id or ev.block_id, owner = p.owner or ev.owner, reason = p.reason or ev.reason }
    end
  end
end

return events

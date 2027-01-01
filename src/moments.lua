-- A banner for a new level and other special moments. It lies for a few seconds over the top of a window.
StickMUD.moments = StickMUD.moments or {}

local moments = StickMUD.moments
local boards, bus = StickMUD.boards, StickMUD.bus
local kinds, seconds, atMost = StickMUD.momentData.kinds, StickMUD.momentData.seconds, StickMUD.momentData.atMost

moments.waiting = {}

-- The first window on screen of those that are large enough. What is sent before its page has started is lost.
local function place()
  boards.follow()
  for _, name in ipairs({ "panels", "panels2", "chat" }) do
    local board = boards.all[name]
    if board and board.shown and board.ready then
      return board
    end
  end
end

local function follow()
  if moments.timer then
    killTimer(moments.timer)
  end
  local before = moments.board
  moments.now = table.remove(moments.waiting, 1)
  moments.timer = moments.now and tempTimer(seconds, follow)
  moments.board = moments.now and place()
  -- The second window may be gone since.
  if before and before ~= moments.board and boards.all[before.name] == before then
    boards.send(before, { t = "moment" })
  end
  if not moments.now then
    return
  end
  local text, icon = kinds[moments.now][1], kinds[moments.now][2]
  if moments.board then
    -- Without MudForge's own way to say it, the page lets the screen reader read it.
    boards.send(moments.board, { t = "moment", text = text, icon = icon, speak = not announce or nil })
  end
  if announce then
    announce(text)
  end
end

-- A fight can end many at once: what already waits is not added again.
local function happened(event)
  if not kinds[event] or table.contains(moments.waiting, event) or #moments.waiting >= atMost then
    return
  end
  moments.waiting[#moments.waiting + 1] = event
  if not moments.now then
    follow()
  end
end

-- The player clicked the banner.
function moments.close()
  if moments.now then
    follow()
  end
end

function moments.start()
  bus.on("moment", "moments", happened)
end

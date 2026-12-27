StickMUD.vitals = StickMUD.vitals or {}

local vitals = StickMUD.vitals
local boards, bus, parts, state, timers = StickMUD.boards, StickMUD.bus, StickMUD.parts,
  StickMUD.state, StickMUD.timers

local gauges = {
  { word = "Health", now = "hp", max = "maxhp", color = "fire" },
  { word = "Spell", now = "sp", max = "maxsp", color = "water" },
  { word = "Fatigue", now = "fp", max = "maxfp", color = "earth" },
}
local kindWords = {
  affliction = "affliction", buff = "blessing", defense = "defense", ability = "ability in use",
  cooldown = "ready again soon",
}

local board = { name = "vitals", kind = "vitals" }

local function timeLeft(effect)
  local left = effect.ends and effect.ends - timers.now()
  return left and left > 0 and timers.text(left) or nil
end

local function tick()
  local values = {}
  for _, effect in ipairs(state.effects) do
    if effect.ends then
      values[effect.id] = timeLeft(effect) or ""
    end
  end
  boards.send(board, { t = "values", values = values })
end

function board.draw()
  local now = state.vitals
  if not (state.connected and now.hp) then
    timers.stop("vitals")
    boards.send(board, { t = "vitals", note = state.standing() })
    return
  end
  local bars, chips, timed = {}, {}, false
  for _, gauge in ipairs(gauges) do
    local value, max = now[gauge.now] or 0, now[gauge.max] or 0
    bars[#bars + 1] = { word = gauge.word, color = gauge.color, part = max > 0 and value / max or 0,
      text = string.format("%d / %d", value, max) }
  end
  local enemy = now.enemy
  if enemy then
    bars[#bars + 1] = { word = enemy.name, color = "spirit", part = enemy.percent and enemy.percent / 100 or nil,
      text = enemy.phrase or "", enemy = true }
  end
  for _, effect in ipairs(state.effects) do
    local about = effect.desc or effect.cure
    chips[#chips + 1] = { key = effect.id, text = effect.name, right = timeLeft(effect), what = effect.kind,
      tip = effect.name .. ", " .. (kindWords[effect.kind] or effect.kind) .. (about and ". " .. about or "") }
    timed = timed or effect.ends ~= nil
  end
  if timed then
    timers.every("vitals", tick)
  else
    timers.stop("vitals")
  end
  boards.send(board, { t = "vitals", bars = bars, chips = chips, name = state.status.name,
    portrait = parts.portraitPath(state.status.race, state.status.gender) })
end

-- What comes in one message leads to one drawing.
local function later()
  vitals.timer = vitals.timer or tempTimer(0, function()
    vitals.timer = nil
    board.draw()
  end)
end

function vitals.start()
  local size = getWindowSize()
  boards.open(board, "StickMUD vitals", { x = 20, y = math.max(size.height - 170, 0), w = math.min(size.width - 40, 820),
    h = 72, least = 44, appearance = { showTitleBar = false, autoHideSettingsCog = true } })
  for _, topic in ipairs({ "connected", "vitals", "enemy", "status", "effects" }) do
    bus.on(topic, "vitals", later)
  end
end

local boards, panels, parts, state, timers = StickMUD.boards, StickMUD.panels, StickMUD.parts, StickMUD.state,
  StickMUD.timers

local stats = { { "str", "Str" }, { "dex", "Dex" }, { "con", "Con" }, { "int", "Int" } }
-- In the order one wears them, from the head down.
local slots = {
  { "helmet", "Helmet" }, { "mask", "Mask" }, { "amulet", "Amulet" }, { "necklace", "Necklace" },
  { "shoulders", "Shoulders" }, { "cloak", "Cloak" }, { "armour", "Armor" }, { "bracers", "Bracers" },
  { "gloves", "Gloves" }, { "ring", "Ring" }, { "ring2", "Second ring" }, { "shield", "Shield" },
  { "belt", "Belt" }, { "girdle", "Girdle" }, { "leggings", "Leggings" }, { "boots", "Boots" },
}
local wornWords = { Yes = "worn", No = "none", Damaged = "damaged" }
-- "title" with a text after it is for lords of the sixth rank, and level 30 is the first.
local titleLevel, highest = 35, 300
-- The character's clan and kingdom seldom change, and the game says nothing when they do.
local askEvery = 300

local panel = { id = "character", title = "Character", icon = "character",
  topics = { "status", "stats", "vitals", "player", "guild" } }

-- 1202 as "1,202".
local function grouped(number)
  local text = string.format("%.0f", number)
  return (text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- The experience at which a level begins, by the game's table. It rises by a fortieth a level at the end.
local function begins(level)
  if level < 200 then
    local n = level - 1
    return 1.2 * n ^ 5 + 1.2 * n ^ 4 + 1200 * n
  end
  return begins(199) * 1.025 ^ (level - 199)
end

-- What the bar says, how full it is, and what its tooltip says.
local function progress(status)
  local level, left = status.level, status.nl or state.vitals.nl
  if not (level and left) then
    return
  elseif level >= highest then
    return string.format("Level %d, the highest", level)
  elseif left <= 0 then
    -- For some levels the game also asks for quest points, and does not say how many.
    return "Enough experience for level " .. level + 1, 1
  end
  local togo, goal = grouped(left) .. " experience", begins(level + 1)
  -- The game may get another table one day.
  local known = status.xp and status.nl and math.abs(status.xp + status.nl - goal) <= math.max(goal * 1e-6, 2)
  if not known then
    return togo .. " to level " .. level + 1
  end
  local part = math.max(1 - left / (goal - begins(level)), 0)
  return string.format("%d%% to level %d", math.floor(part * 100), level + 1), part, togo .. " to go"
end

local function press(words)
  return boards.call(panel, function() StickMUD.typing.press(words, true) end)
end

local function timeLeft()
  local ends = state.status.incentive and state.status.incentive.ends
  local left = ends and ends - timers.now() or 0
  return left > 0 and timers.text(left) or nil
end

local function timeSince()
  return state.signedIn and timers.text(math.floor(timers.now() - state.signedIn)) or nil
end

local function tick()
  panels.values(panel, { left = timeLeft() or "", since = timeSince() or "" })
end

local function addFacts(blocks, status)
  local details = state.details[state.lower(status.name)] or {}
  local clan, kingdom = details.clanName or details.clan, table.concat(details.kingdoms or {}, ", ")
  local function add(word, text, tip, call)
    blocks[#blocks + 1] = { kind = "fact", word = word, text = text, tip = tip, call = call }
  end
  if status.title then
    local may = (status.level or 0) >= titleLevel
    add("Title", status.title, may and "Write a new title" or nil,
      may and boards.call(panel, function() StickMUD.typing.lead("title") end) or nil)
  end
  if status.align then
    add("Alignment", status.align)
  end
  if clan then
    add("Clan", clan .. (details.clanLeader and ", leader" or ""))
  end
  if kingdom ~= "" then
    add("Kingdom", kingdom .. (details.nobleTitle and ", " .. details.nobleTitle or ""))
  end
  if status.qp then
    add("Quest points", grouped(status.qp), "List your quests", press("quests"))
  end
end

local function addIncentive(blocks, incentive)
  if not incentive then
    return
  end
  blocks[#blocks + 1] = { kind = "heading", text = "Daily incentive" }
  if not incentive.active then
    blocks[#blocks + 1] = { kind = "words", text = "Not begun yet" }
    return
  end
  local function step(word, what)
    local part = what.complete and 100 or what.progress or 0
    blocks[#blocks + 1] = { kind = "gauge", word = word, part = part / 100, color = "or",
      text = what.complete and "done" or string.format("%d%%", part) }
  end
  step("Reward", incentive.base)
  for i, milestone in ipairs(incentive.milestones) do
    step("Milestone " .. i, milestone)
  end
  if timeLeft() then
    blocks[#blocks + 1] = { kind = "fact", key = "left", word = "Time left", text = timeLeft() }
  end
end

local function addStats(blocks)
  local cells = {}
  for _, stat in ipairs(stats) do
    local now, max = state.stats[stat[1]].now, state.stats[stat[1]].max
    if now then
      cells[#cells + 1] = { word = stat[2], text = max and now .. "/" .. max or tostring(now),
        mark = max and (now < max and "low" or now > max and "raised") or nil }
    end
  end
  if cells[1] then
    blocks[#blocks + 1] = { kind = "stats", cells = cells }
  end
end

-- The guild's level, and what the guild itself gives. A game that does not tell of it shows no section.
local function addGuild(blocks, guild)
  if not guild then
    return
  end
  blocks[#blocks + 1] = { kind = "heading", text = "Guild", tip = "See more about it", call = press("score guild") }
  if guild.level then
    local percent = guild.percent and string.format("%.2f%%", guild.percent)
    blocks[#blocks + 1] = { kind = "gauge", word = "Guild level " .. guild.level, text = percent or "", color = "or",
      part = percent and guild.percent / 100, tip = percent and percent .. " to guild level " .. guild.level + 1 }
  end
  if guild.rank then
    blocks[#blocks + 1] = { kind = "fact", word = "Rank", text = guild.rank }
  end
  if guild.post then
    blocks[#blocks + 1] = { kind = "fact", word = "Post", text = guild.post }
  end
  for _, power in ipairs(guild.powers) do
    local name = power.note and power.name .. " (" .. power.note .. ")" or power.name
    if power.share then
      blocks[#blocks + 1] = { kind = "gauge", word = name, text = power.value, part = power.share, color = "or",
        tip = string.format("%s: %s, step %d of %d", name, power.value, power.step, power.steps)
          .. (power.percent and string.format(", %d%% to the next", power.percent) or "") }
    else
      blocks[#blocks + 1] = { kind = "fact", word = name, text = power.value }
    end
  end
end

local function addEquipment(blocks, status)
  local tiles = {}
  for _, slot in ipairs(slots) do
    local worn = status.equipment[slot[1]]
    if worn then
      tiles[#tiles + 1] = { icon = slot[1], tip = slot[2] .. ": " .. wornWords[worn], has = worn ~= "No",
        damaged = worn == "Damaged" }
    end
  end
  if tiles[1] then
    blocks[#blocks + 1] = { kind = "heading", text = "Equipment", tip = "See what you wear and wield",
      call = press("equipment") }
    blocks[#blocks + 1] = { kind = "tiles", tiles = tiles }
  end
end

function panel:build()
end

function panel:draw()
  local now, name = timers.now(), state.status.name
  if name and state.connected and (self.askedFor ~= name or now - self.askedAt >= askEvery) then
    self.askedFor, self.askedAt = name, now
    state.player(name)
  end
  if name then
    timers.every("panel.character", tick)
  else
    timers.stop("panel.character")
  end
end

function panel:view()
  local status, blocks = state.status, {}
  if not status.name then
    return { kind = "blocks", blocks = { { kind = "words", text = "Who you are shows here." } } }
  end
  blocks[1] = { kind = "person", name = status.name, portrait = parts.portraitPath(status.race, status.gender),
    text = status.level and status.race
      and string.format("Level %d %s %s", status.level, status.race, status.guild or "adventurer") or nil }
  local words, part, tip = progress(status)
  if words then
    blocks[#blocks + 1] = { kind = "gauge", word = words, part = part, color = "or", tip = tip }
  end
  addStats(blocks)
  addFacts(blocks, status)
  addGuild(blocks, state.guild)
  if status.conditions[1] then
    local chips = {}
    for _, condition in ipairs(status.conditions) do
      chips[#chips + 1] = { icon = condition.id, text = condition.word }
    end
    blocks[#blocks + 1] = { kind = "heading", text = "Conditions", tip = "See more about them", call = press("conditions") }
    blocks[#blocks + 1] = { kind = "chips", chips = chips }
  end
  addEquipment(blocks, status)
  addIncentive(blocks, status.incentive)
  if status.rooms or timeSince() then
    blocks[#blocks + 1] = { kind = "heading", text = "This session", tip = "See more about it",
      call = press("session status") }
    if status.rooms then
      blocks[#blocks + 1] = { kind = "fact", word = "Rooms walked", text = grouped(status.rooms) }
    end
    if timeSince() then
      blocks[#blocks + 1] = { kind = "fact", key = "since", word = "Signed in", text = timeSince() }
    end
  end
  return { kind = "blocks", blocks = blocks }
end

-- A new connection has none of the answers, so they are asked for again.
StickMUD.bus.on("connected", "character page", function()
  if not state.connected then
    panel.askedFor = nil
  end
end)

panels.register(panel)

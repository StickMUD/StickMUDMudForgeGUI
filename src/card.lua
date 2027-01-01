-- The card of a player. It opens in the window where the name was clicked.
StickMUD.card = StickMUD.card or {}

local card = StickMUD.card
local boards, bus, looks, parts, state = StickMUD.boards, StickMUD.bus, StickMUD.looks, StickMUD.parts, StickMUD.state
local lower, capital = state.lower, state.capital

-- The game takes 20,480 bytes in a line. Nobody reads that much in one go.
local longestTell = 1000
-- After "tell" these words are orders of the command itself, so whoever is called so gets no tell from it.
local tellWords = { last = true, lock = true, conv = true }
-- The gods that the game's help has a page about.
local godPages = { boccob = true, caine = true, ellayrin = true, seth = true }

-- Whether a name can be a player's: the game's login takes 2 to 11 letters from a to z.
function card.takes(name)
  local key = lower(name)
  return key:find("^[a-z]+$") ~= nil and #key >= 2 and #key <= 11
end

-- Whether a player's flair moves. The page holds it still for whoever has told the system so.
function card.moves(flair)
  return flair.movement == "on"
end

local function listed(key)
  for _, player in ipairs(state.players) do
    if lower(player.name) == key then
      return player
    end
  end
end

-- The player as the list has them, or an answer about somebody it does not have yet. The list goes by a record of its
-- own for level, race and guild, so for these an answer is right.
local function present(key)
  local row, told = listed(key), state.details[key]
  if told and told.missing then
    return nil
  elseif not (row and told) then
    return row or told
  end
  return { gender = row.gender, staff = row.staff, away = row.away, pk = row.pk, level = told.level, race = told.race,
    guild = told.guild, id = told.id, heart = told.heart, line = told.line, words = told.words, tag = told.tag,
    flair = told.flair }
end

function card.described(player)
  local words = {}
  if player.level then
    words[1] = "Level " .. player.level
  end
  if player.race then
    words[#words + 1] = player.race
  end
  words[#words + 1] = player.guild or "adventurer"
  return table.concat(words, " ")
end

-- What the player is, or why there is nothing to tell.
local function who(player)
  local key, name = card.key, card.name
  if player then
    return card.described(player)
  elseif not card.takes(name) then
    return "This is not the name of a player."
  elseif key == "guest" then
    return "The game tells nothing about guests."
  elseif state.met[key] then
    return name .. " is not here any more."
  elseif state.asked[key] and not state.details[key] then
    return state.waiting(key) and "Asking the game about " .. name .. "."
      or "The game has not answered about " .. name .. "."
  end
  return state.notSignedIn() or "No player called " .. name .. " is signed in."
end

-- Rankings at sea come as the first three, those in skills as the first five.
local function ranks(details)
  local words = {}
  for _, one in ipairs(details.rankings) do
    if one.rank <= 5 then
      words[#words + 1] = parts.nth(one.rank) .. " in " .. one.skill
    end
  end
  for _, one in ipairs(details.sailing) do
    if one.rank and one.rank <= 5 then
      words[#words + 1] = parts.nth(one.rank) .. " in sailing " .. one.route
    end
  end
  return words
end

-- "a, b and c".
local function together(names)
  if #names < 2 then
    return names[1]
  end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- What the player has earned, each an icon with its words, or nil. The rows below the icons say the same and more.
local function honors(details)
  local made = {}
  local function add(icon, tip)
    if tip then
      made[#made + 1] = { icon = icon, tip = tip }
    end
  end
  local ranked, clan = ranks(details), details.clanName or details.clan
  add("noble", details.nobleTitle and details.kingdoms[1]
    and details.nobleTitle .. " of " .. together(details.kingdoms) or details.nobleTitle)
  add("clan_leader", details.clanLeader and clan and "Leads " .. clan)
  add("ranking", ranked[1] and table.concat(ranked, ", "))
  add("god", details.deity and "Follows " .. capital(details.deity))
  return made[1] and made or nil
end

local function facts(details)
  local rows = {}
  local function add(word, text, command, tip)
    rows[#rows + 1] = { word = word, text = text, tip = command and tip or nil,
      call = command and boards.call(card, function() StickMUD.typing.press(command, true) end) or nil }
  end
  local kingdoms, title = details.kingdoms, details.nobleTitle
  for _, kingdom in ipairs(kingdoms) do
    add("Kingdom", kingdom .. (#kingdoms == 1 and title and ", " .. lower(title) or ""),
      kingdom:find("^[A-Za-z-]+$") and "kingdoms " .. kingdom or nil, "See who holds " .. kingdom)
  end
  if title and #kingdoms ~= 1 then
    add("Title", title)
  end
  if details.clanName or details.clan then
    local id = details.clan or ""
    add("Clan", (details.clanName or id) .. (details.clanLeader and ", leader" or ""),
      id:find("^[a-z_]+$") and "clan members " .. id or nil, "See its members")
  end
  for _, one in ipairs(details.rankings) do
    add("Ranked", parts.nth(one.rank) .. " in " .. one.skill,
      one.skill:find("^[a-z0-9 ]+$") and "best " .. one.skill or nil, "See the best in " .. one.skill)
  end
  for _, one in ipairs(details.sailing) do
    add("Sailing", (one.rank and parts.nth(one.rank) .. ", " or "") .. one.route,
      one.num and string.format("shiptop %d", one.num) or nil, "See the fastest on this route")
  end
  if details.deity then
    add("Follows", capital(details.deity), godPages[lower(details.deity)] and "help " .. lower(details.deity) or nil,
      "Read about " .. capital(details.deity))
  end
  if details.alignment then
    add("Alignment", details.alignment)
  end
  if details.age then
    add("Age", details.age)
  end
  return rows
end

-- What finding this player takes in spell points, or nil when the game would say that it cannot find them.
local function price(player)
  local own, level = state.status.level, player.level
  local mine = listed(lower(state.status.name or ""))
  if not (own and level) or player.race == "deep gnome" then
    return nil
  elseif mine and mine.staff then
    return 0
  elseif player.staff or own < 55 and (own >= 30 and level > own or own < 30 and level + 10 > own) then
    return nil
  end
  return own < 100 and math.max(level - own, 0) or 0
end

local function isIn(list, key)
  for _, one in ipairs(list) do
    if lower(one.name) == key then
      return true
    end
  end
  return false
end

local function actions(player, own)
  local made, key = {}, card.key
  local function add(text, tip, command, press)
    made[#made + 1] = { text = text, tip = tip,
      call = boards.call(card, press or function() StickMUD.typing.press(command, true) end) }
  end
  if not (player and card.takes(key)) then
    return made
  end
  if not own then
    local cost = price(player)
    if cost then
      add(cost > 0 and string.format("Find (%d sp)", cost) or "Find", "See where " .. card.name .. " is", "where " .. key)
    end
    -- Somebody can be invited only from the same room.
    if isIn(state.people, key) and not isIn(state.party and state.party.members or {}, key) then
      add("Invite", "Ask " .. card.name .. " to join your party", "party invite " .. key)
    end
  elseif looks.active() then
    add("Your flair", "Choose how others see you", nil, function()
      card.close()
      StickMUD.panels.open("flair")
    end)
  end
  add("More", "See all that the game tells about " .. card.name, "finger " .. key)
  return made
end

-- The look at the top of a card, or without a player only the name.
function card.top(name, player)
  player = player or {}
  local flair = player.flair or {}
  return { name = name, tag = player.tag, words = player.words, away = player.away or nil, pk = player.pk or nil,
    staff = player.staff or nil, heart = player.heart or nil, line = player.line or nil,
    portrait = parts.portraitPath(player.race, player.gender), finery = parts.finery(flair),
    band = flair.card or "gold", color = flair.name and parts.nameToken(flair.name) or nil }
end

local function draw()
  if not card.key then
    return
  end
  local player, details = present(card.key), state.details[card.key]
  local own = card.key == lower(state.status.name or "")
  local id = card.board.shown and player and player.id or nil
  if id ~= card.id then
    card.id = id
    looks.show("card", { id }, 60)
  end
  if not card.board.shown then
    return
  end
  card.oldCalls, card.calls = card.calls, {}
  local made = card.top(card.name, player)
  made.who, made.actions = who(player), actions(player, own)
  local told = details and not details.missing
  made.honors = told and honors(details) or nil
  made.facts = told and facts(details) or {}
  made.tell = player ~= nil and not own and card.takes(card.key) and not tellWords[card.key] or nil
  boards.send(card.board, { t = "card", card = made })
end

-- The window has been hidden or is back.
function card.follow(board)
  if card.board == board then
    draw()
  end
end

function card.open(name)
  card.close()
  card.name, card.key, card.board = capital(name), lower(name), boards.current or boards.all.panels
  if card.takes(name) and card.key ~= "guest" then
    state.player(name)
  end
  draw()
end

function card.close()
  if card.key then
    boards.send(card.board, { t = "card" })
    card.key, card.id = nil, nil
    looks.show("card")
  end
end

function card.tell(text)
  local words = text:gsub("%c+", " "):match("^ *(.-) *$")
  if card.key and card.takes(card.key) and not tellWords[card.key] and words ~= "" and #words <= longestTell then
    StickMUD.typing.press("tell " .. card.key .. " " .. words, true)
  end
end

function card.start()
  bus.on("player", "card", function(name)
    if name == card.key then
      draw()
    end
  end)
  -- "tiers" says, too, that the service has been turned on or off.
  for _, topic in ipairs({ "players", "people", "party", "tiers" }) do
    bus.on(topic, "card", draw)
  end
  bus.on("connected", "card", function()
    if not state.connected then
      card.close()
    end
  end)
end

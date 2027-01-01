StickMUD.chat = StickMUD.chat or {}

local chat = StickMUD.chat
local boards, bus, settings, state, typing = StickMUD.boards, StickMUD.bus, StickMUD.settings, StickMUD.state,
  StickMUD.typing
local color, display = StickMUD.color, StickMUD.display

-- How many lines a tab shows at most, and how long the game takes replies to a line.
local most, replyTime = 200, 3600

local tabs = {
  { id = "all", title = "All", empty = "Nobody has said anything yet. What people say to you and on your channels shows"
    .. " here." },
  { id = "guild", title = "Guild", empty = "What your guild says on its channel shows here." },
  { id = "clan", title = "Clan", empty = "What your clan says on its channel shows here." },
  { id = "tells", title = "Tells", empty = "What others tell you, and what you tell them, shows here." },
  { id = "local", title = "Local", empty = "What people say in the room with you shows here." },
  { id = "party", title = "Party", empty = "What your party says shows here." },
}

local tints = { guild = "spirit", clan = "earth", party = "earth", tells = "water", ["local"] = "ink" }

-- The ink of the page by day and by night, and of its two grounds the one that is harder to read on. By night
-- that is the one of a line under the pointer.
chat.papers = { day = { ink = "#191a1d", field = "#e7e9e6" }, night = { ink = "#e9e7e0", field = "#1b1f26" } }

local board = { name = "chat", kind = "chat", made = {} }
local unread, lines, serial = {}, {}, 0

local function exists(id)
  if id == "guild" then
    return state.status.guild ~= nil
  elseif id == "party" then
    return state.party ~= nil
  end
  return state.chat[id] ~= nil
end

-- The player's choice stays saved while its tab is not there.
local function front()
  local chosen = settings.get("chatTab")
  return exists(chosen) and chosen or "all"
end

-- ---- What a line says -------------------------------------------------------------------------------------------

-- How a game that sends no tag begins a line on each channel, up to the talker or what follows.
local leads = {
  "^/%*.-%*/", "^[%[{<][^%]}>]*[%]}>]:?", "^@[^ ]-@", "^@%a+%-", "^Ninja >>", "^Ninja <K>", "^Fighter Officer <%+%+>",
  "^Fighter ==", "^%+<[%a ]+>%+", "^%+%a+%+", "^%*=%a+=%*", "^%(tell%)",
}
-- What still belongs to the lead after the name, as in "[Newbie Tam]" and "Genin Rina > Ninja >>".
local closings = { "^[%]}>%+=%*]+", "^ > Ninja >>", "^ <K>", "^ %[Council%]" }
local noReplies = { broadcast = true, event = true, info = true, kingdom = true, mort = true, Party = true }

local function endOf(patterns, text, from)
  for _, pattern in ipairs(patterns) do
    local _, last = text:sub(from):find(pattern)
    if last then
      return from + last - 1
    end
  end
  return from - 1
end

-- Where the lead of a line ends. A tag with a second part has the talker between the two, also one without a name here.
local function leadEnd(line)
  local tag = line.tag
  if not tag then
    return endOf(leads, line.text, 1)
  end
  return tag.after == "" and #tag.before or select(2, line.text:find(tag.after, #tag.before + 1, true))
end

-- Not every line names its talker apart: the player's emotes, socials and reactions do so in the text, or say "You".
local function isOwn(line)
  local who = line.who
  if not who then
    -- Somebody without a name here spoke, so what follows is what they said.
    if line.tag and line.tag.after ~= "" then
      return false
    end
    local words = line.text:sub(leadEnd(line) + 1):gsub("^:+[%w_+-]+: ", ""):gsub("^[^A-Za-z]+", "")
    if words:find("^You ") then
      return true
    end
    who = words:match("^([A-Za-z]+) ") or ""
  end
  return state.lower(who) == state.chatOwner
end

-- Where the talker's name is in a line, or nil. The game writes the name after the channel's, but not always: some
-- talkers are hidden, and then a name in what is said must not give them away.
local function findName(line)
  local text, tag = line.text, line.tag
  local start, after = tag and #tag.before + 1 or 1, tag and tag.after or ""
  local from = start
  while line.who do
    local first, last = text:find(line.who, from, true)
    if not first then
      return
    end
    local between = text:sub(start, first - 1)
    if (tag or line.tab ~= "party") and between:find("[%w%)]: ") then
      return
    elseif after ~= "" and between:find(after, 1, true) then
      return
    elseif text:sub(last + 1, last + #after) == after
      and not (line.who:find("%a$") and text:sub(last + 1, last + 1):find("%a")) then
      return first, last
    end
    from = last + 1
  end
end

-- How much of a line without a name says where it comes from: "{CHAT}", or "Rowena tells you:".
local function leadOf(line)
  local last = leadEnd(line)
  if last == 0 and line.tab == "tells" then
    last = line.text:find(":", 1, true) or 0
  end
  return last
end

local function closingFrom(line, from)
  if line.tag then
    return from - 1 + #line.tag.after
  elseif line.tab == "tells" then
    return math.max(leadOf(line), from - 1)
  end
  return endOf(closings, line.text, from)
end

local function canTalk(line)
  -- The command mort only calls for help, and takes no words.
  if not line.command or line.channel == "mort" then
    return false
  end
  for _, channel in ipairs(state.channels) do
    if channel.name == line.channel then
      return not channel.caption:find("listen only", 1, true)
    end
  end
  return true
end

-- The command that answers a line, or nil. A game that gives no ids finds the talker's last line by the name. One that
-- sends tags gives ids too, and a line of it without one, such as a social, takes no reply.
local function replyTo(line)
  local target = line.replyId
  if not target and not line.tag and findName(line) and not line.game.givesIds and canTalk(line)
    and not noReplies[line.channel] then
    target = line.who:match("^[A-Za-z]+$")
  end
  if target and line.channel:find("^[@&]?[A-Za-z0-9_-]+$") then
    return "channel " .. line.channel .. " reply " .. target
  end
end

-- The game's colors are made for its own window, so each is brought near enough to the ink to be read on our paper. The
-- page has them for the day and for the night, and takes the one it needs.
local function paintOn(paint)
  local made = {}
  for mode, paper in pairs(chat.papers) do
    made[mode] = { words = color.readable(paint.words, paper.ink, paper.field),
      signs = color.readable(paint.signs, paper.ink, paper.field) }
  end
  return made
end

-- The tag in pieces, as it stands around the name. The game writes a title as a part of the name, and somebody whom it
-- does not name here as "Someone", so what the tag leaves over in front of a name is drawn as one.
local function piecesOf(line, made, pattern)
  local tag = line.tag
  local before, closing = display.pieces(tag.before, pattern), display.pieces(tag.after, pattern)
  local title = made.before:sub(#tag.before + 1, made.who and -1 or -1 - #tag.after)
  if title ~= "" then
    before[#before + 1] = { text = title, title = true }
  end
  if made.who then
    return { before = before, after = closing }
  end
  for _, piece in ipairs(closing) do
    before[#before + 1] = piece
  end
  return { before = before, after = {} }
end

-- Gives a line that is drawn its colors, and says whether they are new. Without any it keeps what it has.
local function paintLine(one)
  local paint = display.tagPaint(one.line)
  local key = paint and table.concat({ tostring(paint.words), tostring(paint.signs), tostring(paint.pattern) }, " ")
  if not key or key == one.key then
    return false
  end
  one.key, one.made.paint, one.made.pieces = key, paintOn(paint), piecesOf(one.line, one.made, paint.pattern)
  return true
end

-- The line as the page draws it: what comes before the name, the name, what still belongs to it, and the rest.
local function shown(line)
  serial = serial + 1
  local id, text = "l" .. serial, line.text
  lines[id] = line
  lines["l" .. serial - 2 * most] = nil
  local first, last = findName(line)
  -- The page makes a link of what comes before the name. A tag that has nothing there has the channel's sign after it.
  local signAfter = first and line.tag and not line.tag.before:find("%S")
  local made = { id = id, tint = tints[line.tab] or "or", reply = replyTo(line) and true or nil,
    talk = canTalk(line) and (signAfter and "after" or "before") or nil,
    time = settings.get("times") and os.date("%H:%M", line.time) or nil }
  if first then
    local closed = closingFrom(line, last + 1)
    made.before, made.who, made.after = text:sub(1, first - 1), line.who, text:sub(last + 1, closed)
    last = closed
  else
    last = leadOf(line)
    made.before = text:sub(1, last)
  end
  made.text = text:sub(last + 1)
  board.made[#board.made + 1] = { line = line, made = made }
  if #board.made > most then
    table.remove(board.made, 1)
  end
  paintLine(board.made[#board.made])
  return made
end

-- ---- The window -------------------------------------------------------------------------------------------------

local function drawTabs()
  local list = {}
  for _, tab in ipairs(tabs) do
    if exists(tab.id) then
      local count = unread[tab.id] or 0
      list[#list + 1] = { id = tab.id, title = tab.title, note = count > 0 and tostring(count) or nil }
    end
  end
  boards.send(board, { t = "tabs", tabs = list, front = front() })
end

-- The game sends what its colors look like only on request, and once in a connection is enough.
local function needColors()
  if state.game.givesSettings then
    state.askDisplay()
  end
end

function board.draw()
  local id, made, empty = front(), {}, nil
  board.made = {}
  local all = state.chat[id]
  for i = math.max(#all - most + 1, 1), #all do
    made[#made + 1] = shown(all[i])
  end
  for _, tab in ipairs(tabs) do
    empty = tab.id == id and tab.empty or empty
  end
  unread[id], board.drawn = nil, id
  drawTabs()
  boards.send(board, { t = "lines", lines = made, fresh = true, empty = empty })
end

local function press(id, what)
  local line = lines[id]
  if not line then
    return
  elseif what == "who" and line.who then
    StickMUD.card.open(line.who)
  elseif what == "talk" and canTalk(line) then
    typing.lead(line.command)
  elseif what == "reply" and StickMUD.timers.now() - line.time >= replyTime then
    echo("No reply: that line is over an hour old.", "#ffaa55")
  elseif what == "reply" and replyTo(line) then
    typing.lead(replyTo(line))
  end
end

function board.hear(event, data)
  if event == "tab" then
    settings.set("chatTab", tostring(data.id))
    board.draw()
  elseif event == "line" then
    press(tostring(data.id), data.what)
  end
end

function chat.start()
  local size = getWindowSize()
  boards.open(board, "StickMUD chat", { x = math.max(size.width - 400, 0), y = 80 + math.max(math.floor(size.height * 0.45),
    260), w = 380, h = math.max(math.floor(size.height * 0.35), 200) })
  bus.on("chat", "chat", function(tab, line)
    needColors()
    if not line then
      unread = {}
      board.draw()
    elseif tab == front() then
      boards.send(board, { t = "lines", lines = { shown(line) }, most = most })
    elseif not isOwn(line) then
      unread[tab] = (unread[tab] or 0) + 1
      drawTabs()
    end
  end)
  bus.on("display", "chat", function()
    needColors()
    -- Only what changes, and where it stands: to draw all lines again would take the player's place in them, and a
    -- screen reader could read them again.
    local changed = {}
    for _, one in ipairs(board.made) do
      if paintLine(one) then
        changed[#changed + 1] = { id = one.made.id, paint = one.made.paint, pieces = one.made.pieces }
      end
    end
    if changed[1] then
      boards.send(board, { t = "paint", lines = changed })
    end
  end)
  -- A tab may come or go with the guild and the party.
  local function changed()
    if front() ~= board.drawn then
      board.draw()
    else
      drawTabs()
    end
  end
  bus.on("status", "chat", changed)
  bus.on("party", "chat", changed)
  bus.on("settings", "chat", function(key)
    if key == "times" then
      board.draw()
    end
  end)
end

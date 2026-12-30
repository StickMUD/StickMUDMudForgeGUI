-- lua5.1 tests/run.lua, after tools/build.py
package.path = "tests/?.lua;" .. package.path
local fixtures, scene, client = require("fixtures"), require("scene"), require("client")
local passed, failed = 0, 0

local function show(value)
  return type(value) == "table" and require("json").encode(value) or tostring(value)
end
local function eq(got, wanted, what)
  if show(got) ~= show(wanted) then
    error(string.format("%s: got %s, wanted %s", what or "value", show(got), show(wanted)), 2)
  end
end
local function test(name, fn)
  local done, problem = xpcall(fn, debug.traceback)
  passed, failed = passed + (done and 1 or 0), failed + (done and 0 or 1)
  if not done then
    print("FAILED " .. name .. "\n  " .. problem)
  end
end
local function quiet(c)
  eq(c.logged, {}, "what was logged")
end
local function find(rows, text)
  for _, row in ipairs(rows) do
    if row.text == text or row.name == text then
      return row
    end
  end
  error("no row " .. text .. " in " .. show(rows), 2)
end
local function count(list, start)
  local found = 0
  for _, one in ipairs(list) do
    found = found + (one:sub(1, #start) == start and 1 or 0)
  end
  return found
end

test("the game is asked for its messages once GMCP is there, on every connection", function()
  local c = client()
  c.load()
  eq(#c.gmcpSent, 0, "sent before a connection")
  c.connect()
  eq(#c.gmcpSent, 0, "sent before GMCP")
  c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  c.receive("Char.Vitals", fixtures["Char.Vitals"])
  eq(count(c.gmcpSent, "Core.Supports.Add ["), 1, "declarations")
  c.disconnect()
  c.connect()
  c.receive("Core.Hello", {})
  eq(count(c.gmcpSent, "Core.Supports.Add ["), 2, "declarations")
  quiet(c)
end)

local bob, rowena = ("b"):rep(32), ("a"):rep(32)
local address = "https://supporters.stickmud.com"

-- A session in a game that uses the supporter service, with the list of players in front.
local function served(options)
  local c = scene.signIn(options)
  c.receive("Char.Look.Info", { id = rowena, url = address })
  c.receive("Game.Players.List", { { name = "bob", id = bob, race = "elf", guild = "mage", level = 88, gender = "male" },
    { name = "rowena", id = rowena, race = "human", guild = "druid", level = 60, gender = "female" } })
  c.say("panels", "tab", { id = "players" })
  return c
end
local function row(c, name)
  return find(c.last("panels", "view", "players").view.rows, name)
end
local dressed = { looks = { [bob] = { marks = { "heart", "line" }, words = "Ask me about ships",
  flair = { card = "fire", name = "gold", banner = "wind", frame = "stars", scene = "earth" } } } }
local function answer(c, body)
  c.http[#c.http].answer(200, type(body) == "string" and body or require("json").encode(body))
  c.advance(0)
end

test("the game hears that the looks come from the supporter service", function()
  local c = scene.signIn()
  eq(count(c.gmcpSent, "Core.Supports.Add ["), 1, "declarations")
  assert(c.gmcpSent[1]:find('"Char.Look 1"', 1, true), c.gmcpSent[1])
  eq(#c.http, 0, "requests before the game names the service")
end)

test("the list of players shows what the service says of them", function()
  local c = served()
  eq(#c.http, 1, "requests")
  local ids = c.http[1].url:match("^https://supporters%.stickmud%.com/looks%?ids=([0-9a-f,]+)$")
  assert(ids and ids:find(bob, 1, true) and ids:find(rowena, 1, true) and #ids == 65, c.http[1].url)
  eq(row(c, "Bob").heart, nil)
  answer(c, dressed)
  eq({ row(c, "Bob").heart, row(c, "Bob").note, row(c, "Bob").color }, { true, "Ask me about ships", "gold" })
  assert(row(c, "Bob").banner:find("banners/wind", 1, true))
  eq({ row(c, "Rowena").heart, row(c, "Rowena").color }, {})
  quiet(c)
end)

test("a card has the heart and the look of the service", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.receive("Game.Players.Info", { name = "bob", id = bob, level = 88, race = "elf", guild = "mage", gender = "male" })
  c.advance(0)
  local card = c.last("panels", "card").card
  eq({ card.heart, card.words, card.band, card.color }, { true, "Ask me about ships", "fire", "gold" })
  assert(card.frame:find("frames/stars.png", 1, true) and card.scene:find("scenes/earth.jpg", 1, true))
  quiet(c)
end)

test("an open card asks again for a look that is a minute old", function()
  local c = served()
  answer(c, dressed)
  c.advance(70)
  eq(#c.http, 1, "requests of the list")
  c.say("panels", "call", { id = row(c, "Bob").call })
  eq(#c.http, 2, "requests with the card")
  answer(c, { looks = { [bob] = { words = "Gone fishing" } } })
  eq({ c.last("panels", "card").card.words, c.last("panels", "card").card.heart }, { "Gone fishing" })
end)

test("nobody is asked about once their list and card are gone", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.say("panels", "tab", { id = "room" })
  c.advance(130)
  assert(c.http[#c.http].url:find("ids=" .. bob .. "$"), "only the card's player: " .. c.http[#c.http].url)
  answer(c, dressed)
  c.say("panels", "closeCard")
  local before = #c.http
  c.advance(1000)
  eq(#c.http, before, "requests")
end)

test("the second window keeps the list of players asking", function()
  local c = served({ saved = { settings = { second = true } } })
  answer(c, dressed)
  c.say("panels", "tab", { id = "room" })
  c.advance(130)
  eq(#c.http, 2, "requests")
  answer(c, dressed)
  c.type("gui second off")
  c.advance(1000)
  eq(#c.http, 2, "requests")
end)

test("a card goes with the second window that it is in", function()
  local c = served({ saved = { settings = { second = true } } })
  answer(c, dressed)
  c.say("panels", "tab", { id = "room" })
  c.say("panels2", "call", { id = find(c.last("panels2", "view", "players").view.rows, "Bob").call })
  eq(c.last("panels2", "card").card.name, "Bob")
  c.type("gui second off")
  local before = #c.http
  c.advance(1000)
  eq(#c.http, before, "requests")
  quiet(c)
end)

test("a card in the first window stays when the second goes", function()
  local c = served({ saved = { settings = { second = true } } })
  answer(c, dressed)
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.type("gui second off")
  eq(c.last("panels", "card").card.name, "Bob")
end)

test("nobody is asked about while the window is hidden", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.close("panels")
  c.advance(2)
  local before, drawn = #c.http, c.last("panels", "view", "players")
  c.receive("Game.Players.List", { { name = "bob", id = bob, race = "elf", guild = "mage", level = 89 } })
  c.advance(1000)
  eq(#c.http, before, "requests")
  assert(c.last("panels", "view", "players") == drawn, "a hidden window was drawn")
  c.world.showWidget(c.widgets.panels.id, true)
  c.advance(2)
  eq(#c.http, before + 1, "requests once it is back")
  answer(c, dressed)
  eq({ row(c, "Bob").heart, row(c, "Bob").note }, { true, "Ask me about ships" })
  eq(c.last("panels", "card").card.name, "Bob")
  quiet(c)
end)

test("an open card pauses with its window, also when nothing else happens", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.say("panels", "tab", { id = "room" })
  c.close("panels")
  c.advance(2)
  local before = #c.http
  c.advance(1000)
  eq(#c.http, before, "requests while it is hidden")
  c.world.showWidget(c.widgets.panels.id, true)
  c.advance(2)
  eq(#c.http, before + 1, "requests once it is back")
end)

test("a hidden window doesn't keep the list of the other one asking", function()
  local c = served({ saved = { settings = { second = true } } })
  answer(c, dressed)
  c.close("panels")
  c.advance(130)
  eq(#c.http, 2, "requests while the second window shows the list")
  answer(c, dressed)
  c.type("gui second off")
  c.advance(1000)
  eq(#c.http, 2, "requests")
end)

test("a window that opens with gui colors is drawn at once", function()
  local c = served()
  c.close("panels")
  c.advance(2)
  c.receive("Char.Display.Values", scene.display("values"))
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.type("gui colors")
  c.advance(0)
  eq(c.last("panels", "view", "display").view.blocks[1].kind, "bar")
end)

test("a player who takes long to allow the service sees the looks at once", function()
  local c = served()
  c.advance(25)
  eq(#c.http, 1, "requests while MudForge asks")
  answer(c, dressed)
  c.advance(2)
  eq(#c.http, 2, "requests")
  answer(c, dressed)
  eq(row(c, "Bob").heart, true)
  quiet(c)
end)

test("a player who refuses the service plays on without looks, and is asked less and less", function()
  local c = client()
  c.denied = true
  c.load()
  c.connect()
  c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  c.receive("Char.Look.Info", { id = rowena, url = address })
  c.receive("Game.Players.List", { { name = "bob", id = bob, race = "elf", guild = "mage", level = 88 } })
  c.say("panels", "tab", { id = "players" })
  eq(row(c, "Bob").note, "88 elf mage")
  c.advance(3600)
  assert(#c.http >= 5 and #c.http <= 12, #c.http .. " requests in an hour")
  quiet(c)
end)

test("an error or nonsense of the service changes nothing", function()
  for _, wrong in ipairs({ { 500, '{"error": "no"}' }, { 503, '{"looks": {}}' }, { 200, "<html>" }, { 200, "" }, { 0, nil, "timeout" }, { 429, "slow down" } }) do
    local c = served()
    c.http[1].answer(wrong[1], wrong[2], wrong[3])
    c.advance(0)
    eq(row(c, "Bob").note, "88 elf mage")
    c.advance(61)
    eq(#c.http, 2, "requests after " .. wrong[1])
    answer(c, dressed)
    eq(row(c, "Bob").heart, true)
    quiet(c)
  end
end)

test("only an address of StickMUD is asked", function()
  local c = scene.signIn()
  c.receive("Char.Look.Info", { id = rowena, url = "https://stickmud.com.example.com" })
  c.receive("Game.Players.List", { { name = "bob", id = bob } })
  c.say("panels", "tab", { id = "players" })
  eq(#c.http, 0, "requests")
end)

test("why MudForge asks about the service is said once in a world", function()
  local c = served()
  eq(count(c.echoed, "MudForge may ask"), 1, "tips")
  assert(c.echoed[#c.echoed]:find("supporters.stickmud.com", 1, true))
  answer(c, dressed)
  c.advance(1000)
  eq(count(c.echoed, "MudForge may ask"), 1, "tips")
  eq(count(served({ saved = c.saved }).echoed, "MudForge may ask"), 0, "tips in the next session")
end)

test("a game without the service sends the looks itself", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  eq(row(c, "Bob").heart, true)
  eq(#c.http, 0, "requests")
  eq(count(c.echoed, "MudForge may ask"), 0, "tips")
end)

test("installed in mid-session, it asks at once and not again at the next message", function()
  local c = client()
  c.session = { connected = true }
  c.load()
  c.receive("Char.Vitals", fixtures["Char.Vitals"])
  eq(count(c.gmcpSent, "Core.Supports.Add ["), 1, "declarations")
end)

test("every panel draws in a busy session, and with nothing", function()
  for _, make in ipairs({ scene.busy, scene.signIn, function()
    local c = client()
    c.load()
    return c
  end }) do
    local c = make()
    local tabs = c.last("panels", "tabs").tabs
    eq(#tabs, 10, "panels")
    for _, tab in ipairs(tabs) do
      c.say("panels", "tab", { id = tab.id })
      local view = c.last("panels", "view", tab.id)
      assert(view, "no view of " .. tab.id)
      local front
      for _, message in ipairs(c.widgets.panels.messages) do
        front = message.t == "tabs" and message.front or front
        assert(message.t ~= "view" or message.panel == front, "a view that the page leaves out")
      end
      eq(c.last("panels", "tabs").front, tab.id, "front")
      c.advance(3)
    end
    quiet(c)
  end
end)

test("a click on a thing sends its command, and a drop asks first", function()
  local c = scene.busy()
  local view = c.last("panels", "view", "room").view
  local torch = find(view.rows, "A torch")
  eq(torch.right, "×2")
  eq(torch.actions[2].text, "Get")
  c.say("panels", "call", { id = torch.actions[2].call })
  eq(c.sent[#c.sent], "\\get " .. string.format("%040x", 2))
  c.say("panels", "tab", { id = "bag" })
  local bread = find(c.last("panels", "view", "bag").view.rows, "A loaf of bread")
  local before = #c.sent
  for _, action in ipairs(bread.actions) do
    if action.text == "Drop" then
      c.say("panels", "call", { id = action.call })
    end
  end
  eq(#c.sent, before, "sent before the answer")
  local question = c.last("panels", "confirm")
  eq(question.question, "Drop a loaf of bread?")
  c.say("panels", "call", { id = question.call })
  eq(c.sent[#c.sent], "\\drop " .. string.format("%040x", 14))
  quiet(c)
end)

test("a click made on the drawing before still works, an older or unknown one does nothing", function()
  local c = scene.busy()
  local old = find(c.last("panels", "view", "room").view.rows, "A torch").actions[1].call
  c.receive("Room.AddPlayer", { name = "tam", fullname = "Tam" })
  c.advance(0)
  local before = #c.sent
  c.say("panels", "call", { id = old })
  eq(#c.sent, before + 1)
  for i = 1, 2 do
    c.receive("Room.AddPlayer", { name = "tam" .. ("a"):rep(i), fullname = "Tam" })
    c.advance(0)
  end
  c.say("panels", "call", { id = old })
  c.say("panels", "call", { id = "c99999" })
  c.say("panels", "call", {})
  eq(#c.sent, before + 1)
end)

test("the room shows its exits, which walk", function()
  local c = scene.busy()
  local room = c.last("panels", "view", "room").view.room
  assert(room.exits[1], "no exits")
  c.say("panels", "call", { id = room.exits[1].call })
  eq(c.sent[#c.sent], "\\" .. room.exits[1].text)
end)

test("the players can be searched", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  c.say("panels", "input", { panel = "players", text = "bob" })
  local view = c.last("panels", "view", "players").view
  eq(#view.rows, 1)
  eq(view.input.value, "bob")
  c.say("panels", "input", { panel = "players", text = "" })
  assert(#c.last("panels", "view", "players").view.rows > 60)
end)

test("a player's card shows their flair, and tells", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  c.say("panels", "call", { id = find(c.last("panels", "view", "players").view.rows, "Bob").call })
  local card = c.last("panels", "card").card
  eq(card.name, "Bob")
  eq(card.who, "Level 88 elf mage")
  eq(card.band, "fire")
  assert(card.frame:find("frames/stars.png", 1, true) and card.scene:find("scenes/earth.jpg", 1, true))
  c.say("panels", "tell", { text = " hello\nthere " })
  eq(c.sent[#c.sent], "\\tell bob hello there")
  c.receive("Game.Players.Info", { name = "bob", level = 88, race = "elf", guild = "mage", gender = "male", kingdom = "Tristeza",
    deity = "boccob", clan = "lantern", clan_name = "The Lanternwrights", age = "41d 6h", alignment = "good" })
  c.advance(0)
  local facts = c.last("panels", "card").card.facts
  eq(facts[1].word, "Kingdom")
  c.say("panels", "call", { id = facts[1].call })
  eq(c.sent[#c.sent], "\\kingdoms Tristeza")
  c.say("panels", "closeCard")
  eq(c.last("panels", "card").card, nil)
  local before = #c.sent
  c.say("panels", "tell", { text = "too late" })
  eq(#c.sent, before)
  quiet(c)
end)

test("the chat splits lines, answers them, and counts what is unread", function()
  local c = scene.busy()
  local all = {}
  for _, message in ipairs(c.widgets.chat.messages) do
    for _, line in ipairs(message.t == "lines" and message.lines or {}) do
      all[#all + 1] = line
    end
  end
  local line = find((function()
    for _, one in ipairs(all) do one.name = one.who end
    return all
  end)(), "Bob")
  eq(line.before, "{CHAT} ")
  eq(line.text, ": is <b>anyone</b> up for the swamp?")
  c.say("chat", "line", { id = line.id, what = "talk" })
  eq(c.prompts[#c.prompts], "chat ")
  c.say("chat", "line", { id = line.id, what = "reply" })
  eq(c.prompts[#c.prompts], "channel chat reply Bob ")
  c.say("chat", "line", { id = line.id, what = "who" })
  eq(c.last("chat", "card").card.name, "Bob")
  c.say("chat", "tab", { id = "tells" })
  eq(#c.last("chat", "lines").lines, 1)
  c.receive("Comm.Channel.Text", { text = "{CHAT} Bob: hello?", talker = "Bob", channel = "chat" })
  c.advance(0)
  eq(c.last("chat", "tabs").tabs[1].note, "1")
  c.advance(3601)
  local before = #c.prompts
  c.say("chat", "line", { id = line.id, what = "reply" })
  eq(#c.prompts, before)
  quiet(c)
end)

-- One line of the chat, as the page gets it.
local function hear(c, channel, talker, text, tag)
  c.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, tag = tag })
  c.advance(0)
  local lines = c.last("chat", "lines").lines
  return lines[#lines]
end

-- Rowena in the druids' guild, on these channels.
local function on(...)
  local c, channels = scene.signIn(), {}
  for i, name in ipairs({ ... }) do
    channels[i] = { name = name, caption = name, command = name }
  end
  c.receive("Comm.Channel.List", channels)
  c.advance(0)
  return c
end

-- Each row has the channel, the talker, the text with a | between its parts, and what of it leads to the channel.
local function checkLines(c, rows)
  for _, row in ipairs(rows) do
    local channel, talker, parted, link, tag = row[1], row[2], row[3], row[4], row[5]
    local text = parted:gsub("|", "")
    local made = hear(c, channel, talker, text, tag)
    eq({ made.before or "", made.who or "", made.after or "", made.text },
      { parted:match("^(.-)|(.-)|(.-)|(.*)$") }, text)
    eq(made.talk and made[made.talk] or "", link, "the link in " .. text)
  end
  quiet(c)
end

test("a line without a tag draws as it always did", function()
  checkLines(on("newbie", "chat", "ninja", "ninjakanbu"), {
    { "info", "jord", "[Info]: |Jord|| enters StickMUD.", "" },
    { "newbie", "tam", "[Newbie |Tam|]| hi", "[Newbie " },
    { "newbie", "tam", "[Newbie] |Tam|| waves.", "[Newbie] " },
    { "newbie", "", "[Newbie Someone]||| is Tam here?", "[Newbie Someone]" },
    { "ninja", "rina", "Genin |Rina| > Ninja >>| hi", "Genin " },
    { "ninjakanbu", "rina", "|Rina| <K>| hi", "" },
    { "chat", "jord", "{CHAT} |Jord||: hi", "{CHAT} " },
    { "&owls", "veda", "/*owls*/ |Veda||: hi", "/*owls*/ " },
    { "Party", "", "[Party: |Mira|]| ready?", "[Party: " },
    { "Party", "", "[Party] |Mira|| waves.", "[Party] " },
    { "Party", "", "[Party: Notice]||| The party is disbanded.", "" },
    { "Tell", 0, "Rowena tells you:||| hi", "" },
    { "Tell", 0, "You tell Tam:||| hi", "" },
    { "Local", 0, "|||Silas says: hello", "" },
  })
end)

test("a line with a tag has its parts from the game", function()
  checkLines(on("newbie", "chat", "event", "fighter", "ninja", "ninjakanbu"), {
    { "newbie", "tam", "[Newbie |Tam|]| hi", "[Newbie ", { "[Newbie ", "]" } },
    { "newbie", "tam", "Newbie, |Tam||: hi", "Newbie, ", { "Newbie, ", "" } },
    { "newbie", "ew", "Newbie, |Ew||: hi", "Newbie, ", { "Newbie, ", "" } },
    { "newbie", "", "[Newbie]||| Welcome!", "[Newbie]", { "[Newbie]", "" } },
    { "newbie", "O'Neil]]", "[Newbie |O'Neil]]|]| hi", "[Newbie ", { "[Newbie ", "]" } },
    { "chat", "chat", "{Chat} |Chat||: hi", "{Chat} ", { "{Chat} ", "" } },
    { "event", "Santa Claus", "[Event] |Santa Claus||: hi", "[Event] ", { "[Event] ", "" } },
    { "fighter", "captain", "Fighter =Captain |Captain|=| hi", "Fighter =Captain ", { "Fighter =", "=" } },
    { "ninja", "rina", "Genin |Rina| > Ninja >>| hi", " > Ninja >>", { "", " > Ninja >>" } },
    { "ninja", "rina", "Genin |Rina| >>| hi", " >>", { "", " >>" } },
    { "ninja", "rina", " |Rina| >>| hi", " >>", { " ", " >>" } },
    { "ninja", "rina", "Ninja |Rina| (Guild)| hi", "Ninja ", { "Ninja ", " (Guild)" } },
    { "ninjakanbu", "rina", "|Rina| <Kanbu>| hi", " <Kanbu>", { "", " <Kanbu>" } },
    { "Party", "mira", "[Party: |Mira|]| hi", "[Party: ", { "[Party: ", "]" } },
    { "Party", "mira", "[Party] |Mira|| waves.", "[Party] ", { "[Party] ", "" } },
    { "Party", "mira", "Party, |Mira||: hi", "Party, ", { "Party, ", "" } },
    { "Party", "", "[Party]||| The party is disbanded.", "", { "[Party]", "" } },
  })
end)

test("a hidden talker stays hidden, also when a tag shows where the name would be", function()
  checkLines(on("newbie", "ninjakanbu"), {
    { "newbie", "zyr", "[Newbie Someone]||| is Zyr here?", "[Newbie Someone]", { "[Newbie ", "]" } },
    { "newbie", "zyr", "[Newbie Someone]||| where [is Zyr] now?", "[Newbie Someone]", { "[Newbie ", "]" } },
    { "newbie", "zyr", "[Newbie Zyr of Darkhill]||| hi", "[Newbie Zyr of Darkhill]", { "[Newbie ", "]" } },
    { "newbie", "zyr", "Newbie, |||Someone: is Zyr here?", "Newbie, ", { "Newbie, ", "" } },
    { "ninjakanbu", "zyr", "Someone <Kanbu>||| Zyr <Kanbu> is here", "Someone <Kanbu>", { "", " <Kanbu>" } },
    { "Party", "zyr", "Party, |||Someone: is Zyr here?", "Party, ", { "Party, ", "" } },
  })
end)

test("a tell keeps the color of its lead when the game names the talker", function()
  checkLines(on("chat"), {
    { "Tell", "tam", "|Tam| tells you:| hi", "" },
    { "Tell", "tam", "|Tam| whispers to you:| see: here", "" },
    { "Tell", "tam", "(tell) |Tam|| waves: hello", "" },
    { "Tell", "", "Someone tells you:||| hi", "" },
    { "Tell", "rowena", "You tell Tam:||| Rowena is here", "" },
    { "Tell", "rowena", "You send Tam (Idle for 6 min):||| Rowena waves.", "" },
    { "Local", "rina", "|Rina|| says: hello", "" },
  })
end)

test("a tag that does not fit the line is as good as none", function()
  local c = on("newbie", "ninjakanbu")
  local function look(...)
    local made = hear(c, ...)
    made.id = nil
    return made
  end
  for _, line in ipairs({ { "newbie", "tam", "Newbie, Tam: hi" }, { "newbie", "tam", "[Newbie Tam] hi" },
    { "ninjakanbu", "rina", "Rina <K> hi" }, { "Party", "", "[Party: Mira] hi" } }) do
    local channel, talker, text = unpack(line)
    local plain = look(channel, talker, text)
    for _, tag in ipairs({ "x", 5, {}, { "a" }, { "zz", "" }, { "", " <Kanbu>" }, { 1, 2 }, { "", false },
      { "", "", "" } }) do
      eq(look(channel, talker, text, tag), plain, text)
    end
  end
  quiet(c)
end)

test("a line with a tag takes a reply only by its id", function()
  local function answer(channel, talker, text, tag, id)
    local c = on("newbie")
    c.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, tag = tag, reply_id = id })
    c.advance(0)
    local line, before = c.last("chat", "lines").lines[1], #c.prompts
    c.say("chat", "line", { id = line.id, what = "reply" })
    eq(line.reply == true, #c.prompts > before, "the button of " .. text)
    quiet(c)
    return c.prompts[before + 1]
  end
  eq(answer("newbie", "tam", "[Newbie] Tam smiles.", { "[Newbie] ", "" }), nil, "somebody's social")
  eq(answer("newbie", "rowena", "[Newbie] Rowena smiles.", { "[Newbie] ", "" }), nil, "the player's social")
  eq(answer("newbie", "tam", "[Newbie Tam] hi", { "[Newbie ", "]" }, "a7"), "channel newbie reply a7 ")
  eq(answer("newbie", "tam", "[Newbie Tam] hi"), "channel newbie reply Tam ")
end)

test("only what somebody else says is unread", function()
  local c = on("newbie", "ninja", "ninjakanbu", "fighter")
  c.say("chat", "tab", { id = "tells" })
  local function news(...)
    local before = tonumber(c.last("chat", "tabs").tabs[1].note) or 0
    hear(c, ...)
    return (tonumber(c.last("chat", "tabs").tabs[1].note) or 0) - before
  end
  for _, line in ipairs({
    { "newbie", "rowena", "[Newbie Rowena] hi" }, { "Local", 0, "You say: hi" },
    { "Tell", "rowena", "You tell Tam: hi" },
    { "newbie", "rowena", "[Newbie] Rowena waves.", { "[Newbie] ", "" } },
    { "newbie", "", "Newbie, Rowena smiles.", { "Newbie, ", "" } },
    { "Party", "rowena", "Party, Rowena: ready", { "Party, ", "" } },
  }) do
    eq(news(unpack(line)), 0, line[3])
  end
  for _, line in ipairs({
    { "newbie", "tam", "[Newbie Tam] Rowena!" }, { "Tell", "tam", "Tam tells you: Rowena!" },
    { "Party", "", "[Party] The party is disbanded.", { "[Party]", "" } },
    { "ninjakanbu", "", "Someone <Kanbu> You there?", { "", " <Kanbu>" } },
    { "ninjakanbu", "", "Someone <Kanbu> Rowena rocks", { "", " <Kanbu>" } },
    { "ninja", "", "Genin Someone > Ninja >> You there?", { "", " > Ninja >>" } },
    { "fighter", "", "Fighter =Captain Someone= You there?", { "Fighter =", "=" } },
    { "Party", "", "[Party: Someone] You there?", { "[Party: ", "]" } },
  }) do
    eq(news(unpack(line)), 1, line[3])
  end
  quiet(c)
end)

test("the vitals show the enemy and the effects, and count down", function()
  local c = scene.busy()
  local seen = c.last("vitals", "vitals")
  eq(#seen.bars, 4)
  eq(seen.bars[4].word, "Swamp troll")
  eq(seen.bars[4].text, "in bad shape")
  eq(seen.bars[4].part, 0.2)
  c.advance(5)
  eq(c.last("vitals", "values").values[string.format("%040x", 91)], "1m 30s")
  c.disconnect()
  assert(c.last("vitals", "vitals").note, "no word on the connection")
  quiet(c)
end)

-- The panel "Colors and gags", and what helps to use it.
local function colors()
  local c = scene.busy()
  c.type("gui colors")
  c.advance(0)
  local d = {}
  function d.view() return c.last("panels", "view", "display").view end
  -- All that can be clicked, by its key.
  function d.find(key)
    local function within(list)
      for _, one in ipairs(list or {}) do
        if (one.key or one.name) == key or one.key == nil and one.text == key then
          return one
        end
        local found = within(one.picks) or within(one.buttons) or within(one.swatches)
        if found then
          return found
        end
      end
    end
    return within(d.view().blocks)
  end
  function d.click(key)
    c.say("panels", "call", { id = (d.find(key) or error("nothing to click: " .. key, 2)).call })
    c.advance(0)
  end
  function d.sent()
    local made = c.sent
    c.sent = {}
    return made
  end
  function d.now()
    for _, one in ipairs(d.view().blocks) do
      if one.kind == "hint" and one.text:find("^Now: ") then
        return one.text
      end
    end
  end
  c.sent = {}
  return c, d
end

test("gui colors opens the panel, which asks for the long list once", function()
  local c = scene.signIn()
  c.receive("Char.Display.Values", scene.display("values"))
  c.advance(0)
  eq(count(c.gmcpSent, "Char.Display.List"), 0, "asked before it was open")
  c.type("gui colors")
  c.advance(0)
  eq(c.last("panels", "tabs").front, "display")
  eq(count(c.gmcpSent, "Char.Display.List"), 1, "asked")
  eq(c.last("panels", "view", "display").view.blocks[1].text, "Asking the game for its colors.")
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.receive("Char.Display.Update", { gags = { hitting = 1 } })
  c.advance(0)
  eq(count(c.gmcpSent, "Char.Display.List"), 1, "asked")
  eq(c.last("panels", "view", "display").view.blocks[1].kind, "bar")
  quiet(c)
end)

test("a message shows its color and hides with one click", function()
  local c, d = colors()
  local hitting = d.find("set combat hitting")
  eq(hitting.look, { color = "#d70000", back = "#000000", bold = true })
  eq(hitting.says, "bold crimson")
  c.say("panels", "call", { id = hitting.picks[2].call })
  eq(d.sent(), { "\\gag hitting hide" })
  eq(d.find("set combat hitting").picks[2].chosen, false, "before the game answers")
  c.receive("Char.Display.Update", { gags = { hitting = 1 } })
  c.advance(0)
  eq(d.find("set combat hitting").picks[2].chosen, true)
  d.click("undo")
  eq(d.sent(), { "\\gag undo" })
  d.click("page gags")
  d.click("hide combat")
  eq(d.sent(), { "\\gag combat hide" })
  quiet(c)
end)

test("each effect and color of a message, a group, a link and a heading is one click", function()
  local c, d = colors()
  d.click("set combat hitting")
  eq(d.now(), "Now: bold crimson")
  d.click("effect bold")
  d.click("color gold")
  d.click("color none")
  d.click("fold back")
  d.click("back navy")
  d.click("No color or effects")
  eq(d.sent(), { "\\colors message hitting to -b off", "\\colors message hitting to -c gold",
    "\\colors message hitting to -c delete", "\\colors message hitting to -bg navy", "\\colors message hitting to normal" })
  c.receive("Char.Display.Update", { messages = { hitting = "gold reverse" } })
  c.advance(0)
  eq(d.now(), "Now: gold reverse")
  eq(d.view().blocks[2].look, { color = "#000000", back = "#ffd700" })
  d.click("undo")
  d.click("back")
  eq(d.view().focus, "set combat hitting", "where the keyboard goes back to")
  d.click("set combat ")
  d.click("color orange")
  d.click("back")
  d.click("page links")
  d.click("set links focus")
  eq(d.view().blocks[2].look, { color = "#66ccff", back = "#000000", bold = true, line = "#66ccff",
    lines = { { at = "underline", kind = "dotted" } } })
  c.receive("Char.Display.Update", { links = { focus = { underline = "wavy", strikethrough = "dotted", overline = "on" } } })
  c.advance(0)
  eq(d.view().blocks[2].look, { back = "#000000", lines = { { at = "underline", kind = "wavy" },
    { at = "line-through", kind = "dotted" }, { at = "overline" } }, color = "#c0c0c0" })
  d.click("underline wavy")
  d.click("back")
  d.click("page styles")
  d.click("set styles heading1")
  d.click("effect bold")
  eq(d.sent(), { "\\colors undo", "\\colors combat to -c orange", "\\colors link focus to -u wavy",
    "\\colors style heading 1 to bold" })
  quiet(c)
end)

test("the settings stay, and wrong ones get the help", function()
  local c = scene.busy()
  c.type("gui theme day")
  eq(c.last("panels", "look").mode, "day")
  c.type("gui text 18")
  eq(c.last("chat", "look").size, 18)
  c.type("gui second on")
  c.ready("panels2")
  assert(c.last("panels2", "view", "players"))
  local again = client({ saved = c.saved })
  again.load()
  eq(again.last("panels", "look"), { t = "look", mode = "day", size = 18 })
  assert(again.widgets.panels2)
  again.type("gui second off")
  eq(again.widgets.panels2, nil)
  local before = #again.echoed
  again.type("gui text 99")
  eq(#again.echoed, before + 7)
  eq(again.last("panels", "look").size, 18)
  quiet(c)
  quiet(again)
end)

test("the buttons in the toolbar show and hide the windows, and follow one that is closed another way", function()
  local c = scene.busy()
  local items, bar = c.toolbars.windows.items, c.toolbars.windows.bar
  for _, name in ipairs({ "panels", "chat", "vitals" }) do
    eq({ items[name].on, items[name].hidden }, { true, false }, name)
    c.press(name)
    eq(c.widgets[name].visible, false, name)
    c.press(name)
    eq(c.widgets[name].visible, true, name)
  end
  c.close("chat")
  c.advance(1)
  eq({ items.panels.on, items.chat.on, items.vitals.on }, { true, false, true }, "after the cross")
  local sets = bar.sets
  c.advance(5)
  eq(bar.sets, sets, "changes while nothing happens")
  c.press("chat")
  eq(c.widgets.chat.visible, true)
  c.close("panels")
  c.type("gui show")
  c.advance(1)
  eq({ c.widgets.panels.visible, items.panels.on }, { true, true }, "after gui show")
  quiet(c)
end)

test("the second window has its button only while there is one", function()
  local c = client()
  c.load()
  local item = c.toolbars.windows.items.panels2
  eq(item.hidden, true)
  c.type("gui second on")
  c.advance(1)
  eq({ item.hidden, item.on }, { false, true })
  c.press("panels2")
  eq(c.widgets.panels2.visible, false)
  c.type("gui second off")
  c.advance(1)
  eq({ item.hidden, item.on }, { true, false })
  quiet(c)
end)

test("a MudForge without a toolbar for plugins still gets the windows", function()
  local c = client({ noToolbar = true })
  c.load()
  c.advance(2)
  assert(c.widgets.panels and c.widgets.chat and c.widgets.vitals)
  quiet(c)
end)

test("saved settings of a wrong type are left out", function()
  local c = client({ saved = { settings = { theme = 5, textSize = "big", second = "yes", times = true, main = "nothing" } } })
  c.load()
  eq(c.last("panels", "look"), { t = "look", mode = "night", size = 14 })
  eq(c.world.StickMUD.settings.get("times"), true)
  eq(c.last("panels", "tabs").front, "room")
  quiet(c)
end)

test("nothing goes to the game before the sign-in", function()
  local c = client()
  c.load()
  c.world.StickMUD.typing.press("look")
  c.world.StickMUD.typing.press("look\nquit")
  eq(#c.sent, 0)
end)

local function tips(c)
  local found = 0
  for _, line in ipairs(c.echoed) do
    found = found + (line:find("Type gui map", 1, true) and 1 or 0)
  end
  return found
end

test("the tip about the graphical map comes once in a world, not at once", function()
  local c = client()
  c.load()
  c.connect()
  c.receive("Room.Info", fixtures["Room.Info"])
  c.advance(10)
  eq(tips(c), 0)
  c.receive("Room.Info", fixtures["Room.Info"])
  c.advance(25)
  eq(tips(c), 1)
  c.receive("Room.Info", fixtures["Room.Info"])
  c.advance(60)
  eq(tips(c), 1)
  eq(c.saved.settings.mapTip, true)
  quiet(c)
end)

test("a player whose map is graphical gets no tip, and gui map says that it is on", function()
  local c = client()
  c.load()
  c.connect()
  c.receive("Room.Info", fixtures["Room.Info"])
  c.type("gui map")
  assert(c.echoed[#c.echoed]:find("Map Style, and choose", 1, true))
  c.receive("MudForge.Map.View", { range = { 1, 1 }, ents = {} })
  c.advance(60)
  eq(tips(c), 0)
  c.type("gui map")
  assert(c.echoed[#c.echoed]:find("is on", 1, true))
  c.disconnect()
  c.type("gui map")
  assert(c.echoed[#c.echoed]:find("Map Style, and choose", 1, true))
  quiet(c)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)

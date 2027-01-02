-- lua5.1 tests/run.lua [--client beipmu], after tools/build.py
package.path = "tests/?.lua;" .. package.path
local onBeipmu = arg[1] == "--client" and arg[2] == "beipmu"
assert(onBeipmu or not arg[1], "The only option is --client beipmu.")
if onBeipmu then
  package.preload.client = function() return dofile("tests/beipmu_client.lua") end
end
local fixtures, scene, client = require("fixtures"), require("scene"), require("client")
local passed, failed = 0, 0
-- The tests of what only MudForge has.
local titleBars, toolbar, landscape = "no title bars in BeipMU", "no toolbar in BeipMU", "no landscape map in BeipMU"
local announce = "BeipMU can't say a text, so the page's own live region does"
local leftOut = onBeipmu and {
  ["the title bars go and come back, and the pages know"] = titleBars,
  ["gui titles also undoes what the player set in a window's own settings"] = titleBars,
  ["a second window keeps the title bar that the player chose for it"] = titleBars,
  ["a second window that was away gets the title bar of the others"] = titleBars,
  ["the buttons in the toolbar show and hide the windows, and follow one that is closed another way"] = toolbar,
  ["the second window has its button only while there is one"] = toolbar,
  ["the tip about the graphical map comes once in a world, not at once"] = landscape,
  ["a player whose map is graphical gets no tip, and gui map says that it is on"] = landscape,
  ["the panel Settings has a button for what the gui commands do"] = titleBars,
  ["what a client can't do has no button in Settings, and no tip"] = titleBars,
  ["a moment shows for three seconds, and the next one waits its turn"] = announce,
  ["a click takes the moment away, and the next one comes"] = announce,
  ["no more than five moments wait"] = announce,
  ["a moment shows in a window that is open, and is said also when none is"] = announce,
  ["the texts about MudForge are the ones its players know"] = "BeipMU has texts of its own",
  ["a way to support the game puts its link in the game's window"] = "BeipMU's links are plain addresses",
} or {}
local left = 0

local function show(value)
  return type(value) == "table" and require("json").encode(value) or tostring(value)
end
local function eq(got, wanted, what)
  if show(got) ~= show(wanted) then
    error(string.format("%s: got %s, wanted %s", what or "value", show(got), show(wanted)), 2)
  end
end
local function test(name, fn)
  if leftOut[name] then
    leftOut[name], left = nil, left + 1
    return
  end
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
  assert(card.finery.frame.still:find("frames/stars.png", 1, true) and card.finery.scene.still:find("scenes/earth.jpg", 1, true))
  eq({ card.line, card.finery.moves, card.finery.edge, card.finery.crest, card.finery.sweep }, { true })
  quiet(c)
end)

test("a card has all that is around it, and what moves only with movement on", function()
  local full = { card = "fire", name = "gold", banner = "none", frame = "stars", scene = "water", edge = "riptide",
    crest = "winter", sweep = "riptide" }
  for _, movement in ipairs({ "on", "off" }) do
    local c = served()
    full.movement = movement
    answer(c, { looks = { [bob] = { marks = { "heart" }, words = "", flair = full } } })
    eq(row(c, "Bob").moves, movement == "on" or nil)
    c.say("panels", "call", { id = row(c, "Bob").call })
    c.advance(0)
    local card = c.last("panels", "card").card
    local worn, on = card.finery, movement == "on"
    eq(card.line, nil)
    assert(worn.edge.path:find("art/themes/riptide-", 1, true) and worn.crest:find("themes/winter-crest@2x.png", 1, true))
    eq({ worn.edge.step, worn.moves or false, worn.sweep ~= nil, worn.frame.moving ~= nil, worn.scene.moving ~= nil },
      { 20, on, on, on, on })
    if on then
      assert(worn.sweep.up and worn.frame.moving:find("movement/frame-stars@2x.gif", 1, true)
        and worn.scene.moving:find("movement/scene-water@2x.gif", 1, true))
    end
    quiet(c)
  end
end)

test("a card without flair, or with a theme that is not known, wears nothing", function()
  local c = served()
  answer(c, { looks = { [bob] = { marks = {}, words = "", flair = { edge = "none", crest = "comet", sweep = "comet",
    scene = "none", frame = "none", movement = "on" } } } })
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.advance(0)
  local worn = c.last("panels", "card").card.finery
  eq({ worn.edge, worn.crest, worn.sweep, worn.scene, worn.frame }, {})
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
  local c = served({ saved = { settings = { second = true, webTip = true } } })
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
  local c = served({ saved = { settings = { second = true, webTip = true } } })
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
  local c = served({ saved = { settings = { second = true, webTip = true } } })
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
  local before, drawn, shown = #c.http, c.last("panels", "view", "players"), c.last("panels", "card")
  c.receive("Game.Players.List", { { name = "bob", id = bob, race = "elf", guild = "mage", level = 89 } })
  c.advance(1000)
  eq(#c.http, before, "requests")
  assert(c.last("panels", "view", "players") == drawn, "a hidden window was drawn")
  assert(c.last("panels", "card") == shown, "a card in a hidden window was drawn")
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
  local c = served({ saved = { settings = { second = true, webTip = true } } })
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

-- The words and the buttons that come before MudForge's question.
local function notice(c)
  return c.last("panels", "view", "players").view.notice
end
local function click(c, buttons, text)
  c.say("panels", "call", { id = find(buttons, text).call })
  c.advance(0)
end

test("nothing is asked of the service before the player has read why and said yes, once in a world", function()
  local c = served({ saved = {} })
  c.advance(1000)
  eq(#c.http, 0, "requests before the yes")
  eq(row(c, "Bob").note, "88 elf mage")
  assert(notice(c).text:find("supporters.stickmud.com", 1, true) and notice(c).text:find(c.world.StickMUD.client.connects, 1, true), notice(c).text)
  click(c, notice(c).buttons, "Show them")
  eq(#c.http, 1, "requests after the yes")
  eq(notice(c), nil)
  answer(c, dressed)
  eq(row(c, "Bob").heart, true)
  quiet(c)
  c = served({ saved = c.saved })
  eq({ #c.http, notice(c) or false }, { 1, false })
end)

test("a player who wants no looks is left alone, but Your flair still offers them", function()
  local c = served({ saved = {} })
  click(c, notice(c).buttons, "No thanks")
  eq(notice(c), nil)
  c = served({ saved = c.saved })
  c.advance(1000)
  eq({ #c.http, notice(c) or false }, { 0, false })
  c.say("panels", "tab", { id = "flair" })
  local block = c.last("panels", "view", "flair").view.blocks[1]
  eq({ block.kind, #block.buttons, count(c.gmcpSent, "Char.Look.Edit") }, { "notice", 1, 0 })
  click(c, block.buttons, "Show them")
  assert(c.http[1].url:find("/tiers$"), c.http[1].url)
  eq(count(c.gmcpSent, "Char.Look.Edit"), 1, "passes")
  assert(c.last("panels", "view", "flair").view.blocks[1].kind ~= "notice")
  quiet(c)
end)

test("the yes in one window goes for the other one too", function()
  local c = served({ saved = { settings = { second = true } } })
  c.say("panels", "tab", { id = "flair" })
  click(c, c.last("panels", "view", "flair").view.blocks[1].buttons, "Show them")
  eq(c.last("panels2", "view", "players").view.notice, nil)
  c.http[1].answer(200, "{}")
  c.advance(2)
  local asked = 0
  for _, one in ipairs(c.http) do
    asked = asked + (one.url:find("/looks?ids=", 1, true) and 1 or 0)
  end
  eq(asked, 1, "requests for the list")
end)

test("an error after a late yes is tried again as soon as any other", function()
  for _, seconds in ipairs({ 0, 1000 }) do
    local c = served({ saved = {} })
    c.advance(seconds)
    click(c, notice(c).buttons, "Show them")
    c.http[1].answer(503, "")
    c.advance(61)
    eq(#c.http, 2, "requests a minute after an error, with the yes after " .. seconds)
  end
end)

test("a yes at the moment a request is held back loses nothing", function()
  local c = served({ saved = {} })
  local yes = find(notice(c).buttons, "Show them").call
  -- A request is held back now, and its end is still to come.
  c.world.StickMUD.looks.again = 0
  c.world.StickMUD.looks.show("players", { bob })
  c.widgets.panels.hear({ event = "call", data = { id = yes } })
  c.advance(2)
  eq(#c.http, 1, "requests")
end)

test("the notice comes and goes with the service, also when the list stays the same", function()
  local c = scene.signIn({ saved = {} })
  c.receive("Game.Players.List", { { name = "bob", race = "elf", guild = "mage", level = 88 } })
  c.say("panels", "tab", { id = "players" })
  eq(notice(c), nil)
  c.receive("Char.Look.Info", { id = rowena, url = address })
  c.advance(0)
  assert(notice(c), "no notice")
  c.receive("Char.Flair", scene.copy(fixtures["Char.Flair"] or {}))
  c.advance(0)
  eq(notice(c), nil)
end)

-- What GET /tiers sends. Lua has no null, so this is text.
local tiers = [[{"tiers": [{"name": "Friend", "description": "A 5\" heart."}, {"name": "Patron", "description": "A frame."}],
  "marks": {"heart": "Friend"}, "parts": {"card": {"gold": null, "fire": null}, "name": {"plain": null, "gold": "Friend"},
  "frame": {"none": null, "stars": "Patron"}, "movement": {"off": null, "on": "Patron"}},
  "defaults": {}, "links": [{"name": "Patreon", "url": "https://www.patreon.com/example"}], "lasting": null}]]
local function own(changes)
  return scene.copy({ tier = "Friend", choices = { card = "gold", name = "plain", frame = "none", movement = "off" },
    words = "", shown = true, words_blocked = false }, changes)
end
local function flair(c)
  return c.last("panels", "view", "flair").view.blocks
end
-- What the player reads: the sentence that a screen reader hears, too.
local function status(c)
  for _, block in ipairs(flair(c)) do
    if block.kind == "status" then
      return block.text
    end
  end
end
-- The button, choice or title with this key.
local function part(c, key)
  for _, block in ipairs(flair(c)) do
    for _, one in ipairs(block.buttons or block.choices or block.picks or { block }) do
      if one.key == key then
        return one
      end
    end
  end
end
local function press(c, key)
  c.say("panels", "call", { id = assert(part(c, key), "nothing has the key " .. key).call })
end
local function pick(c, name, value)
  if not part(c, "fold " .. name).open then
    press(c, "fold " .. name)
  end
  press(c, name .. " " .. value)
end
local function pass(c)
  c.receive("Char.Look.Pass", { token = "pass" .. #c.http, expires_in = 900 })
  c.advance(0)
end
local function asked(c)
  local last = c.http[#c.http]
  return { last.url:sub(#address + 1), last.headers and last.headers.Authorization, last.body and "post" or "get" }
end
local function body(c)
  return require("json").decode(c.http[#c.http].body)
end
-- "Your flair" with this look.
local function trying(changes, options)
  local c = served(options)
  answer(c, dressed)
  c.say("panels", "tab", { id = "flair" })
  answer(c, tiers)
  pass(c)
  answer(c, own(changes))
  return c
end

test("the page and the panels have the themes of the look data", function()
  local all = {}
  local c = served()
  local parts, themes = c.world.StickMUD.parts, c.world.StickMUD.lookData.themes
  for name, theme in pairs(themes) do
    local worn = parts.finery({ edge = name, sweep = name, movement = "on" })
    eq({ worn.edge.step, worn.sweep.up or false }, { theme.step, theme.sweep == "up" }, name)
    for _, mode in ipairs({ "night", "day" }) do
      local run = require("json").encode(theme.colors[mode])
      assert(c.widgets.panels.content:find(run, 1, true), "the page lacks the colors of " .. name)
    end
    all[name] = "Friend"
  end
  all.none = "Friend"
  local sheet = require("json").decode(tiers)
  sheet.parts.edge = all
  answer(c, dressed)
  c.say("panels", "tab", { id = "flair" })
  answer(c, require("json").encode(sheet))
  pass(c)
  answer(c, own())
  press(c, "fold edge")
  for name, theme in pairs(themes) do
    eq(part(c, "edge " .. name).text, theme.title)
  end
  eq({ themes.winter.title, themes.bones.title }, { "Deep Winter", "Old Bones" })
  quiet(c)
end)

test("a theme and a scene that this version does not know leave the card and the panel usable", function()
  local new = { edge = "aurora", crest = "aurora", sweep = "aurora", name = "aurora", scene = "aurora", movement = "on" }
  local c = served()
  answer(c, { looks = { [bob] = { marks = { "heart" }, words = "Hi", flair = new } } })
  eq(row(c, "Bob").note, "Hi")
  c.say("panels", "call", { id = row(c, "Bob").call })
  c.advance(0)
  local card = c.last("panels", "card").card
  eq(card.name, "Bob")
  for _, piece in ipairs({ "edge", "crest", "sweep", "scene" }) do
    eq((card.finery or {})[piece], nil, piece)
  end
  local offered = tiers:gsub('"plain": null', '%0, "aurora": "Friend"'):gsub('"movement": {', '"edge": {"none": null, '
    .. '"aurora": "Friend"}, "crest": {"none": null, "aurora": "Friend"}, "scene": {"none": null, "aurora": "Friend"}, %0')
  c.say("panels", "tab", { id = "flair" })
  answer(c, offered)
  pass(c)
  answer(c, own({ choices = scene.copy(new, { card = "gold", frame = "none" }) }))
  press(c, "fold name")
  assert(part(c, "name gold"), "Your flair is not there")
  eq(part(c, "name aurora"), nil)
  quiet(c)
end)

test("Your flair gets the tiers and the look, and shows what is free to all", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "tab", { id = "flair" })
  eq({ status(c), count(c.gmcpSent, "Char.Look.Edit") }, { "Getting your flair.", 1 })
  eq(asked(c)[1], "/tiers")
  answer(c, tiers)
  pass(c)
  eq(asked(c), { "/look", "Bearer pass2", "get" })
  answer(c, own({ words = "Hello" }))
  eq(status(c), "You're wearing this.")
  press(c, "fold card")
  eq({ part(c, "card gold").chosen, part(c, "card fire").chosen, part(c, "card water") }, { true, false })
  eq({ part(c, "words").value, part(c, "wear").off, part(c, "fold banner") }, { "Hello", true })
  quiet(c)
end)

test("what is tried on is worn with one request, and shows in the preview before", function()
  local c = trying()
  pick(c, "card", "fire")
  pick(c, "name", "gold")
  c.say("panels", "input", { panel = "flair", text = " Gone \"fishing\" null " })
  local top = flair(c)[2].card
  eq({ top.band, top.color, top.words, top.heart }, { "fire", "gold", 'Gone "fishing" null', true })
  eq({ #c.http, status(c), part(c, "wear").off }, { 3, "Others see this once you wear it.", false })
  press(c, "wear")
  eq({ status(c), part(c, "wear").off }, { "Saving.", true })
  eq(asked(c), { "/look", "Bearer pass2", "post" })
  eq({ body(c).words, body(c).choices.card, body(c).choices.name, body(c).choices.frame, body(c).shown },
    { 'Gone "fishing" null', "fire", "gold" })
  local now = own({ words = 'Gone "fishing" null' })
  now.choices.card, now.choices.name = "fire", "gold"
  answer(c, now)
  assert(status(c):find("^Saved%."), status(c))
  -- The field keeps what the player typed, with its spaces.
  eq({ part(c, "words").value, part(c, "reset").off, part(c, "wear").off }, { ' Gone "fishing" null ', true, true })
  c.advance(140)
  eq(status(c), "You're wearing this.")
  quiet(c)
end)

test("the words in the field stay the player's until the text comes from somewhere else", function()
  local c = trying({ words = "Hello" })
  local set = part(c, "words").set
  c.say("panels", "input", { panel = "flair", text = "Hello y" })
  press(c, "fold card")
  eq({ part(c, "words").set, part(c, "words").value }, { set, "Hello y" })
  press(c, "wear")
  -- Typed on while it saves.
  c.say("panels", "input", { panel = "flair", text = "Hello you" })
  answer(c, own({ words = "Hello y" }))
  eq({ part(c, "words").set, part(c, "words").value }, { set, "Hello you" })
  press(c, "reset")
  eq({ part(c, "words").set, part(c, "words").value }, { set + 1, "Hello y" })
end)

test("a part of a higher tier can be tried on, but only the rest is sent", function()
  local c = trying()
  pick(c, "frame", "stars")
  eq({ part(c, "frame stars").note, part(c, "wear").off, status(c) }, { "Patron", true, "With Patron you get the frame." })
  assert(flair(c)[2].card.finery.frame.still:find("frames/stars.png", 1, true))
  press(c, "wear")
  eq(#c.http, 3, "requests")
  pick(c, "card", "fire")
  eq({ part(c, "wear").off, status(c) }, { false, "With Patron you get the frame. You can wear the rest now." })
  press(c, "wear")
  eq({ body(c).choices.card, body(c).choices.frame }, { "fire" })
  answer(c, { refused = "Fire is not for you." })
  eq({ status(c), part(c, "card fire").chosen, part(c, "wear").off }, { "Fire is not for you.", true, false })
  press(c, "reset")
  eq({ status(c), part(c, "card gold").chosen, part(c, "frame none").chosen }, { "You're wearing this.", true, true })
end)

test("the preview follows the player's level, and nothing is drawn for the rest of the status", function()
  local c = trying()
  local function drawn()
    local views = 0
    for _, message in ipairs(c.widgets.panels.messages) do
      views = views + (message.panel == "flair" and message.t == "view" and 1 or 0)
    end
    return views
  end
  local status = scene.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena", race = "human",
    gender = "female", level = 60, class = "druid" })
  c.receive("Char.Status", status)
  c.advance(0)
  local before = drawn()
  c.receive("Char.Status", scene.copy(status, { xp = 1 }))
  c.advance(0)
  eq(drawn(), before)
  c.receive("Game.Players.List", {})
  c.receive("Char.Status", scene.copy(status, { level = 61 }))
  c.advance(0)
  eq({ drawn(), flair(c)[2].card.who }, { before + 1, "Level 61 human druid" })
end)

test("the service judges the words, and those it refuses stay in the field", function()
  local c = trying({ words = "Hello" })
  c.say("panels", "input", { panel = "flair", text = ("é"):rep(33) })
  press(c, "wear")
  eq(body(c).words, ("é"):rep(33))
  answer(c, { refused = "Words can be 32 characters long at most. Yours are 33." })
  eq({ status(c), part(c, "wear").off }, { "Words can be 32 characters long at most. Yours are 33.", false })
  -- Another save gives the look back, with the old words.
  press(c, "shown Off")
  answer(c, own({ words = "Hello", shown = false }))
  eq({ part(c, "words").value, part(c, "reset").off }, { ("é"):rep(33), false })
end)

test("words that the service changes a little are shown as they are kept", function()
  local c = trying()
  local set = part(c, "words").set
  c.say("panels", "input", { panel = "flair", text = "Hello\194\160" })
  press(c, "wear")
  answer(c, own({ words = "Hello" }))
  eq({ part(c, "words").value, part(c, "words").set }, { "Hello", set + 1 })
end)

test("after a save without an answer the look is read again once the player goes on", function()
  for i, now in ipairs({ "fire", "gold" }) do
    local c = trying({ words = "Hello" })
    pick(c, "card", "fire")
    press(c, "wear")
    c.http[#c.http].answer(502, "<html>")
    c.advance(2)
    pass(c)
    c.http[#c.http].answer(502, "<html>")
    c.advance(0)
    assert(status(c):find("^There was no answer"), status(c))
    local before = #c.http
    press(c, "card gold")
    eq(status(c), "Your last change may be saved or not.")
    -- The game is asked for a pass every two seconds at most.
    c.advance(2)
    pass(c)
    eq({ #c.http, asked(c)[3] }, { before + 1, "get" })
    local look = own({ words = "Hello" })
    look.choices.card = now
    answer(c, look)
    eq({ status(c), part(c, "fold card").text }, { "You're wearing this.", i == 1 and "Card color: Fire" or "Card color: Gold" })
    quiet(c)
  end
end)

test("a null in the player's own words is only a word", function()
  local c = trying()
  c.say("panels", "input", { panel = "flair", text = "Hi" })
  press(c, "wear")
  answer(c, [[{"tier": null, "choices": {"card": "fire"}, "shown": false, "words_blocked": false,
    "words": "5\" null, \\ null"}]])
  eq({ part(c, "words").value, part(c, "fold card").text }, { [[5" null, \ null]], "Card color: Fire" })
end)

test("with the switch off, only what is free is seen at once", function()
  local c = trying({ shown = false })
  pick(c, "card", "fire")
  eq(status(c), "Others see this once you wear it.")
  pick(c, "name", "gold")
  eq(status(c), "Others see this once you turn on “Show that I support StickMUD”.")
end)

test("what the service said goes when the player types on or picks something", function()
  local c = trying()
  for i, touch in ipairs({ function() c.say("panels", "input", { panel = "flair", text = "Hi there" }) end,
    function() pick(c, "card", "fire") end }) do
    c.say("panels", "input", { panel = "flair", text = "Hi " .. i })
    press(c, "wear")
    answer(c, { refused = "Not now." })
    eq(status(c), "Not now.")
    touch()
    eq(status(c), "Others see this once you wear it.")
  end
end)

test("another character in the same window gets nothing of the first one's", function()
  local c = trying({ words = "Hello" })
  c.say("panels", "input", { panel = "flair", text = "Mine" })
  pick(c, "card", "fire")
  c.disconnect()
  c.connect()
  c.receive("Char.Name", { name = "Bob", fullname = "Bob" })
  c.receive("Char.Status", scene.copy(fixtures["Char.Status"], { name = "Bob", fullname = "Bob" }))
  c.receive("Char.Vitals", fixtures["Char.Vitals"])
  c.receive("Char.Look.Info", { id = bob, url = address })
  c.advance(3)
  pass(c)
  for _ = 1, 3 do
    local url = c.http[#c.http].url
    answer(c, url:find("/tiers$") and tiers or url:find("/look$") and own({ words = "Bob's" }) or dressed)
    c.advance(3)
  end
  eq({ part(c, "words").value, part(c, "card gold").chosen, status(c) }, { "Bob's", true, "You're wearing this." })
end)

test("the support switch is sent at once, and somebody without support reads how to link it", function()
  local c = trying({ shown = false })
  eq(flair(c)[2].card.heart, nil)
  press(c, "shown On")
  eq({ body(c).shown, body(c).words, body(c).choices }, { true })
  answer(c, own())
  eq({ part(c, "shown On").chosen, flair(c)[2].card.heart }, { true, true })
  c = trying({ tier = "none" })
  eq(part(c, "shown On"), nil)
  assert(show(flair(c)):find("link discord", 1, true))
  press(c, "see tiers")
  assert(show(flair(c)):find("https://www.patreon.com/example", 1, true))
end)

test("blocked words can only be removed", function()
  local c = trying({ words = "Rude", words_blocked = true })
  eq(part(c, "words"), nil)
  for _, block in ipairs(flair(c)) do
    if block.kind == "button" then
      c.say("panels", "call", { id = block.call })
    end
  end
  eq(body(c), { words = "" })
end)

test("an old pass is replaced, and an error of the service saves nothing", function()
  local c = trying()
  pick(c, "card", "fire")
  press(c, "wear")
  c.http[#c.http].answer(401, '{"error": "ask the game for a new token"}')
  c.advance(2)
  eq(count(c.gmcpSent, "Char.Look.Edit"), 2, "passes asked for")
  pass(c)
  eq(asked(c), { "/look", "Bearer pass4", "post" })
  c.http[#c.http].answer(500, '{"error": "internal error"}')
  c.advance(0)
  eq({ status(c), part(c, "card fire").chosen, part(c, "wear").off },
    { "Nothing was saved. Try again in a moment.", true, false })
  press(c, "wear")
  c.advance(2)
  pass(c)
  c.http[#c.http].answer(502, "<html>")
  c.advance(2)
  pass(c)
  c.http[#c.http].answer(401, '{"error": "ask the game for a new token"}')
  c.advance(0)
  assert(status(c):find("^There was no answer"), status(c))
  quiet(c)
end)

test("a player who takes long to allow the service still gets the panel", function()
  local c = served()
  c.http[1].answer(0, nil, "Timeout")
  c.advance(0)
  c.say("panels", "tab", { id = "flair" })
  local first = c.http[#c.http]
  pass(c)
  c.advance(25)
  answer(c, own())
  assert(status(c):find("can't be loaded", 1, true), status(c))
  first.answer(200, tiers)
  c.advance(1)
  eq(asked(c)[1], "/tiers")
  answer(c, tiers)
  eq(status(c), "You're wearing this.")
end)

test("leaving Your flair asks for nothing more, and opening it again reads the look when that is old", function()
  local c = trying()
  pick(c, "card", "fire")
  c.say("panels", "tab", { id = "room" })
  c.advance(300)
  eq({ #c.http, count(c.gmcpSent, "Char.Look.Edit") }, { 3, 1 })
  c.type("gui flair")
  c.advance(0)
  eq({ #c.http, asked(c)[1] }, { 4, "/look" })
  answer(c, own())
  eq({ part(c, "card fire").chosen, status(c) }, { true, "Others see this once you wear it." })
end)

test("the tiers are asked for only while Your flair needs them", function()
  local c = served()
  answer(c, dressed)
  c.say("panels", "tab", { id = "flair" })
  c.http[#c.http].answer(502)
  c.say("panels", "tab", { id = "room" })
  local before = #c.http
  c.advance(300)
  for i = before + 1, #c.http do
    assert(not c.http[i].url:find("/tiers$"), "the tiers are asked for")
  end
end)

test("Your flair in a game without the service, and after the player has gone", function()
  local c = scene.signIn()
  c.say("panels", "tab", { id = "flair" })
  assert(flair(c)[1].text:find("Type flair", 1, true), flair(c)[1].text)
  c = trying({ words = "Hello" })
  c.disconnect()
  eq(flair(c)[1].kind, "words")
  quiet(c)
end)

test("a game without the service sends the looks itself", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  eq(row(c, "Bob").heart, true)
  eq(#c.http, 0, "requests")
  c = scene.busy({ saved = {} })
  c.say("panels", "tab", { id = "players" })
  eq({ row(c, "Bob").heart, notice(c) or false }, { true, false })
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
    eq(#tabs, 12, "panels")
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

test("each panel tells what the game sent for it", function()
  local c = scene.busy()
  for id, words in pairs({
    character = { "Level 60 human druid", "40,000,000 experience to level 61", "21/24", "the Keeper of Oaks", "Hungry", "Helmet: worn" },
    effects = { "Afflictions", "Drink an antidote.", "Abilities", "Thornward", "5m 00s", "Defenses", "Barkskin" },
    skills = { "Ironmind", "+0.37%", "Combat", "Best: Non-existent", "Guild help" },
    party = { "The Lanternwrights", "Leader, level 1", "Mortaltwo", "Health", "60 / 60", "Fatigue, low" },
    events = { "Zombie Apocalypse", "1. Mortalone", "12 kills", "Solo Hunt" },
    help = { "Communication", "Guilds", "Find a topic" },
  }) do
    c.say("panels", "tab", { id = id })
    c.advance(0)
    local shown = require("json").encode(c.last("panels", "view", id).view)
    for _, one in ipairs(words) do
      assert(shown:find(one, 1, true), id .. " lacks " .. one)
    end
  end
  quiet(c)
end)

test("the character has the guild's level, rank, post and powers", function()
  local c = scene.busy()
  c.receive("Char.Guild.Info", fixtures["Char.Guild.Info"])
  c.say("panels", "tab", { id = "character" })
  local function guild()
    local made, on = {}, false
    for _, block in ipairs(c.last("panels", "view", "character").view.blocks) do
      if block.kind == "heading" then
        on = block.text == "Guild"
      end
      made[#made + 1] = on and block or nil
    end
    return made
  end
  local blocks = guild()
  c.say("panels", "call", { id = blocks[1].call })
  eq(c.sent[#c.sent], "\\score guild")
  eq({ blocks[2].word, blocks[2].text, blocks[2].tip }, { "Guild level 22", "41.37%", "41.37% to guild level 23" })
  assert(math.abs(blocks[2].part - 0.4137) < 1e-9)
  eq({ blocks[3].word, blocks[3].text }, { "Rank", "Shaper of Thought" })
  eq({ blocks[4].word, blocks[4].text }, { "Post", "Council member" })
  eq({ blocks[5].kind, blocks[5].word, blocks[5].text, blocks[5].tip },
    { "gauge", "Resonance", "clear", "Resonance: clear, step 6 of 10, 23% to the next" })
  c.receive("Char.Guild.Info", { guild = "druid", level = 3, powers = { { name = "Focus", note = "moon", value = "calm" } } })
  c.advance(0)
  blocks = guild()
  eq(#blocks, 3)
  eq({ blocks[2].word, blocks[2].text }, { "Guild level 3", "" })
  eq(blocks[2].part, nil, "a bar without a percentage")
  eq({ blocks[3].kind, blocks[3].word, blocks[3].text }, { "fact", "Focus (moon)", "calm" })
  c.receive("Char.Guild.Info", { guild = "", level = 0 })
  c.advance(0)
  eq(guild(), {})
  quiet(c)
end)

test("a card has the clan tag, and offers Find and Invite", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  local bob = find(c.last("panels", "view", "players").view.rows, "Bob")
  c.say("panels", "call", { id = bob.call })
  local card, offers = c.last("panels", "card").card, {}
  for _, one in ipairs(card.actions) do
    offers[one.text:match("^%a+")] = one.call
  end
  eq({ bob.tag, card.tag }, { "EMBER", "EMBER" })
  for word, command in pairs({ Find = "\\where bob", Invite = "\\party invite bob" }) do
    c.say("panels", "call", { id = assert(offers[word], "no " .. word) })
    eq(c.sent[#c.sent], command)
  end
  quiet(c)
end)

test("a card has an icon for each honor, and the rows of text stay", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  c.say("panels", "call", { id = find(c.last("panels", "view", "players").view.rows, "Bob").call })
  eq(c.last("panels", "card").card.honors, nil, "before the game has answered")
  c.receive("Game.Players.Info", scene.copy(fixtures.flair, { name = "bob", level = 88, race = "elf", guild = "mage",
    gender = "male", kingdom = "Tristeza", noble_title = "Baron", clan = "lantern", clan_name = "The Lanternwrights",
    clan_leader = 1, deity = "boccob", top_rankings = { cast = 2, stealth = 6 } }))
  c.advance(0)
  local card = c.last("panels", "card").card
  local facts = card.facts
  eq(card.honors, { { icon = "noble", tip = "Baron of Tristeza" }, { icon = "clan_leader", tip = "Leads The Lanternwrights" },
    { icon = "ranking", tip = "2nd in cast" }, { icon = "god", tip = "Follows Boccob" } })
  -- The page draws what is worn anew when it changes, so nothing of the honors may be in it.
  local before = c.last("panels", "card").card
  c.receive("Game.Players.Info", scene.copy(fixtures.flair, { name = "bob", level = 88, race = "elf", guild = "mage",
    gender = "male", deity = "boccob" }))
  c.advance(0)
  local after = c.last("panels", "card").card
  eq(after.honors, { { icon = "god", tip = "Follows Boccob" } })
  for _, one in ipairs({ before, after }) do
    one.honors, one.facts, one.actions, one.tell = nil, nil, nil, nil
  end
  eq(after, before, "what is worn")
  local words = {}
  for _, fact in ipairs(facts) do
    words[fact.word] = true
  end
  assert(words.Kingdom and words.Clan and words.Ranked and words.Follows, "the rows of text")
  quiet(c)
end)

test("gui times puts the time before each line of the chat", function()
  local c = scene.busy()
  c.ready("chat")
  eq(c.last("chat", "lines").lines[1].time, nil)
  c.type("gui times on")
  c.advance(0)
  assert(c.last("chat", "lines").lines[1].time:find("^%d%d:%d%d$"))
  quiet(c)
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
  assert(card.finery.frame.still:find("frames/stars.png", 1, true) and card.finery.scene.still:find("scenes/earth.jpg", 1, true))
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

test("the player's own card leads to Your flair", function()
  local function button(c, board)
    for _, action in ipairs(c.last(board, "card").card.actions) do
      if action.text == "Your flair" then
        return action
      end
    end
  end
  local c = served()
  c.say("panels", "call", { id = row(c, "Bob").call })
  eq(button(c, "panels"), nil, "on somebody else's card")
  c.say("panels", "closeCard")
  c.say("panels", "call", { id = row(c, "Rowena").call })
  c.say("panels", "call", { id = button(c, "panels").call })
  eq(c.last("panels", "card").card, nil, "the card")
  eq(c.last("panels", "tabs").front, "flair")
  c.advance(0)
  eq({ status(c), count(c.gmcpSent, "Char.Look.Edit"), #c.sent }, { "Getting your flair.", 1, 0 })
  quiet(c)
end)

test("the player's own card has no way to a flair that the game does not have", function()
  local c = scene.busy()
  c.say("panels", "tab", { id = "players" })
  c.say("panels", "call", { id = find(c.last("panels", "view", "players").view.rows, "Rowena").call })
  local actions = c.last("panels", "card").card.actions
  eq({ #actions, actions[1].text }, { 1, "More" })
end)

test("an open card gets its way to Your flair when the service is turned on", function()
  local c = scene.signIn()
  c.receive("Game.Players.List", { { name = "rowena", id = rowena, race = "human", guild = "druid", level = 60, gender = "female" } })
  c.say("panels", "tab", { id = "players" })
  c.say("panels", "call", { id = row(c, "Rowena").call })
  eq(#c.last("panels", "card").card.actions, 1)
  c.receive("Char.Look.Info", { id = rowena, url = address })
  c.advance(0)
  eq(c.last("panels", "card").card.actions[1].text, "Your flair")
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

-- A line on a channel whose colors the game tells.
local function hearSet(c, setting, channel, talker, text, tag)
  c.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, tag = tag, setting = setting })
  c.advance(0)
  local lines = c.last("chat", "lines").lines
  return lines[#lines]
end

test("the first line with a setting asks for the colors, and gets them once they are here", function()
  local c = scene.signIn()
  c.receive("Char.Display.Values", scene.display("values"))
  hear(c, "chat", "jord", "{Chat} Jord: one", { "{Chat} ", "" })
  eq(count(c.gmcpSent, "Char.Display.List"), 0)
  eq(hearSet(c, "chat", "chat", "jord", "{Chat} Jord: two", { "{Chat} ", "" }).paint, nil)
  hearSet(c, "chat", "chat", "jord", "{Chat} Jord: three", { "{Chat} ", "" })
  eq(count(c.gmcpSent, "Char.Display.List"), 1)
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.advance(0)
  local lines = c.last("chat", "paint").lines
  eq({ #lines, lines[2].paint.night.words }, { 2, "#ffd700" }, "the line without a setting has none")
  quiet(c)
end)

test("the chat shows each channel in the player's colors, by day and by night", function()
  local c = scene.busy()
  c.receive("Char.Display.Update", { channels = { newbie = "bold lime", ["newbie brackets"] = "coral" } })
  local line = hearSet(c, "newbie", "newbie", "tam", "[Newbie Sir Tam] hi", { "[Newbie ", "]" })
  eq(line.paint.night, { words = "#00ff00", signs = "#ff8787" })
  eq(line.paint.day.words, "#0f7611")
  eq(line.pieces.before, { { text = "[", sign = true }, { text = "Newbie " }, { text = "Sir ", title = true } })
  eq(line.pieces.after, { { text = "]", sign = true } })
  eq({ line.before, line.who, line.after, line.text }, { "[Newbie Sir ", "Tam", "]", " hi" })
  quiet(c)
end)

test("a title is a part of the name, and so is a talker the game does not name", function()
  local c = scene.busy()
  local someone = hearSet(c, "newbie", "newbie", "", "[Newbie Someone] hi", { "[Newbie ", "]" })
  eq(someone.pieces, { before = { { text = "[", sign = true }, { text = "Newbie " }, { text = "Someone", title = true },
    { text = "]", sign = true } }, after = {} })
  eq({ someone.before, someone.text }, { "[Newbie Someone]", " hi" })
  local rina = hearSet(c, "guild", "druid", "rina", "Genin Rina > Druid >> hi", { "", " > Druid >>" })
  eq(rina.pieces, { before = { { text = "Genin ", title = true } }, after = { { text = " " }, { text = ">", sign = true },
    { text = " Druid " }, { text = ">>", sign = true } } })
  local notice = hearSet(c, "chat", "chat", "", "Chat Welcome!", { "Chat", "" })
  eq(notice.pieces.before, { { text = "Chat" } })
  quiet(c)
end)

test("the pieces of a tag are the words of the line, whatever the tag", function()
  local c = scene.busy()
  for _, one in ipairs({
    { "jord", "{Chat} Jord: hi", "{Chat} ", "" }, { "tam", "[Newbie Tam] hi", "[Newbie ", "]" },
    { "rina", "Rina <Kanbu> hi", "", " <Kanbu>" }, { "", "[Party] The party is disbanded.", "[Party]", "" },
    { "tam", "[Newbie Someone] Tam is here", "[Newbie ", "]" }, { "tam", "Newbie, Tam: hi", "Newbie, ", "" },
    { "", "{\195\169 x} y", "{\195\169 ", "}" }, { "", "Chat", "Chat", "" },
  }) do
    local line = hearSet(c, "newbie", "newbie", one[1], one[2], { one[3], one[4] })
    local joined = {}
    for _, side in ipairs({ "before", "after" }) do
      joined[side] = ""
      for _, piece in ipairs(line.pieces[side]) do
        joined[side] = joined[side] .. piece.text
      end
      eq(joined[side], line[side] or "", side .. " in " .. one[2])
    end
  end
  quiet(c)
end)

-- What the chat's page got since it had so many messages: "lines" adds or draws, "paint" only colors.
local function since(c, from)
  local made = {}
  for i = from + 1, #c.widgets.chat.messages do
    local message = c.widgets.chat.messages[i]
    if message.t == "lines" or message.t == "paint" then
      made[#made + 1] = (message.fresh and "all " or "") .. message.t .. " " .. #message.lines
    end
  end
  return made
end

test("the game's answer colors the lines where they stand, and the same colors again do nothing", function()
  local c = scene.signIn()
  c.receive("Char.Display.Values", scene.display("values"))
  hearSet(c, "chat", "chat", "jord", "{Chat} Jord: one", { "{Chat} ", "" })
  local from = #c.widgets.chat.messages
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.receive("Char.Display.Values", scene.display("values"))
  c.advance(0)
  eq(since(c, from), { "paint 1" })
  local painted, line = c.last("chat", "paint").lines[1], c.last("chat", "lines").lines[1]
  eq({ painted.id, painted.paint.night.words, painted.pieces.before[1] }, { line.id, "#ffd700", { text = "{", sign = true } })
  hearSet(c, "chat", "chat", "jord", "{Chat} Jord: two", { "{Chat} ", "" })
  from = #c.widgets.chat.messages
  c.disconnect()
  c.connect()
  c.receive("Char.Display.Values", scene.display("values"))
  hearSet(c, "chat", "chat", "jord", "{Chat} Jord: three", { "{Chat} ", "" })
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.receive("Char.Display.Values", scene.display("values"))
  c.advance(0)
  eq(since(c, from), { "lines 1", "paint 1" })
  quiet(c)
end)

test("a new color reaches the lines that are there, and a gag draws nothing again", function()
  local c = scene.busy()
  hearSet(c, "newbie", "newbie", "tam", "[Newbie Tam] hi", { "[Newbie ", "]" })
  c.receive("Char.Display.Update", { channels = { newbie = "coral" } })
  c.advance(0)
  local message = c.last("chat", "paint")
  eq({ #message.lines, message.lines[1].paint.night.words }, { 1, "#ff8787" })
  c.receive("Char.Display.Update", { gags = { hitting = 1 } })
  c.advance(0)
  assert(c.last("chat", "paint") == message, "drawn again for a gag")
  c.say("chat", "tab", { id = "tells" })
  c.say("chat", "tab", { id = "all" })
  local lines = c.last("chat", "lines").lines
  eq(lines[#lines].paint.night.words, "#ff8787")
  quiet(c)
end)

test("the colors of the chat stay when the connection ends", function()
  local c = scene.busy()
  local paint = hearSet(c, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" }).paint
  assert(paint, "no colors")
  local drawn = c.last("chat", "lines")
  c.disconnect()
  assert(c.last("chat", "lines") == drawn, "drawn again at the end")
  c.say("chat", "tab", { id = "tells" })
  c.say("chat", "tab", { id = "all" })
  local lines = c.last("chat", "lines").lines
  eq(lines[#lines].paint, paint)
  quiet(c)
end)

test("the two papers of the chat are those of the page", function()
  local file = assert(io.open("src/ui/page.css", "rb"))
  local css = file:read("*a")
  file:close()
  local GUI = scene.busy().world.StickMUD
  for mode, paper in pairs(GUI.chat.papers) do
    local block = css:match("#app%[data%-mode=" .. mode .. "%] (%b{})")
    eq(block:match("%-%-ink: (#%x+)"), paper.ink, mode)
    -- A line under the pointer lies on the raised one.
    for _, name in ipairs({ "field", "raised" }) do
      local ground = block:match("%-%-" .. name .. ": (#%x+)")
      for _, hex in ipairs({ "#ff0000", "#0000ff", "#00ff00", "#ffff00", "#ffffff", "#000000", "#808080" }) do
        local got = GUI.color.contrast(GUI.color.readable(hex, paper.ink, paper.field), ground)
        assert(got >= 4.5, string.format("%s by %s on %s: %.2f", hex, mode, name, got))
      end
    end
  end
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

test("a moment shows for three seconds, and the next one waits its turn", function()
  local c = scene.busy()
  c.receive("Game.Info", { event = "level" })
  c.receive("Game.Info", { event = "rank" })
  c.receive("Game.Info", { event = "rank" })
  c.receive("Game.Info", { event = "no such thing" })
  local shown = c.last("panels", "moment")
  eq({ shown.text, shown.icon }, { "You gained a level", "level" })
  eq(shown.speak, nil)
  c.advance(3)
  eq(c.last("panels", "moment").text, "You rose in rank")
  c.advance(3)
  eq(c.last("panels", "moment").text, nil)
  eq(c.announced, { "You gained a level", "You rose in rank" })
  quiet(c)
end)

test("a click takes the moment away, and the next one comes", function()
  local c = scene.busy()
  c.receive("Game.Info", { event = "level" })
  c.receive("Game.Info", { event = "boom" })
  c.advance(2)
  c.say("panels", "moment")
  eq(c.last("panels", "moment").text, "Boom!")
  c.advance(2)
  eq(c.last("panels", "moment").text, "Boom!", "the time of the first one ended the second")
  c.say("panels", "moment")
  eq(c.last("panels", "moment").text, nil)
  c.say("panels", "moment")
  eq(c.announced, { "You gained a level", "Boom!" })
  quiet(c)
end)

test("no more than five moments wait", function()
  local c = scene.busy()
  for _, event in ipairs({ "level", "rank", "rip", "boom", "zombie", "trooper", "turkey" }) do
    c.receive("Game.Info", { event = event })
  end
  c.advance(60)
  eq(#c.announced, 6)
  eq(c.announced[6], "A trooper falls")
end)

test("a moment shows in a window that is open, and is said also when none is", function()
  local c = scene.busy()
  c.close("panels")
  c.receive("Game.Info", { event = "level" })
  eq(c.last("panels", "moment"), nil)
  eq(c.last("chat", "moment").text, "You gained a level")
  c.close("chat")
  c.receive("Game.Info", { event = "boom" })
  local before = #c.widgets.chat.messages
  c.advance(3)
  eq(c.last("panels", "moment"), nil)
  eq(c.last("chat", "moment").text, nil, "the window that had it is told that it is over")
  eq(#c.widgets.chat.messages, before + 1)
  eq(c.announced, { "You gained a level", "Boom!" })
  quiet(c)
end)

test("a moment doesn't go to a window whose page has not started", function()
  local c = scene.busy({ noAnnounce = true })
  c.type("gui second on")
  c.close("panels")
  c.receive("Game.Info", { event = "level" })
  eq(c.last("chat", "moment"), { t = "moment", text = "You gained a level", icon = "level", speak = true })
  quiet(c)
end)

test("the second window may go while it shows a moment", function()
  local c = scene.busy()
  c.type("gui second on")
  c.ready("panels2")
  c.close("panels")
  c.receive("Game.Info", { event = "level" })
  eq(c.last("panels2", "moment").text, "You gained a level")
  c.type("gui second off")
  c.receive("Game.Info", { event = "boom" })
  c.advance(3)
  eq(c.last("chat", "moment").text, "Boom!")
  quiet(c)
end)

test("a MudForge without announce lets the page say it", function()
  local c = scene.busy({ noAnnounce = true })
  c.receive("Game.Info", { event = "level" })
  eq(c.last("panels", "moment").speak, true)
  quiet(c)
end)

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

test("brackets that follow their channel show its color, and can be made plain", function()
  local c, d = colors()
  d.click("page channels")
  d.click("fold channels brackets")
  local row = d.find("set channels brackets ring brackets")
  eq(row.says, "the channel's color")
  eq(row.look, { color = "#ff8787", back = "#000000", bold = true })
  eq(row.look, d.find("set channels ring").look)
  d.click("set channels brackets ring brackets")
  eq(d.now(), "Now: the channel's color")
  eq(d.view().blocks[2].look, { color = "#ff8787", back = "#000000", bold = true })
  d.click("The channel's own color")
  eq(d.sent(), { "\\colors channel ring brackets to normal" })
  c.receive("Char.Display.Update", { channels = { ["ring brackets"] = "plain" } })
  c.advance(0)
  eq(d.now(), "Now: no color or effects")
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
  eq(#again.echoed, before + 11)
  eq(again.last("panels", "look").size, 18)
  quiet(c)
  quiet(again)
end)

local function frameOf(c, name)
  local made, set = c.widgets[name].made.appearance or {}, c.appearances[name] or {}
  local bar, own = set.showTitleBar, set.ownChrome
  if bar == nil then bar = made.showTitleBar end
  if own == nil then own = made.ownChrome end
  return { bar = bar ~= false, own = own == true, page = c.last(name, "look").bare == true }
end
local withBar, without = { bar = true, own = false, page = false }, { bar = false, own = true, page = true }

test("the title bars go and come back, and the pages know", function()
  local c = scene.busy()
  c.type("gui second on")
  c.ready("panels2")
  for _, name in ipairs({ "panels", "panels2", "chat" }) do
    eq(frameOf(c, name), withBar, name)
  end
  c.type("gui titles off")
  for _, name in ipairs({ "panels", "panels2", "chat" }) do
    eq(frameOf(c, name), without, name)
  end
  eq({ c.appearances.vitals, c.last("vitals", "look").bare }, {}, "the vitals never have one")
  local again = client({ saved = c.saved })
  again.load()
  for _, name in ipairs({ "panels", "panels2", "chat" }) do
    eq(frameOf(again, name), without, name .. " after a restart")
  end
  eq(again.last("vitals", "look").bare, nil, "the vitals after a restart")
  eq(again.appearances, {}, "what a start sets over the player's own choices")
  c.type("gui titles on")
  for _, name in ipairs({ "panels", "panels2", "chat" }) do
    eq(frameOf(c, name), withBar, name)
  end
  quiet(c)
  quiet(again)
end)

test("gui titles also undoes what the player set in a window's own settings", function()
  local c = scene.busy()
  c.type("gui titles off")
  c.appearances.panels.showTitleBar = true
  c.type("gui titles off")
  eq(frameOf(c, "panels"), without)
  c.type("gui titles on")
  c.appearances.chat.showTitleBar = false
  c.type("gui titles on")
  eq(frameOf(c, "chat"), withBar)
  quiet(c)
end)

test("a second window keeps the title bar that the player chose for it", function()
  local c = scene.busy()
  c.type("gui second on")
  c.appearances.panels2 = { showTitleBar = false }
  c.type("gui second off")
  c.type("gui second on")
  eq(c.appearances.panels2, { showTitleBar = false })
  quiet(c)
end)

test("a second window that was away gets the title bar of the others", function()
  local c = scene.busy()
  c.type("gui second on")
  c.ready("panels2")
  c.type("gui titles off")
  c.type("gui second off")
  c.type("gui titles on")
  c.type("gui second on")
  c.ready("panels2")
  eq(frameOf(c, "panels2"), withBar)
  -- The same command again, after a choice of the player, and with a restart in between.
  c.appearances.panels2.showTitleBar = false
  c.type("gui second off")
  c.type("gui titles on")
  local again = client({ saved = c.saved })
  again.load()
  again.appearances.panels2 = c.appearances.panels2
  again.type("gui second on")
  again.ready("panels2")
  eq(frameOf(again, "panels2"), withBar, "after a command that changed nothing else")
  again.appearances.panels2.showTitleBar = false
  again.type("gui second off")
  again.type("gui second on")
  eq(again.appearances.panels2.showTitleBar, false, "the player's choice after that")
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

-- The blocks of the panel Settings, and what in them has a key.
local function options(c, name)
  return c.last(name or "panels", "view", "settings").view.blocks
end
local function option(c, key, name)
  for _, block in ipairs(options(c, name)) do
    for _, one in ipairs(block.picks or { block }) do
      if one.key == key then
        return one
      end
    end
  end
end
local function open(c)
  c.type("gui settings")
  c.advance(0)
end
local function set(c, key, name)
  c.say(name or "panels", "call", { id = assert(option(c, key, name), "nothing has the key " .. key).call })
end

test("the panel Settings has a button for what the gui commands do", function()
  local c = scene.busy()
  open(c)
  eq({ option(c, "theme night").chosen, option(c, "theme day").chosen }, { true, false })
  set(c, "theme day")
  eq({ c.last("panels", "look").mode, option(c, "theme day").chosen }, { "day", true })
  set(c, "text larger")
  eq(c.last("panels", "look").size, 15)
  set(c, "times on")
  set(c, "titles off")
  eq({ c.saved.settings.times, c.saved.settings.titles }, { true, false })
  c.close("chat")
  set(c, "show")
  eq(c.widgets.chat.visible, true)
  set(c, "map")
  assert(c.echoed[#c.echoed]:find("Map Style, and choose", 1, true))
  set(c, "open colors")
  assert(c.last("panels", "view", "display"))
  quiet(c)
end)

test("what a client can't do has no button in Settings, and no tip", function()
  local c = client()
  c.load()
  for _, key in ipairs({ "titleBars", "closes", "landscape" }) do
    eq(c.world.StickMUD.client[key], true, key)
    c.world.StickMUD.client[key] = false
  end
  c.connect()
  c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  c.receive("Room.Info", fixtures["Room.Info"])
  open(c)
  eq({ option(c, "titles on"), option(c, "show"), option(c, "map") }, {})
  assert(option(c, "second on") and option(c, "theme day") and option(c, "open colors"))
  for _, block in ipairs(options(c)) do
    assert(block.text ~= "The game's window says how to turn it on.", "the hint of the map stands alone")
  end
  c.advance(60)
  eq(tips(c), 0)
  quiet(c)
end)

test("the text stops at its smallest and largest size", function()
  local c = scene.busy({ saved = { settings = { textSize = 24 } } })
  open(c)
  eq({ option(c, "text larger").off, option(c, "text smaller").off }, { true, nil })
  set(c, "text larger")
  eq(c.last("panels", "look").size, 24)
  c.type("gui text 11")
  eq({ option(c, "text smaller").off, option(c, "text larger").off }, { true, nil })
  set(c, "text smaller")
  eq(c.last("panels", "look").size, 11)
end)

test("two quick clicks change the size of the text twice", function()
  local c = scene.busy()
  open(c)
  for key, size in pairs({ ["text larger"] = 16, ["text smaller"] = 12 }) do
    c.type("gui text 14")
    c.advance(0)
    local click = { id = option(c, key).call }
    c.say("panels", "call", click)
    c.say("panels", "call", click)
    eq(c.last("panels", "look").size, size)
  end
end)

test("the second window can be turned off from itself", function()
  local c = scene.busy()
  open(c)
  set(c, "second on")
  c.ready("panels2")
  c.say("panels2", "tab", { id = "settings" })
  set(c, "second off", "panels2")
  eq(c.widgets.panels2, nil)
  eq(option(c, "second off").chosen, true)
  c.advance(60)
  quiet(c)
end)

test("the colors of the game's text open in the window where their button was pressed", function()
  local c = scene.busy({ saved = { settings = { second = true } } })
  c.ready("panels2")
  c.say("panels2", "tab", { id = "settings" })
  c.advance(0)
  set(c, "open colors", "panels2")
  c.advance(0)
  assert(c.last("panels2", "view", "display"), "not in the second window")
  eq(c.last("panels", "view", "display"), nil)
  quiet(c)
end)

test("a setting that is typed shows in the panel", function()
  local c = scene.busy()
  open(c)
  c.type("gui times on")
  eq(option(c, "times on").chosen, true)
end)

test("a button for a channel sends its command, and the panel says what was pressed", function()
  -- The tip about the map has come already, as it draws this panel once more.
  local c = scene.busy({ saved = { settings = { webTip = true, mapTip = true } } })
  c.receive("Comm.Channel.List", { { name = "chat", caption = "Chat <b>for all</b>", command = "chat" },
    { name = "broadcast", caption = "News (listen only, always on)", command = "broadcast" },
    { name = "no good", caption = "No", command = "no" } })
  open(c)
  set(c, "page channels")
  local rows = {}
  for _, block in ipairs(options(c)) do
    if block.kind == "setting" then
      rows[#rows + 1] = { block.name, block.note, #(block.picks or {}) }
    end
  end
  eq(rows, { { "Chat", "Chat <b>for all</b>", 2 }, { "Broadcast", "News (listen only, always on)", 0 } })
  set(c, "chat_off")
  eq(c.sent[#c.sent], "\\channel chat off")
  eq(c.echoed[#c.echoed], "> channel chat off")
  eq(options(c)[2].note, "Chat <b>for all</b>. Turned off just now")
  -- A new drawing would have a screen reader say the button again each time.
  local function drawings()
    local views = 0
    for _, message in ipairs(c.widgets.panels.messages) do
      views = views + (message.t == "view" and 1 or 0)
    end
    return views
  end
  local before = drawings()
  c.advance(90)
  eq(c.last("panels", "values").values[options(c)[2].key], "Chat <b>for all</b>. Turned off 1 min ago")
  eq(drawings(), before, "drawn again")
  set(c, "page window")
  local sent = #c.widgets.panels.messages
  c.advance(90)
  eq(#c.widgets.panels.messages, sent, "messages for a page without notes")
  set(c, "page channels")
  c.disconnect()
  c.connect()
  c.receive("Comm.Channel.List", { { name = "chat", caption = "Chat", command = "chat" } })
  c.advance(0)
  eq(options(c)[2].note, "Chat", "another connection knows nothing of it")
  quiet(c)
end)

test("each kind of sound has its buttons", function()
  local c = scene.busy()
  open(c)
  set(c, "page sound")
  for key, command in pairs({ off = "media off", ambience_on = "media ambience on", combat_mute = "media mute combat",
    world_unmute = "media unmute world", commands = "media" }) do
    set(c, key)
    eq(c.sent[#c.sent], "\\" .. command)
  end
  eq(options(c)[#options(c)].text, c.world.StickMUD.client.sound)
  quiet(c)
end)

test("a hunt's target with an area shows in Events", function()
  local c = scene.signIn()
  c.say("panels", "tab", { id = "events" })
  c.receive("Game.Events.Start", { type = 1, end_time = os.time() + 3000, start_time = os.time() - 10, name = "Solo Hunt", id = "SOLOHUNT" })
  c.receive("Game.Events.Target", fixtures["Game.Events.Target"])
  c.advance(0)
  assert(show(c.last("panels", "view", "events")):find("Black leather belt", 1, true))
  quiet(c)
end)

test("the texts about MudForge are the ones its players know", function()
  local told = scene.signIn().world.StickMUD.client
  eq(told.connects, "To show them, MudForge asks whether StickMUD may connect to supporters.stickmud.com. Choose Always Allow.")
  eq(told.links, "Your links can't be colored here, because MudForge did not say that it shows links.")
  eq(told.sound, "MudForge's own speaker icon turns all sound off at once. What is playing is in its settings, under Audio.")
end)

test("without a player nothing is sent, and the panel claims nothing", function()
  local c = scene.busy()
  open(c)
  set(c, "page sound")
  local call, sent = option(c, "off").call, #c.sent
  c.disconnect()
  eq(options(c)[2], { kind = "words", text = "You can change the game's sound when you are signed in." })
  c.say("panels", "call", { id = call })
  eq(#c.sent, sent)
  assert(c.echoed[#c.echoed]:find("^Not sent%. "), c.echoed[#c.echoed])
  set(c, "page channels")
  eq(options(c)[2], { kind = "words", text = "Your channels arrive when you sign in." })
  quiet(c)
end)

test("an accent goes to every window, and gold is the one to start with", function()
  local c = scene.busy()
  eq(c.last("panels", "look").accent, nil)
  open(c)
  eq(option(c, "accent or").chosen, true)
  set(c, "accent water")
  eq({ c.last("panels", "look").accent, c.last("chat", "look").accent }, { "water", "water" })
  eq(option(c, "accent water").chosen, true)
  c.type("gui accent gold")
  eq(c.last("panels", "look").accent, nil)
  c.type("gui accent wind")
  eq(c.saved.settings.accent, "wind")
  c.type("gui accent plaid")
  eq(c.saved.settings.accent, "wind")
  c = scene.busy({ saved = { settings = { accent = "plaid" } } })
  eq(c.last("panels", "look").accent, nil)
  open(c)
  eq(option(c, "accent or").chosen, true, "gold shows as the one")
end)

test("Auto follows the realm, and sends nothing while it stays the same", function()
  local c = scene.busy({ saved = { settings = { accent = "auto" } } })
  local state = c.world.StickMUD.state
  local function walk(realm)
    state.room.realm = realm
    local before = #c.widgets.chat.messages
    c.world.StickMUD.bus.emit("room")
    c.advance(0)
    return { c.last("chat", "look").accent or "gold", #c.widgets.chat.messages - before }
  end
  walk(nil)
  eq(walk("fire"), { "fire", 1 })
  eq(walk("fire"), { "fire", 0 })
  eq(walk(nil), { "gold", 1 })
  walk("earth")
  c.type("gui accent gold")
  eq(walk("fire"), { "gold", 0 })
end)

test("each accent can be read where it is used, by day and by night", function()
  local file = assert(io.open("src/ui/page.css", "rb"))
  local css = file:read("*a")
  file:close()
  local contrast = scene.busy().world.StickMUD.color.contrast
  assert(css:find("#tabs button[aria-selected=true]:focus-visible, .strong:focus-visible, .acts button:hover:focus-visible "
    .. "{ outline-color: var(--accent-ink); }", 1, true), "the ring of the keyboard focus on a fill")
  for _, name in ipairs({ "fire", "water", "earth", "wind", "spirit" }) do
    local rule = assert(css:match("#app%[data%-accent=" .. name .. "%] (%b{})"), name)
    assert(rule:find("--accent: var(--" .. name .. ")", 1, true), rule)
    assert(rule:find("--accent-fill: var(--" .. name .. "-fill)", 1, true), rule)
    local fill, ink = css:match("%-%-" .. name .. "%-fill: (#%x+)"), rule:match("%-%-accent%-ink: (#%x+)")
    assert(contrast(fill, ink) >= 4.5, name .. " fill")
    for _, mode in ipairs({ "day", "night" }) do
      local block = css:match("#app%[data%-mode=" .. mode .. "%] (%b{})")
      for _, ground in ipairs({ "field", "raised" }) do
        assert(contrast(block:match("%-%-" .. name .. ": (#%x+)"), block:match("%-%-" .. ground .. ": (#%x+)")) >= 4.5,
          name .. " by " .. mode .. " on " .. ground)
      end
    end
  end
end)

test("Your flair leads to what each tier adds, and back", function()
  local c = trying()
  press(c, "see tiers")
  local rows = {}
  for _, block in ipairs(flair(c)) do
    if block.kind == "setting" then
      rows[#rows + 1] = { block.name, block.note }
    end
  end
  eq(rows, { { "Friend", "A 5\" heart." }, { "Patron", "A frame." } })
  eq(flair(c)[2].text, "Thank you for supporting StickMUD. Your tier is Friend.")
  press(c, "back")
  assert(part(c, "wear"), "not back in Your flair")
  local view = c.last("panels", "view", "flair").view
  eq({ view.focus, view.keep }, { "see tiers", true }, "back to the button that led there")
  press(c, "fold card")
  view = c.last("panels", "view", "flair").view
  eq({ view.focus, view.keep }, {}, "a drawing after that")
  c = trying({ tier = "none" })
  press(c, "see tiers")
  assert(flair(c)[2].text:find("^StickMUD is free"), flair(c)[2].text)
  quiet(c)
end)

test("a way to support the game puts its link in the game's window", function()
  for _, older in ipairs({ false, true }) do
    local c = trying(nil, { noHyperlink = older })
    press(c, "see tiers")
    eq(status(c), "")
    press(c, "support https://www.patreon.com/example")
    eq(c.echoed[#c.echoed], "Support on Patreon: https://www.patreon.com/example")
    eq(c.links[1], not older and { "[Open it in your browser]", "https://www.patreon.com/example",
      { hint = "https://www.patreon.com/example" } } or nil)
    eq(status(c), older and "Copy the address of Patreon into your browser."
      or "The link to Patreon is in the game's window now. Click it there.")
    press(c, "back")
    press(c, "see tiers")
    eq(status(c), "", "a sentence of the visit before")
    quiet(c)
  end
end)

test("the page of the tiers goes with the connection, and Your flair is in front the next time", function()
  local c = trying()
  press(c, "see tiers")
  c.disconnect()
  eq(part(c, "back"), nil)
  eq(flair(c)[1].kind, "words")
  c.connect()
  c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  c.receive("Char.Status", scene.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena" }))
  c.receive("Char.Look.Info", { id = rowena, url = address })
  c.advance(3)
  pass(c)
  for _ = 1, 3 do
    local url = c.http[#c.http].url
    answer(c, url:find("/tiers$") and tiers or url:find("/look$") and own() or dressed)
    c.advance(3)
  end
  assert(part(c, "wear"), "the same player again, and not in Your flair")
  quiet(c)
  c = trying()
  press(c, "see tiers")
  c.say("panels", "tab", { id = "room" })
  c.say("panels", "tab", { id = "flair" })
  eq(part(c, "back"), nil)
  quiet(c)
end)

local function decoded(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return require("json").decode(text)
end

test("every feature of the Mudlet interface has an answer, and no answer is left over", function()
  local wanted, got = {}, {}
  for id in pairs(decoded("src/shared/features.json")) do
    wanted[id] = true
  end
  for id in pairs(decoded("features.json").answers) do
    got[id] = true
  end
  eq(got, wanted)
end)

test("each answer has what it needs, and the tests it names are there", function()
  local file, names = assert(io.open("tests/run.lua", "rb")), {}
  for name in file:read("*a"):gmatch('\ntest%("([^"\n]*)"') do
    names[name] = true
  end
  file:close()
  local function check(id, one, must)
    assert(one.tests and one.tests[1] or not must, id .. " names no test")
    for _, name in ipairs(one.tests or {}) do
      assert(names[name], id .. " names a test that is not there: " .. name)
    end
  end
  local needs = { yes = {}, own = { "how" }, no = { "why" }, owed = {}, open = {} }
  local list = decoded("features.json")
  for id, one in pairs(list.answers) do
    for _, key in ipairs(assert(needs[one.is], id .. " has no answer that we know")) do
      assert(type(one[key]) == "string" and one[key] ~= "", id .. " lacks " .. key)
    end
    check(id, one, one.is == "yes")
  end
  for id, one in pairs(list.own) do
    for _, key in ipairs({ "what", "why" }) do
      assert(type(one[key]) == "string" and one[key] ~= "", id .. " lacks " .. key)
    end
    check(id, one, true)
    eq(list.answers[id], nil, id)
  end
end)

test("BeipMU's answers are about features that exist, and none names MudForge", function()
  local shared, mine, beipmu = decoded("src/shared/features.json"), decoded("features.json"), decoded("beipmu/features.json")
  local needs = { yes = {}, own = { "how" }, no = { "why" }, owed = {}, open = {} }
  for id, one in pairs(beipmu.answers) do
    assert(shared[id] or mine.own[id], "no feature is called " .. id)
    for _, key in ipairs(assert(needs[one.is], id .. " has no answer that we know")) do
      assert(type(one[key]) == "string" and one[key] ~= "", id .. " lacks " .. key)
    end
  end
  for id, one in pairs(beipmu.own) do
    assert(not shared[id] and not mine.own[id] and one.what and one.why, id)
  end
  for _, part in pairs(beipmu) do
    for id, one in pairs(part) do
      assert(not show(one):find("MudForge", 1, true), id .. " names MudForge")
    end
  end
  for _, part in pairs(mine) do
    for id, one in pairs(part) do
      assert(beipmu.answers[id] or not ((one.how or "") .. (one.why or "")):find("MudForge", 1, true), id .. " needs an answer")
    end
  end
end)

test("each panel and each gui command belongs to one feature", function()
  local c = scene.busy()
  local wanted, got = { panels = {}, commands = {} }, { panels = {}, commands = {} }
  for _, id in ipairs(c.world.StickMUD.panels.order) do
    wanted.panels[id] = 1
  end
  for _, alias in ipairs(c.aliases) do
    local words = assert(alias.pattern:match("^%^gui %(?([%a|]+)"), alias.pattern)
    for word in words:gmatch("%a+") do
      wanted.commands["gui " .. word] = 1
    end
  end
  local list = decoded("features.json")
  for _, features in pairs({ list.answers, list.own }) do
    for _, one in pairs(features) do
      for kind, count in pairs(got) do
        for _, name in ipairs(one[kind] or {}) do
          count[name] = (count[name] or 0) + 1
        end
      end
    end
  end
  eq(got, wanted)
end)

-- ---- Only in BeipMU ----------------------------------------------------------------------------------------------

if onBeipmu then
  test("party data arrives as Group.Info", function()
    local function party(name)
      local c = scene.signIn()
      c.say("panels", "tab", { id = "party" })
      c.receive(name, fixtures["Group"])
      c.advance(0)
      return show(c.last("panels", "view", "party").view)
    end
    eq(party("Group.Info"), party("Group"))
    assert(party("Group.Info") ~= party("Char.Other"))
  end)

  test("nothing that the panels say names MudForge", function()
    local c = scene.busy()
    for _, id in ipairs(c.world.StickMUD.panels.order) do
      c.say("panels", "tab", { id = id })
      local said = show(c.last("panels", "view", id))
      assert(not said:find("MudForge", 1, true), id .. ": " .. said)
    end
    c.say("panels", "tab", { id = "settings" })
    for _, page in ipairs({ "channels", "sound", "window" }) do
      set(c, "page " .. page)
      assert(not show(options(c)):find("MudForge", 1, true), page)
    end
  end)

  test("the panel Settings has only what works in BeipMU", function()
    local c = scene.busy()
    open(c)
    eq({ option(c, "titles on"), option(c, "show"), option(c, "map") }, {})
    set(c, "theme day")
    set(c, "text larger")
    set(c, "times on")
    set(c, "second on")
    eq({ c.last("panels", "look").mode, c.last("panels", "look").size }, { "day", 15 })
    eq({ c.saved.settings.times, c.widgets.panels2 ~= nil }, { true, true })
    set(c, "open colors")
    assert(c.last("panels", "view", "display"))
    c.advance(60)
    eq(tips(c), 0)
    quiet(c)
  end)

  test("a command may go only after the sign-in", function()
    local c = client()
    c.load()
    c.connect()
    eq(c.why(), "You are not signed in.")
    c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
    eq(c.why(), "")
    c.disconnect()
    eq(c.why(), "You are not signed in.")
  end)

  test("moments show one after the other, and the page says them", function()
    local c = scene.busy()
    c.receive("Game.Info", { event = "level" })
    c.receive("Game.Info", { event = "boom" })
    eq(c.last("panels", "moment"), { t = "moment", text = "You gained a level", icon = "level", speak = true })
    c.advance(3)
    eq({ c.last("panels", "moment").text, c.last("panels", "moment").speak }, { "Boom!", true })
    c.say("panels", "moment")
    eq(c.last("panels", "moment").text, nil)
    quiet(c)
  end)

  test("a way to support the game puts its address in the game's window, where BeipMU makes a link of it", function()
    local c = trying()
    press(c, "see tiers")
    press(c, "support https://www.patreon.com/example")
    eq(c.echoed[#c.echoed], "[Open it in your browser] https://www.patreon.com/example")
    eq(status(c), "The link to Patreon is in the game's window now. Click it there.")
    quiet(c)
  end)

  test("a second answer to one request is ignored", function()
    local c = served()
    answer(c, dressed)
    answer(c, dressed)
    eq(row(c, "Bob").heart, true)
    quiet(c)
  end)

  test("an error in one handler is told, and the others go on", function()
    local c = scene.signIn()
    local heard = 0
    c.world.registerAnonymousEventHandler("gmcp.Char.Other", function() error("broken") end)
    c.world.registerAnonymousEventHandler("gmcp.Char.Other", function() heard = heard + 1 end)
    c.receive("Char.Other", {})
    eq({ heard, #c.logged }, { 1, 1 })
    assert(c.logged[1]:find("broken", 1, true), c.logged[1])
  end)
end

for name in pairs(leftOut) do
  failed = failed + 1
  print("FAILED no test has this name, which is to be left out: " .. name)
end
print(string.format("%d passed, %d failed", passed, failed) .. (left > 0 and ", " .. left .. " left out" or ""))
os.exit(failed == 0 and 0 or 1)

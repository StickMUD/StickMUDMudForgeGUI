-- A player in the middle of a session, as the game would tell it.
local fixtures = require("fixtures")
local client = require("client")
local scene = {}

function scene.copy(value, changes)
  local made = {}
  for key, one in pairs(value) do
    made[key] = type(one) == "table" and scene.copy(one) or one
  end
  for key, one in pairs(changes or {}) do
    made[key] = one
  end
  return made
end

-- What the game really sent to a new character: "catalog" or "values" of Char.Display.
function scene.display(name)
  local file = assert(io.open("tests/display/" .. name .. ".json", "rb"))
  local text = file:read("*a")
  file:close()
  return require("json").decode(text)
end

function scene.thing(number, name, attrib)
  return { icon = 0, id = string.format("%040x", number), attrib = attrib, name = name }
end

function scene.signIn(options)
  local c = client(options)
  c.load()
  c.connect()
  c.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  c.receive("Char.Status", scene.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena", race = "human",
    gender = "female", level = 60, class = "druid", title = "the Keeper of Oaks", helmet = "Yes", cloak = "Yes",
    boots = "Damaged", ring = "Yes", hunger = "Yes", xp = 939000000, nl = 40000000, qp = 1310 }))
  c.receive("Char.Vitals", { hp = 212, maxhp = 480, sp = 301, maxsp = 340, fp = 60, maxfp = 300, enemy = "Swamp troll",
    enemyhealth = "in bad shape", nl = 40000000 })
  c.receive("Char.Stats", { str = 21, dex = 30, con = 24, int = 18 })
  c.receive("Char.MaxStats", { maxstr = 24, maxdex = 28, maxcon = 24, maxint = 18 })
  c.advance(0)
  return c
end

function scene.busy(options)
  local c = scene.signIn(options)
  c.receive("Room.Info", scene.copy(fixtures["Room.Info"]))
  c.receive("Room.Players", { { name = "bob", fullname = "Bob the Archmage" } })
  c.receive("Char.Items.List", { location = "room", items = { scene.thing(1, "Swamp troll", "m"), scene.thing(2, "A torch", "t"),
    scene.thing(3, "A torch", "t"), scene.thing(4, "An oak <chest>", "c") } })
  c.receive("Char.Items.List", { location = "inv", items = { scene.thing(11, "A leather sack", "c"),
    scene.thing(12, "An oak staff", "l"), scene.thing(13, "A green cloak", "w"), scene.thing(14, "A loaf of bread", "t") } })
  local players = scene.copy(fixtures.players60)
  players[#players + 1] = { name = "rowena", race = "human", guild = "druid", level = 60, gender = "female", coder = 0,
    afk = 0, opt_in_pk = 0, exprate_hour = 0 }
  players[#players + 1] = scene.copy({ name = "bob", race = "elf", guild = "mage", level = 88, gender = "male", coder = 0,
    afk = 1, opt_in_pk = 1, exprate_hour = 0 }, fixtures.flair)
  c.receive("Game.Players.List", players)
  c.receive("Char.Afflictions.List", { { id = string.format("%040x", 91), name = "poisoned", desc = "It burns.",
    cure = "Drink an antidote.", time = 95, type = "effect" } })
  c.receive("Char.Defenses.List", { { id = string.format("%040x", 92), name = "barkskin", desc = "Your skin is bark." } })
  c.receive("Char.Abilities.Add", { name = "thornward", monitor = { id = string.format("%040x", 93), expires = 300, warn = 0 } })
  c.receive("Group", scene.copy(fixtures["Group"], { groupname = "The Lanternwrights" }))
  c.receive("Char.Help.List", fixtures["Char.Help.List"])
  c.receive("Char.Guild.Help.List", fixtures["Char.Guild.Help.List"])
  c.receive("Char.Training.List", fixtures["Char.Training.List"])
  c.receive("Char.Session.Training", fixtures["Char.Session.Training"])
  c.receive("Char.Display.Values", scene.display("values"))
  c.receive("Char.Display.Catalog", scene.display("catalog"))
  c.receive("Game.Events.List", fixtures["Game.Events.List"])
  c.receive("Game.Events.Active", fixtures["Game.Events.Active"])
  c.receive("Game.Events.Upcoming", fixtures["Game.Events.Upcoming"])
  c.receive("Comm.Channel.List", { { name = "chat", caption = "Chat", command = "chat" },
    { name = "Tell", caption = "Tell", command = "tell" } })
  c.receive("Comm.Channel.Text", fixtures["Comm.Channel.Text"])
  c.receive("Comm.Channel.Text", { text = "{CHAT} Bob: is <b>anyone</b> up for the swamp?", talker = "Bob", channel = "chat" })
  c.receive("Comm.Channel.Text", { text = "Bob tells you: bring an antidote", talker = "Bob", channel = "Tell" })
  c.advance(0)
  return c
end

return scene

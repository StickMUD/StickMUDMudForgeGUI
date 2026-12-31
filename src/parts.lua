-- Stands in for the widgets of the Mudlet GUI, so that its panels run here unchanged. A panel hands its rows to a list,
-- and view() makes of them what the page draws. Where things go is up to the page, so placing them does nothing.
StickMUD.parts = StickMUD.parts or {}

local parts = StickMUD.parts
local boards, panels, settings = StickMUD.boards, StickMUD.panels, StickMUD.settings

local art = "@ART@"

local races = {}
for _, race in ipairs({
  "aasimar", "dark elf", "deep gnome", "duergar", "dwarf", "elf", "firbolg", "giant", "gnoll", "gnome", "goblin",
  "half-elf", "half-ogre", "half-orc", "hobbit", "hobgoblin", "human", "illithid", "ogre", "orc", "tiefling", "troll",
}) do
  races[race] = race:gsub(" ", "-")
end

local colors = { gold = true, fire = true, water = true, earth = true, spirit = true }
-- What supporters can put around a card. An edge may end after any whole "step", in points, and a sweep goes "up" or else
-- across.
local themes = { wildfire = { step = 12 }, riptide = { step = 20, up = true }, wildwood = { step = 20 },
  gale = { step = 15 }, starfall = { step = 15 }, winter = { step = 15 }, warlord = { step = 15 }, bones = { step = 15 },
  clockwork = { step = 20 }, harlequin = { step = 20 } }
for name in pairs(themes) do
  colors[name] = true
end
-- Which part of a scene shows of what is too high for the card, from 0 for the top to 1. Then a point of the picture,
-- how much of what moves there is left of it and below it on the card, and how far down the scene has to be in sight.
local scenes = {
  fire = { sight = 0.15, at = { 503, 72, 150, 40, 0 } }, water = { sight = 0.5, at = { 525, 331, 72, 18, 377 } },
  earth = { sight = 0.1, at = { 620, 112, 6, 4, 0 } }, wind = { sight = 0.1, at = { 640, 110, 84, 24, 0 } },
  spirit = { sight = 0.4, at = { 591, 229, 68, 14, 270 } },
}

-- ---- Pictures ---------------------------------------------------------------------------------------------------

-- Nil for a race without a portrait.
function parts.portraitPath(race, gender)
  local file = races[tostring(race):lower()]
  local suffix = tostring(gender):lower() == "female" and "-female.png" or "-male.png"
  return file and art .. "races/" .. file .. suffix or nil
end

function parts.bannerPath(realm)
  return realm ~= "none" and art .. "banners/" .. realm .. "-" .. settings.get("theme") .. ".png" or nil
end

function parts.scenePath(realm)
  return realm ~= "none" and art .. "scenes/" .. realm .. ".jpg" or nil
end

function parts.framePath(name)
  return name ~= "none" and art .. "frames/" .. name .. ".png" or nil
end

function parts.crestPath(name)
  return themes[name] and art .. "themes/" .. name .. "-crest@2x.png" or nil
end

-- For the kind "scene" what moves over the still scene, for "frame" the whole frame.
local function movingPath(kind, name)
  return string.format("%smovement/%s-%s@2x.gif", art, kind, name)
end

-- What the page needs to dress a card in a flair.
function parts.finery(flair)
  local moves = flair.movement == "on"
  local edge, sweep, scene, frame = themes[flair.edge], themes[flair.sweep], scenes[flair.scene], flair.frame
  frame = frame and frame ~= "none" and frame or nil
  return {
    moves = moves or nil,
    frame = frame and { still = parts.framePath(frame), moving = moves and movingPath("frame", frame) or nil } or nil,
    scene = scene and { still = parts.scenePath(flair.scene), moving = moves and movingPath("scene", flair.scene) or nil,
      sight = scene.sight, at = scene.at } or nil,
    edge = edge and { path = art .. "themes/" .. flair.edge .. "-", step = edge.step } or nil,
    crest = parts.crestPath(flair.crest),
    sweep = moves and sweep and { path = art .. "themes/" .. flair.sweep .. "-", up = sweep.up } or nil,
  }
end

function parts.nameToken(name)
  return colors[name] and name or nil
end

-- What a word for a choice is written in: the color or the theme that it is about.
function parts.tintOf(name)
  return (colors[name] or name == "wind") and name or nil
end

function parts.nth(rank)
  local last = rank % 100 >= 11 and rank % 100 <= 13 and 0 or rank % 10
  return string.format("%d%s", rank, last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th")
end

-- ---- What the page does by itself -------------------------------------------------------------------------------

local function nothing()
end

parts.place, parts.tip, parts.write, parts.style, parts.click = nothing, nothing, nothing, nothing, nothing

function parts.width()
  return 0
end

function parts.label()
  return {}
end

parts.icon = parts.label

function parts.shown(part, shown)
  part.hidden = not shown
end

function parts.button(box, _, options)
  local button = { hidden = false, options = options }
  box.buttons = box.buttons or {}
  box.buttons[options.id] = button
  return button
end

function parts.confirm(question, word, fn)
  boards.confirm(question, word, fn)
end

-- ---- What the page draws ----------------------------------------------------------------------------------------

function parts.list(box, options)
  local list = { rows = {}, empty = options.empty }
  function list.set(rows)
    list.rows = rows
  end
  function list.values(values)
    panels.values(box.def, values)
  end
  box.list = list
  return list
end

function parts.input(box, _, _, options)
  local input = { text = "", options = options, setSize = nothing }
  function input.typed()
    return input.text
  end
  function input.clear()
    input.text = ""
  end
  function input.enter(text)
    input.text = text
    options.onEnter(text)
    panels.refresh(box.def.id)
  end
  box.input, box.def.input = input, input
  return input
end

-- The pages that a text of the game's help names: "!!topic!!" and "{{words;help guild topic}}".
local function linksIn(text)
  local names = {}
  for name in text:gmatch("!!([^!\n]+)!!") do
    names[#names + 1] = name
  end
  for name in text:gmatch("{{[^;}]+;help guild ([^;}]+)") do
    names[#names + 1] = name
  end
  return names
end

function parts.page(box)
  local page = { fit = nothing }
  function page.set(text, title, known)
    page.text, page.waiting, page.title, page.links = text, nil, title, known(linksIn(text))
  end
  function page.wait(words)
    page.text, page.waiting, page.links = nil, words, {}
  end
  box.page = page
  return page
end

local function action(def, one)
  return { text = one.text, tip = one.tip, mark = one.mark, call = one.onClick and boards.call(def, one.onClick) or nil }
end

function parts.row(def, one)
  local actions = {}
  for _, made in ipairs(one.actions or {}) do
    actions[#actions + 1] = action(def, made)
  end
  return { key = one.key, text = one.text, note = one.note, right = one.right, icon = one.icon,
    tint = one.iconToken, name = one.name, tip = one.tip, heading = one.heading, indent = one.indent, dim = one.dim,
    portrait = one.portrait, person = one.framed ~= nil and not one.portrait or nil, framed = one.framed or nil, banner = one.banner,
    moves = one.moves or nil, color = one.textToken, tag = one.tag, heart = one.heart or nil, actions = actions[1] and actions or nil,
    call = one.onClick and boards.call(def, one.onClick) or nil }
end

-- What a panel shows after its draw().
function parts.view(def)
  local box = def.box
  if box.page and box.list.hidden then
    local links = {}
    for _, link in ipairs(box.page.links or {}) do
      links[#links + 1] = action(def, link)
    end
    return { kind = "page", text = box.page.text, waiting = box.page.waiting, title = box.page.title, links = links,
      back = boards.call(def, box.buttons.back.options.onClick) }
  end
  local rows = {}
  for i, one in ipairs(box.list.rows) do
    rows[i] = parts.row(def, one)
  end
  local view = { kind = "list", rows = rows, empty = box.list.empty }
  if box.input and not box.input.hidden then
    view.input = { hint = box.input.options.hint, name = box.input.options.name, value = box.input.text }
  end
  if def.id == "room" then
    view.room = parts.room(def)
  elseif def.id == "players" then
    view.notice = parts.notice(def, true)
  end
  return view
end

-- What the connection to the supporter service is for, and the button that lets it begin. Nil when there is nothing to
-- ask. With declines there is a button too that takes the question away.
function parts.notice(def, declines)
  local settings = StickMUD.settings
  if StickMUD.compat.mayConnect() or not StickMUD.looks.active() or declines and settings.get("noLooks") then
    return nil
  end
  local buttons = { { text = "Show them", strong = true, call = boards.call(def, StickMUD.compat.connect) } }
  if declines then
    buttons[2] = { text = "No thanks", call = boards.call(def, function()
      settings.set("noLooks", true)
      panels.refresh(def.id)
    end) }
  end
  return { kind = "notice", buttons = buttons, text = "The hearts, colors and words of players come from StickMUD's "
    .. "supporter service. To show them, MudForge asks whether StickMUD may connect to supporters.stickmud.com. "
    .. "Choose Always Allow." }
end

-- "tiers" says that the service has been turned on or off, which need not change the list.
StickMUD.bus.on("tiers", "notice", function()
  if not StickMUD.compat.mayConnect() then
    panels.refresh("players")
  end
end)

local places = {
  shop = "Shop", bank = "Bank", trainer = "Trainer", quest = "Quest", pub = "Pub", post = "Post office", guild = "Guild",
}

-- What the Mudlet GUI writes below its map. MudForge's map is a window of its own.
function parts.room(def)
  local room = StickMUD.state.room
  if not room.name then
    return nil
  end
  local offers, exits = {}, {}
  for _, id in ipairs(room.details) do
    if places[id] then
      offers[#offers + 1] = { icon = id, text = places[id] }
    end
  end
  for _, exit in ipairs(room.exits) do
    local dir = exit.dir
    -- It goes into a command.
    if dir:find("^[A-Za-z0-9 _'-]+$") then
      exits[#exits + 1] = { text = dir, tip = "Go " .. dir,
        call = boards.call(def, function() StickMUD.typing.press(dir, true) end) }
    end
  end
  return { name = room.name, area = room.area, realm = room.realm, offers = offers, exits = exits }
end

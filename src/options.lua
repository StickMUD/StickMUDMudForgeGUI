-- The panel Settings: a button for each choice that the gui commands have too.
local boards, bus, choices, panels, settings = StickMUD.boards, StickMUD.bus, StickMUD.choices, StickMUD.panels,
  StickMUD.settings
local client, state, timers, typing = StickMUD.client, StickMUD.state, StickMUD.timers, StickMUD.typing

local pages = { { "window", "Window" }, { "channels", "Channels" }, { "sound", "Sound" } }
local smallest, largest = 11, 24

local panel = { id = "settings", title = "Settings", icon = "gear", page = "window",
  topics = { "settings", "channels", "chosen" } }

local function add(blocks, block)
  blocks[#blocks + 1] = block
end

local function does(fn, ...)
  local args, count = { ... }, select("#", ...)
  return boards.call(panel, function() fn(unpack(args, 1, count)) end)
end

-- A title with its buttons. Each choice is its key, its text, whether it is the one now, and what it does.
local function picks(blocks, title, choices)
  local list = {}
  for i, one in ipairs(choices) do
    local key, text, chosen, fn = unpack(one, 1, 4)
    list[i] = { key = key, text = text, chosen = chosen, name = title .. ": " .. text, call = does(fn) }
  end
  add(blocks, { kind = "picks", name = title, title = title, picks = list })
  return list
end

local function turns(key, value)
  return function() settings.set(key, value) end
end

local function onOff(blocks, key, title, turn)
  local on = settings.get(key)
  turn = turn or function(value) settings.set(key, value) end
  picks(blocks, title, { { key .. " on", "On", on, function() turn(true) end },
    { key .. " off", "Off", not on, function() turn(false) end } })
end

-- From the size at the time of the click, since a second one may come before the next drawing.
local function resize(by)
  return function()
    settings.set("textSize", math.max(smallest, math.min(largest, settings.get("textSize") + by)))
  end
end

-- ---- The pages --------------------------------------------------------------------------------------------------

local fill = {}

function fill.window(blocks)
  local theme, size = settings.get("theme"), settings.get("textSize")
  picks(blocks, "Day or night", { { "theme day", "Day", theme == "day", turns("theme", "day") },
    { "theme night", "Night", theme == "night", turns("theme", "night") } })
  local accents, now = {}, settings.accent()
  for i, one in ipairs(settings.accents) do
    local id, name = unpack(one)
    accents[i] = { "accent " .. id, name, id == now, turns("accent", id) }
  end
  picks(blocks, "Accent color", accents)
  add(blocks, { kind = "hint", text = "Auto takes the color of the realm you are in, and gold everywhere else." })
  local sizes = picks(blocks, "Text size: " .. size, {
    { "text smaller", "Smaller", nil, resize(-1) },
    { "text larger", "Larger", nil, resize(1) } })
  sizes[1].off, sizes[2].off = size <= smallest or nil, size >= largest or nil
  onOff(blocks, "times", "Time before each line of the chat")
  onOff(blocks, "second", "A second window of panels")
  if client.titleBars then
    onOff(blocks, "titles", "Title bars of the windows", boards.titles)
  end
  if client.closes then
    add(blocks, { kind = "button", key = "show", text = "Show all windows", call = does(boards.showAll) })
  end
  add(blocks, { kind = "button", key = "open colors", text = "Colors of the game's text",
    call = does(function() panels.open("display", boards.current) end) })
  if client.landscape then
    add(blocks, { kind = "button", key = "map", text = "The map as a landscape",
      call = does(function() StickMUD.map.help() end) })
    add(blocks, { kind = "hint", text = "The game's window says how to turn it on." })
  end
end

-- A row for each of these, with its buttons. None shows as the one now, since the game does not tell what is on.
local function addRows(blocks, rows)
  for _, row in ipairs(rows) do
    local list = {}
    for i, one in ipairs(row.picks) do
      list[i] = { key = one.id, text = one.text, name = one.tip, call = does(choices.press, row, one) }
    end
    add(blocks, { kind = "setting", key = "row " .. row.id, name = row.title, note = row.note, picks = list })
  end
end

function fill.channels(blocks)
  local rows = choices.channels()
  addRows(blocks, rows)
  if not rows[1] then
    add(blocks, { kind = "words", text = "Your channels arrive when you sign in." })
  end
end

function fill.sound(blocks)
  if state.notSignedIn() then
    add(blocks, { kind = "words", text = "You can change the game's sound when you are signed in." })
    return
  end
  addRows(blocks, choices.sounds())
  add(blocks, { kind = "button", key = "commands", text = "All the sound commands",
    call = does(typing.choose, "media") })
  add(blocks, { kind = "hint", text = client.sound })
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel:build()
end

-- What was pressed last says how long ago that was. Only those words change, since a screen reader would say the button
-- that has the focus again after each drawing.
function panel:draw()
  local rows = self.page == "channels" and choices.channels or self.page == "sound" and choices.sounds
  if not (rows and next(typing.chosen)) then
    timers.stop("panel.settings")
    return
  end
  local seconds = 0
  timers.every("panel.settings", function()
    seconds = seconds + 1
    if seconds % 30 == 0 then
      local notes = {}
      for _, row in ipairs(rows()) do
        notes["row " .. row.id] = row.note
      end
      panels.values(panel, notes)
    end
  end)
end

function panel:view()
  local list = {}
  for i, page in ipairs(pages) do
    list[i] = { text = page[2], chosen = page[1] == self.page, key = "page " .. page[1], call = does(function()
      self.page = page[1]
      panels.refresh("settings")
    end) }
  end
  local blocks = { { kind = "picks", name = "Kinds of settings", picks = list } }
  fill[self.page](blocks)
  return { kind = "blocks", blocks = blocks, at = self.page, keep = true }
end

-- The status comes with every change in a fight, and only the sign-in in it matters here.
bus.on("status", "settings panel", function()
  local signedIn = not state.notSignedIn()
  if signedIn ~= panel.signedIn then
    panel.signedIn = signedIn
    panels.refresh("settings")
  end
end)

panels.register(panel)

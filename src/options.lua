-- The panel Settings: a button for each choice that the gui commands have too.
local boards, panels, settings = StickMUD.boards, StickMUD.panels, StickMUD.settings

local pages = { { "window", "Window" } }
local smallest, largest = 11, 24

local panel = { id = "settings", title = "Settings", icon = "gear", topics = { "settings" }, page = "window" }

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

-- ---- The pages --------------------------------------------------------------------------------------------------

local fill = {}

function fill.window(blocks)
  local theme, size = settings.get("theme"), settings.get("textSize")
  picks(blocks, "Day or night", { { "theme day", "Day", theme == "day", turns("theme", "day") },
    { "theme night", "Night", theme == "night", turns("theme", "night") } })
  local sizes = picks(blocks, "Text size: " .. size, {
    { "text smaller", "Smaller", nil, turns("textSize", math.max(size - 1, smallest)) },
    { "text larger", "Larger", nil, turns("textSize", math.min(size + 1, largest)) } })
  sizes[1].off, sizes[2].off = size <= smallest or nil, size >= largest or nil
  onOff(blocks, "times", "Time before each line of the chat")
  onOff(blocks, "second", "A second window of panels")
  onOff(blocks, "titles", "Title bars of the windows", boards.titles)
  add(blocks, { kind = "button", key = "show", text = "Show all windows", call = does(boards.showAll) })
  add(blocks, { kind = "button", key = "open colors", text = "Colors of the game's text",
    call = does(panels.open, "display") })
  add(blocks, { kind = "button", key = "map", text = "The map as a landscape",
    call = does(function() StickMUD.map.help() end) })
  add(blocks, { kind = "hint", text = "The game's window says how to turn it on." })
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel:build()
end

function panel:draw()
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

panels.register(panel)

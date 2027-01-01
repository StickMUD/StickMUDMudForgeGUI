StickMUD.commands = StickMUD.commands or {}

local commands = StickMUD.commands
local settings, boards = StickMUD.settings, StickMUD.boards

local help = {
  "gui settings: a panel with these choices",
  "gui theme day, gui theme night: the colors of the panels",
  "gui accent gold, fire, water, earth, wind, spirit or auto: the color of tabs, headings and buttons",
  "gui text 11 to 24: the size of the text in the panels",
  "gui second on, gui second off: a second window with panels",
  "gui times on, gui times off: the time in front of each line of the chat",
  "gui titles on, gui titles off: the title bars of the panels and the chat",
  "gui colors: the colors of the game's text, and which messages are hidden",
  "gui flair: how others see you",
  "gui show: bring back panels that were closed",
  "gui map: how to see the map as a landscape",
}

local function say(text)
  echo(text, "#dfb250")
end

local function set(what, value)
  if what == "theme" and (value == "day" or value == "night") then
    settings.set("theme", value)
  elseif what == "text" and tonumber(value) and tonumber(value) >= 11 and tonumber(value) <= 24 then
    settings.set("textSize", math.floor(tonumber(value)))
  elseif (what == "second" or what == "times") and (value == "on" or value == "off") then
    settings.set(what, value == "on")
  elseif what == "accent" then
    for _, one in ipairs(settings.accents) do
      if one[2]:lower() == value then
        settings.set("accent", one[1])
        return true
      end
    end
    return false
  elseif what == "titles" and (value == "on" or value == "off") then
    boards.titles(value == "on")
  else
    return false
  end
  return true
end

-- "gui on" and "gui off" are the game's own.
function commands.start()
  addAlias("^gui (theme|text|accent|second|times|titles)(?: (\\S+))?$", "", function(matches)
    if set(matches[2]:lower(), (matches[3] or ""):lower()) then
      say("Done.")
    else
      commands.help()
    end
  end, { name = "stickmud-gui" })
  addAlias("^gui settings$", "", function() StickMUD.panels.open("settings") end, { name = "stickmud-gui-settings" })
  addAlias("^gui colors$", "", function() StickMUD.panels.open("display") end, { name = "stickmud-gui-colors" })
  addAlias("^gui flair$", "", function() StickMUD.panels.open("flair") end, { name = "stickmud-gui-flair" })
  addAlias("^gui show$", "", boards.showAll, { name = "stickmud-gui-show" })
  addAlias("^gui map$", "", function() StickMUD.map.help() end, { name = "stickmud-gui-map" })
  addAlias("^gui help$", "", function() commands.help() end, { name = "stickmud-gui-help" })
end

function commands.help()
  for _, line in ipairs(help) do
    say(line)
  end
end

StickMUD.settings = StickMUD.settings or {}

local settings = StickMUD.settings
local defaults = { theme = "night", textSize = 14, times = false, second = false, titles = true, titlesMissed = false,
  accent = "or", main = "room", other = "players", chatTab = "all", mapTip = false, webTip = false, noLooks = false }

settings.values = {}

-- The colors for the tabs, headings and buttons, in the order of the panel Settings.
settings.accents = { { "auto", "Auto" }, { "or", "Gold" }, { "fire", "Fire" }, { "water", "Water" },
  { "earth", "Earth" }, { "wind", "Wind" }, { "spirit", "Spirit" } }

function settings.load()
  local saved = loadTable("settings") or {}
  for key, value in pairs(defaults) do
    settings.values[key] = type(saved[key]) == type(value) and saved[key] or value
    if type(value) == "boolean" and type(saved[key]) == "boolean" then
      settings.values[key] = saved[key]
    end
  end
end

function settings.get(key)
  return settings.values[key]
end

function settings.set(key, value)
  if settings.values[key] ~= value then
    settings.values[key] = value
    saveTable("settings", settings.values)
    StickMUD.bus.emit("settings", key)
  end
end

-- Gold also for one that another version has saved and this one does not know.
function settings.accent()
  for _, one in ipairs(settings.accents) do
    if one[1] == settings.get("accent") then
      return one[1]
    end
  end
  return "or"
end

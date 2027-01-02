-- MudForge's own map can draw the rooms as a landscape. A package can't switch that on, so this says where the switch is.
StickMUD.map = StickMUD.map or {}

local map = StickMUD.map
local settings, timers = StickMUD.settings, StickMUD.timers
local WAIT = 30

local function say(text)
  echo(text, "#dfb250")
end

function map.help()
  if map.fed then
    say("The graphical map is on. Its look is in the map's settings, under Map Style.")
    return
  end
  say("MudForge can draw the map as a landscape that you walk through, with the creatures, doors and weather around you.")
  say("Open the settings of the map with its cog, go to Map Style, and choose Graphical RPG mode.")
end

-- The game sends this only to a map that is in that mode.
local function fed()
  map.fed = true
  settings.set("mapTip", true)
  timers.stop("map")
end

local function gone()
  map.fed = false
end

-- The tip comes once in each world, when the first texts of the game are read.
local function arrived()
  if not StickMUD.client.landscape or settings.get("mapTip") or map.due then
    return
  end
  map.due = timers.now() + WAIT
  timers.every("map", function()
    if timers.now() < map.due then
      return
    end
    timers.stop("map")
    settings.set("mapTip", true)
    say("MudForge can draw this map as a landscape with you in it. Type gui map to see how.")
  end)
end

function map.start()
  registerAnonymousEventHandler("gmcp.MudForge.Map.View", fed)
  registerAnonymousEventHandler("gmcp.Room.Info", arrived)
  registerAnonymousEventHandler("sysDisconnectionEvent", gone)
end

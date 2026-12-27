-- The names of Mudlet that the shared files use and MudForge does not have.
StickMUD = StickMUD or {}
StickMUD.compat = StickMUD.compat or {}

local compat = StickMUD.compat

yajl = { to_string = json.encode }

function getEpoch()
  return os.time()
end

function debugc(text)
  log(text, "warn")
end

function getConfig()
  return true
end

function getConnectionInfo()
  local session = getSession()
  return nil, nil, session ~= nil and session.connected == true
end

function table.contains(list, wanted)
  for _, value in pairs(list) do
    if value == wanted then
      return true
    end
  end
  return false
end

-- MudForge does not say when GMCP is agreed on, and what is sent before that is lost. The game's first message shows it.
local agreed = "stickmud.gmcpAgreed"
local register = registerAnonymousEventHandler

function registerAnonymousEventHandler(event, handler, oneShot)
  return register(event == "sysProtocolEnabled" and agreed or event, handler, oneShot)
end

local function heard()
  if not compat.agreed then
    compat.agreed = true
    raiseEvent(agreed, "GMCP")
  end
end

function compat.start()
  local _, _, connected = getConnectionInfo()
  -- In mid-session the state declares by itself.
  compat.agreed = connected
  register("sysConnectionEvent", function() compat.agreed = false end)
  register("gmcp.Core", heard)
  register("gmcp.Char", heard)
end

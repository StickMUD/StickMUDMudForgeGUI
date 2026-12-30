-- The names of Mudlet that the shared files use and MudForge does not have.
StickMUD = StickMUD or {}
StickMUD.compat = StickMUD.compat or {}

local compat = StickMUD.compat

yajl = { to_string = json.encode, to_value = json.decode }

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

-- Events of Mudlet that MudForge doesn't have. This file raises them, under names that no other plugin listens to.
-- MudForge does not say when GMCP is agreed on, and what is sent before that is lost. The game's first message shows it.
local agreed, done, failed = "stickmud.gmcpAgreed", "stickmud.httpDone", "stickmud.httpFailed"
local own = { sysProtocolEnabled = agreed, sysGetHttpDone = done, sysGetHttpError = failed }
local register = registerAnonymousEventHandler

function registerAnonymousEventHandler(event, handler, oneShot)
  return register(own[event] or event, handler, oneShot)
end

-- MudForge asks the player about each new domain, and the question names only the package and the address.
local function explain(url)
  if not StickMUD.settings.get("webTip") then
    StickMUD.settings.set("webTip", true)
    echo("MudForge may ask whether StickMUD can reach " .. url:match("^https?://([^/:]+)")
      .. ". The hearts, colors and words of players come from there. If you deny it, you just don't see them.", "#dfb250")
  end
end

-- What follows the # only tells the caller which request it was. There is no putHTTP, as MudForge has only get and post.
function getHTTP(address, headers)
  local url = address:gsub("#.*$", "")
  explain(url)
  http.get(url, next(headers) and headers or nil, function(status, body, problem)
    -- A refusal comes before http.get returns, and Mudlet's events never do.
    tempTimer(0, function()
      local looks = StickMUD.looks
      if body and status == 200 then
        -- MudForge waits longer for the player's yes than looks for an answer. So it asks again, without its usual wait.
        if not looks.current or looks.current.address ~= address then
          looks.again = 0
        end
        raiseEvent(done, address, body)
      else
        raiseEvent(failed, problem or "status " .. tostring(status), address)
      end
    end)
  end)
  return true, address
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

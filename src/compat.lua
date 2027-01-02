-- The names of Mudlet that the shared files use and MudForge does not have.
StickMUD = StickMUD or {}
StickMUD.compat = StickMUD.compat or {}

local compat = StickMUD.compat

-- MudForge leaves a null out, and to the supporter service it says that something is free. So each null outside of quotes
-- is read as a text that nobody sends, and that becomes yajl.null. JSON takes a control character only when it is escaped.
local mark, written = "\1null\1", [["\u0001null\u0001"]]

local function marked(text)
  local made, at = {}, 1
  while true do
    local quote = text:find('"', at, true)
    made[#made + 1] = text:sub(at, (quote or 0) - 1):gsub("null", written)
    if not quote then
      return table.concat(made)
    end
    local last = quote
    repeat
      last = text:find('["\\]', last + 1)
      local escaped = last and text:sub(last, last) == "\\"
      last = escaped and last + 1 or last
    until not escaped
    if not last then
      return text
    end
    made[#made + 1] = text:sub(quote, last)
    at = last + 1
  end
end

local function unmarked(value)
  if value == mark then
    return yajl.null
  elseif type(value) == "table" then
    for key, one in pairs(value) do
      value[key] = unmarked(one)
    end
  end
  return value
end

yajl = { null = {}, to_string = json.encode }

function yajl.to_value(text)
  return unmarked(json.decode(marked(text)))
end

function getEpoch()
  return os.time()
end

function debugc(text)
  log(text, "warn")
end

-- No text that is entered here is split into more than one command.
function getCommandSeparator()
  return ""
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
local own = { sysProtocolEnabled = agreed, sysGetHttpDone = done, sysGetHttpError = failed,
  sysPutHttpDone = "stickmud.putDone", sysPutHttpError = "stickmud.putFailed" }
local register = registerAnonymousEventHandler

function registerAnonymousEventHandler(event, handler, oneShot)
  return register(own[event] or event, handler, oneShot)
end

-- MudForge asks the player about each new domain, and its question can't say what the connection is for. So a panel
-- says it first, and nothing goes out before the player has pressed a button there. Whoever a version without that
-- button has told about the question has webTip too.
function compat.mayConnect()
  return StickMUD.settings.get("webTip")
end

-- Ends the waits, which grew while everything was held back.
local function atOnce()
  local looks = StickMUD.looks
  looks.again, looks.tierAgain, looks.wait, looks.tierWait = 0, 0, nil, nil
end

function compat.connect()
  StickMUD.settings.set("webTip", true)
  atOnce()
  StickMUD.panels.refresh("players")
  StickMUD.panels.refresh("flair")
end

-- The service itself answers an error with an object that says so. MudForge does not tell the answer's headers, by which
-- looks would know.
local function responseOf(body)
  local read, data = pcall(json.decode, body or "")
  return read and type(data) == "table" and data.error and { headers = { ["Content-Type"] = "application/json" } } or nil
end

-- For the one callback of a request. What follows the # of the address only tells the caller which request it was.
local function answers(address, good, bad)
  return function(status, body, problem)
    -- A refusal comes before the call returns, and Mudlet's events never do.
    tempTimer(0, function()
      local looks = StickMUD.looks
      if body and status == 200 then
        -- MudForge waits longer for the player's yes than looks for an answer. So it asks again, without its usual wait.
        if not looks.current or looks.current.address ~= address then
          looks.again, looks.tierAgain = 0, 0
        end
        raiseEvent(good, address, body)
      else
        raiseEvent(bad, problem or "status " .. tostring(status), address, responseOf(body))
      end
    end)
  end
end

function getHTTP(address, headers)
  if not compat.mayConnect() then
    -- Mudlet's events never come before the call returns.
    tempTimer(0, function()
      raiseEvent(failed, "not allowed yet", address)
      -- The player may have said yes in between.
      if compat.mayConnect() then
        atOnce()
      end
    end)
    return true, address
  end
  local url = address:gsub("#.*$", "")
  http.get(url, next(headers) and headers or nil, answers(address, done, failed))
  return true, address
end

-- MudForge has only get and post, and the service takes a post for a put.
function putHTTP(body, address, headers)
  http.post((address:gsub("#.*$", "")), body, headers, answers(address, own.sysPutHttpDone, own.sysPutHttpError))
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

-- MudForge's functions for the plugin, inside a web page of BeipMU. The page sets hostJson, hostFiles and hostPage first.
-- hostPage(what, ...) goes to the page's script, and beip(what, ...) comes from it. Only texts and numbers pass.
local json, files, page = hostJson, hostFiles, hostPage
local world, handlers, timers, widgets, serial = {}, {}, {}, {}, 0
local session, waiting = nil, {}

local function id(word)
  serial = serial + 1
  return word .. serial
end

for _, name in ipairs({ "string", "table", "math", "pairs", "ipairs", "next", "type", "tostring", "tonumber", "select",
  "unpack", "pcall", "error", "assert", "os" }) do
  world[name] = _G[name]
end
world._G = world
world.json = { encode = json.encode, decode = json.decode }
world.gmcp = {}

-- An error in one handler or timer must not end the others.
local function safely(fn, ...)
  local done, problem = pcall(fn, ...)
  if not done then
    page("problem", tostring(problem))
  end
end

local function request(url, body, headers, callback)
  local key = id("r")
  waiting[key] = callback
  page("http", key, url, body or "", json.encode(headers or {}))
end
world.http = {
  get = function(url, headers, callback) request(url, nil, headers, callback) end,
  post = function(url, body, headers, callback) request(url, body, headers, callback) end,
}

function world.loadModule(path)
  return setfenv(assert(loadstring(files[path], "=" .. path)), world)()
end
function world.registerAnonymousEventHandler(event, fn)
  local key = id("h")
  handlers[#handlers + 1] = { id = key, event = event, fn = fn }
  return key
end
function world.killAnonymousEventHandler(key)
  for i, handler in ipairs(handlers) do
    if handler.id == key then
      table.remove(handlers, i)
      return true
    end
  end
end
function world.raiseEvent(event, ...)
  for _, handler in ipairs({ unpack(handlers) }) do
    if handler.event == event then
      safely(handler.fn, event, ...)
    end
  end
end
function world.tempTimer(seconds, fn, again)
  local key = id("t")
  timers[key] = { fn = fn, again = again }
  page("timer", key, seconds * 1000, again and 1 or 0)
  return key
end
function world.killTimer(key)
  timers[key] = nil
  page("killTimer", key)
end
function world.getSession() return session end
function world.sendGMCP(text) page("gmcp", text) end
function world.sendDirect(text) page("send", text) end
function world.focusPrompt(text) page("prompt", text) end
function world.echo(text) page("echo", text) end
-- BeipMU makes a link of each address in a text.
function world.hyperlink(text, address) page("echo", text .. " " .. address) end
function world.log(text, level) page("problem", (level or "info") .. ": " .. text) end
function world.addAlias() end
function world.saveTable(name, value) page("save", name, json.encode(value)) end
function world.loadTable(name)
  local text = page("load", name)
  return text and text ~= "" and json.decode(text) or nil
end
function world.getWindowSize() return { width = 1440, height = 900 } end
function world.createWidget(made)
  local key = id("w")
  widgets[key] = { made = made, visible = true }
  return key
end
function world.destroyWidget(key)
  widgets[key] = nil
  page("close", key)
end
function world.registerWidgetEvent(key, _, fn) widgets[key].hear = fn end
function world.setWidgetProperty(key, name, value)
  widgets[key][name] = value
  if name == "content" then
    page("open", key, widgets[key].made.name, value)
  end
end
-- The windows lie in one page, so there are no title bars to change.
function world.setWidgetAppearance() end
function world.sendWidgetMessage(key, text) page("tell", key, text) end
function world.showWidget(key)
  widgets[key].visible = true
  page("show", key, 1)
end
function world.hideWidget(key)
  widgets[key].visible = false
  page("show", key, 0)
end
function world.getWidgetProperty(key, name) return widgets[key] and widgets[key][name] end

local heard = {}

-- An event for each level of the name, the whole one last, as MudForge raises them.
function heard.gmcp(name, text)
  -- BeipMU gives a page only the names with a dot after what it asked for, so the game sends the party under this one too.
  name = name == "Group.Info" and "Group" or name
  local parts, at, path = {}, world.gmcp, "gmcp"
  for part in name:gmatch("[^%.]+") do
    parts[#parts + 1] = part
  end
  local value
  if text ~= "" then
    value = json.decode(text)
  end
  for i, part in ipairs(parts) do
    if i == #parts then
      at[part] = value
    else
      at[part] = type(at[part]) == "table" and at[part] or {}
      at = at[part]
    end
  end
  for _, part in ipairs(parts) do
    path = path .. "." .. part
    world.raiseEvent(path)
  end
end
function heard.timer(key)
  local timer = timers[key]
  if timer then
    timers[key] = timer.again and timer or nil
    timer.fn()
  end
end
function heard.widget(key, event, data)
  if widgets[key] and widgets[key].hear then
    widgets[key].hear({ event = event, data = json.decode(data) })
  end
end
function heard.answer(key, status, body, problem)
  local callback = waiting[key]
  waiting[key] = nil
  -- A request that ran out of time may still be answered.
  if not callback then
    return
  end
  callback(status, status > 0 and body or nil, problem ~= "" and problem or nil)
end
function heard.connect()
  session = { connected = true }
  world.raiseEvent("sysConnectionEvent")
end
function heard.disconnect()
  session = { connected = false }
  world.raiseEvent("sysDisconnectionEvent")
end
function heard.start(connected)
  session = { connected = connected == 1 }
  world.loadModule("main.lua")
  world.init()
end

function beip(what, ...)
  safely(heard[what], ...)
end

-- Why a command can't go to the game now, or nothing when it can.
function beipWhy()
  return world.StickMUD.state.notSignedIn() or ""
end

return world

-- A stand-in for MudForge: the functions of its plugin guide that the plugin uses, and none that it lacks.
local json = require("json")

local function client(options)
  options = options or {}
  local c = { now = 1700000000, widgets = {}, appearances = {}, sent = {}, gmcpSent = {}, echoed = {}, announced = {}, logged = {}, prompts = {}, links = {},
    -- Unless a test says otherwise, the player has said yes to the supporter service before.
    saved = options.saved or { settings = { webTip = true } }, session = nil, http = {} }
  local world, handlers, timers, aliases, serial = {}, {}, {}, {}, 0
  local function id(word)
    serial = serial + 1
    return word .. serial
  end

  for _, name in ipairs({ "string", "table", "math", "pairs", "ipairs", "next", "type", "tostring", "tonumber", "select",
    "unpack", "pcall", "error", "assert" }) do
    local value = _G[name]
    world[name] = type(value) == "table" and {} or value
    for key, one in pairs(type(value) == "table" and value or {}) do
      world[name][key] = one
    end
  end
  world._G = world
  world.os = { time = function(at) return at and os.time(at) or c.now end, date = os.date, clock = os.clock }
  world.json = { encode = json.encode, decode = json.decode }
  world.gmcp = {}
  -- MudForge has get and post, and no other. While c.denied is set the player has refused the domain, and then the
  -- callback runs before the call returns.
  world.http = { get = function(url, headers, callback)
    assert(type(url) == "string" and url:find("^https://"), "Only HTTPS URLs are allowed")
    assert(headers == nil or type(headers) == "table", "headers")
    c.http[#c.http + 1] = { url = url, headers = headers, answer = callback }
    if c.denied then
      callback(0, nil, "Permission denied")
    end
  end, post = function(url, body, headers, callback)
    assert(type(url) == "string" and url:find("^https://"), "Only HTTPS URLs are allowed")
    assert(type(body) == "string" and type(headers) == "table", "body and headers")
    c.http[#c.http + 1] = { url = url, body = body, headers = headers, answer = callback }
    if c.denied then
      callback(0, nil, "Permission denied")
    end
  end }

  function world.loadModule(path)
    local module = assert(loadfile("dist/plugin/" .. path))
    return setfenv(module, world)()
  end
  function world.registerAnonymousEventHandler(event, fn, once)
    local key = id("h")
    handlers[#handlers + 1] = { id = key, event = event, fn = fn, once = once }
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
        handler.fn(event, ...)
      end
    end
  end
  function world.tempTimer(seconds, fn, again)
    local key = id("t")
    timers[key] = { at = c.now + seconds, fn = fn, every = again and seconds or nil, order = serial }
    return key
  end
  function world.killTimer(key)
    timers[key] = nil
  end
  function world.getSession() return c.session end
  function world.sendGMCP(text) c.gmcpSent[#c.gmcpSent + 1] = text end
  function world.sendDirect(text) c.sent[#c.sent + 1] = text end
  function world.focusPrompt(text) c.prompts[#c.prompts + 1] = text end
  function world.echo(text) c.echoed[#c.echoed + 1] = text end
  -- Says a text to the player's screen reader and shows nothing. An older MudForge has none.
  if not options.noAnnounce then
    function world.announce(text)
      c.announced[#c.announced + 1] = text
      return true
    end
  end
  -- Prints a link that opens in the browser. An older MudForge has none.
  if not options.noHyperlink then
    function world.hyperlink(text, action, opts) c.links[#c.links + 1] = { text, action, opts } end
  end
  function world.log(text, level) c.logged[#c.logged + 1] = (level or "info") .. ": " .. text end
  function world.addAlias(pattern, _, fn) aliases[#aliases + 1] = { pattern = pattern, fn = fn } end
  function world.saveTable(name, value) c.saved[name] = json.decode(json.encode(value)) end
  function world.loadTable(name) return c.saved[name] end
  function world.getWindowSize() return { width = 1440, height = 900 } end
  function world.createWidget(made)
    local key = id("w")
    c.widgets[made.name] = { id = key, made = made, messages = {}, visible = true }
    c.widgets[key] = c.widgets[made.name]
    return key
  end
  function world.destroyWidget(key)
    c.widgets[c.widgets[key].made.name], c.widgets[key] = nil, nil
  end
  function world.registerWidgetEvent(key, event, fn)
    assert(event == "luamsg")
    c.widgets[key].hear = fn
  end
  function world.setWidgetProperty(key, name, value) c.widgets[key][name] = value end
  -- What the player or a plugin has set stays with the name of the window, and goes before what the window is made with.
  function world.setWidgetAppearance(key, fields)
    local name = c.widgets[key].made.name
    c.appearances[name] = c.appearances[name] or {}
    for field, value in pairs(fields) do
      c.appearances[name][field] = value
    end
  end
  function world.sendWidgetMessage(key, text)
    local widget = c.widgets[key]
    -- What is sent before the page listens is lost.
    if widget.listens then
      widget.messages[#widget.messages + 1] = json.decode(text)
      if widget.raw then
        widget.raw[#widget.raw + 1] = text
      end
    end
  end
  -- What the player closed opens only by force.
  function world.showWidget(key, force)
    local widget = c.widgets[key]
    widget.visible, widget.closed = force or not widget.closed, not force and widget.closed
  end
  function world.hideWidget(key, force)
    c.widgets[key].visible, c.widgets[key].closed = false, force or c.widgets[key].closed
  end
  function world.getWidgetProperty(key, name)
    return c.widgets[key][name]
  end
  if not options.noToolbar then
    function world.toolbarArea(name, made)
      local bar = { items = {}, sets = 0 }
      c.toolbars = c.toolbars or {}
      c.toolbars[name] = { made = made, items = bar.items, bar = bar }
      function bar.toggle(key, item) bar.items[key] = item return true end
      function bar.set(key, value)
        bar.sets = bar.sets + 1
        for option, one in pairs(type(value) == "table" and value or { on = value }) do
          bar.items[key][option] = one
        end
        return true
      end
      return bar
    end
  end

  c.world = world

  function c.advance(seconds)
    local target = c.now + seconds
    while true do
      local due, dueKey
      for key, timer in pairs(timers) do
        if timer.at <= target and (not due or timer.at < due.at or timer.at == due.at and timer.order < due.order) then
          due, dueKey = timer, key
        end
      end
      if not due then
        break
      end
      c.now = math.max(c.now, due.at)
      if due.every then
        due.at = due.at + due.every
      else
        timers[dueKey] = nil
      end
      due.fn()
    end
    c.now = target
  end

  -- An event for each level of the name, the whole one last, as MudForge raises them.
  function c.receive(message, data)
    local parts, at, path = {}, world.gmcp, "gmcp"
    for part in message:gmatch("[^%.]+") do
      parts[#parts + 1] = part
    end
    for i, part in ipairs(parts) do
      if i == #parts then
        at[part] = type(data) == "table" and json.decode(json.encode(data)) or data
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

  function c.say(name, event, data)
    c.widgets[name].hear({ event = event, data = data or {} })
    c.advance(0)
  end

  -- The switch has changed before the plugin hears of it, and goes back when it answers false.
  function c.press(name)
    local item = c.toolbars.windows.items[name]
    item.on = not item.on
    if item.click(item.on) == false then
      item.on = not item.on
    end
  end

  function c.close(name)
    c.world.hideWidget(c.widgets[name].id, true)
  end

  function c.ready(name)
    c.widgets[name].listens = true
    c.say(name, "ready")
  end

  -- The last message of a type that a window got, for the panel named, if one is.
  function c.last(name, what, panel)
    for i = #c.widgets[name].messages, 1, -1 do
      local message = c.widgets[name].messages[i]
      if message.t == what and (not panel or message.panel == panel) then
        return message
      end
    end
  end

  c.aliases = aliases
  function c.type(line)
    for _, alias in ipairs(aliases) do
      -- What the plugin's own patterns need of a regular expression, and no more.
      if alias.pattern:find("theme|text", 1, true) then
        local what, value = line:match("^gui (%a+) ?(%S*)$")
        local words = "|" .. alias.pattern:match("%(([%a|]+)%)") .. "|"
        if what and words:find("|" .. what .. "|", 1, true) then
          alias.fn({ line, what, value ~= "" and value or nil })
          c.advance(0)
          return true
        end
      elseif alias.pattern == "^" .. line .. "$" then
        alias.fn({ line })
        return true
      end
    end
  end

  function c.connect()
    c.session = { connected = true }
    world.raiseEvent("sysConnectionEvent")
  end
  function c.disconnect()
    c.session = { connected = false }
    world.raiseEvent("sysDisconnectionEvent")
    c.advance(0)
  end
  function c.load()
    world.loadModule("main.lua")
    world.init()
    for _, name in ipairs({ "panels", "chat", "vitals", "panels2" }) do
      if c.widgets[name] then
        c.ready(name)
      end
    end
  end
  return c
end

return client

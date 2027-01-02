-- The same stand-in as client.lua, for the plugin inside beipmu/host.lua. What the host asks of its page goes to that
-- stand-in, so a test reads what was sent and shown in the same places.
local json = require("json")
local mudforge = dofile("tests/client.lua")

local function read(path)
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

-- Every script of the plugin, by the names that main.lua loads them with. Each is read once.
local files = setmetatable({}, { __index = function(all, path)
  all[path] = read(path == "client.lua" and "beipmu/client.lua" or "dist/plugin/" .. path)
  return all[path]
end })

local function client(options)
  local c = mudforge(options)
  local outer, acts, env = c.world, {}, {}
  local clocks, names = {}, {}

  function acts.gmcp(text) outer.sendGMCP(text) end
  function acts.send(text) outer.sendDirect(text) end
  function acts.prompt(text) outer.focusPrompt(text) end
  function acts.echo(text) outer.echo(text) end
  function acts.problem(text) c.logged[#c.logged + 1] = text end
  function acts.save(name, text) c.saved[name] = json.decode(text) end
  function acts.load(name) return c.saved[name] and json.encode(c.saved[name]) or "" end
  function acts.timer(key, wait, again)
    clocks[key] = outer.tempTimer(wait / 1000, function() env.beip("timer", key) end, again == 1)
  end
  function acts.killTimer(key)
    if clocks[key] then
      outer.killTimer(clocks[key])
    end
  end
  function acts.open(key, name, content)
    names[key] = name
    c.widgets[name] = { id = key, messages = {}, visible = true, content = content, hear = function(message)
      env.beip("widget", key, message.event, json.encode(message.data))
    end }
    c.widgets[key] = c.widgets[name]
  end
  function acts.close(key) c.widgets[names[key]], c.widgets[key] = nil, nil end
  function acts.show(key, on) c.widgets[key].visible = on == 1 end
  function acts.tell(key, text)
    local widget = c.widgets[key]
    -- What is sent before the page listens is lost.
    if widget.listens then
      widget.messages[#widget.messages + 1] = json.decode(text)
      if widget.raw then
        widget.raw[#widget.raw + 1] = text
      end
    end
  end
  function acts.http(key, url, body, headers)
    local function answer(status, text, problem) env.beip("answer", key, status, text or "", problem or "") end
    if body ~= "" then
      outer.http.post(url, body, json.decode(headers), answer)
    else
      outer.http.get(url, json.decode(headers), answer)
    end
  end

  for name, value in pairs(_G) do
    env[name] = value
  end
  env._G = env
  env.os = outer.os
  env.hostJson, env.hostFiles = json, files
  function env.hostPage(what, ...)
    for i = 1, select("#", ...) do
      local kind = type(select(i, ...))
      assert(kind == "string" or kind == "number", what .. " got a " .. kind)
    end
    return acts[what](...)
  end
  c.world = setfenv(assert(loadfile("beipmu/host.lua")), env)()
  -- The page can't catch what is typed in the game's window. The tests reach the choices by these commands all the same.
  c.world.addAlias = outer.addAlias

  function c.why() return env.beipWhy() end
  function c.connect() env.beip("connect") end
  function c.disconnect()
    env.beip("disconnect")
    c.advance(0)
  end
  function c.receive(message, data) env.beip("gmcp", message, json.encode(data)) end
  function c.load()
    env.beip("start", c.session and c.session.connected and 1 or 0)
    for _, name in ipairs({ "panels", "chat", "vitals", "panels2" }) do
      if c.widgets[name] then
        c.ready(name)
      end
    end
  end
  return c
end

return client

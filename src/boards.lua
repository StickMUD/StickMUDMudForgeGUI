-- The windows of the GUI, and what goes to and comes from their pages.
StickMUD.boards = StickMUD.boards or {}
StickMUD.panels = StickMUD.panels or {}

local boards, panels = StickMUD.boards, StickMUD.panels
local bus, settings, state, timers = StickMUD.bus, StickMUD.settings, StickMUD.state, StickMUD.timers

panels.defs, panels.order = {}, {}
boards.all = {}

local serial = 0

-- ---- Clicks -----------------------------------------------------------------------------------------------------

-- A click may come after the panel was drawn again, so those of the drawing before are kept too.
function boards.call(owner, fn)
  serial = serial + 1
  local id = "c" .. serial
  owner.calls = owner.calls or {}
  owner.calls[id] = fn
  return id
end

local function turnCalls(owner)
  owner.oldCalls, owner.calls = owner.calls or {}, {}
end

local function findCall(id)
  for _, def in pairs(panels.defs) do
    local fn = def.calls and def.calls[id] or def.oldCalls and def.oldCalls[id]
    if fn then
      return fn
    end
  end
  return StickMUD.card.calls and StickMUD.card.calls[id] or boards.calls and boards.calls[id]
end

-- ---- The windows ------------------------------------------------------------------------------------------------

function boards.send(board, message)
  if board.ready then
    sendWidgetMessage(board.id, json.encode(message))
  end
end

local function bare(board)
  return board.kind ~= "vitals" and not settings.get("titles")
end

-- The accent for the page now, or nil for gold.
local function accent()
  local chosen = settings.accent()
  if chosen == "auto" then
    return state.room.realm
  end
  return chosen ~= "or" and chosen or nil
end

function boards.look(board)
  board.accent = accent()
  return { t = "look", mode = settings.get("theme"), size = settings.get("textSize"), bare = bare(board) or nil,
    accent = board.accent }
end

-- Only to the windows that have another one.
local function recolor()
  for _, board in pairs(boards.all) do
    if board.accent ~= accent() then
      boards.send(board, boards.look(board))
    end
  end
end

-- Without its title bar MudForge would lay a strip to drag over the top of the tabs, which takes their clicks. With a
-- chrome of its own there is no strip, and the page has a handle and a button for the settings.
local function frame(titles)
  return { showTitleBar = titles, ownChrome = not titles }
end

-- This is saved over what the player chose for the window, so it is only for a change and not for each start.
local function dress(board)
  setWidgetAppearance(board.id, frame(settings.get("titles")))
end

-- What a page says. "ready" comes when its script has started, and nothing sent before that arrives.
local function heard(board, message)
  local data = type(message.data) == "table" and message.data or {}
  boards.current = board
  if message.event == "ready" then
    board.ready = true
    boards.send(board, boards.look(board))
    board.draw()
  elseif message.event == "call" then
    local fn = findCall(tostring(data.id))
    if fn then
      fn("LeftButton")
    end
  elseif message.event == "input" then
    local def = panels.defs[data.panel]
    if def and def.input then
      def.input.enter(tostring(data.text or ""))
    end
  elseif message.event == "tell" then
    StickMUD.card.tell(tostring(data.text or ""))
  elseif message.event == "closeCard" then
    StickMUD.card.close()
  elseif message.event == "moment" then
    StickMUD.moments.close()
  elseif board.hear then
    board.hear(message.event, data)
  end
end

function boards.open(board, title, place)
  board.id = createWidget({ type = "html", name = board.name, title = title,
    position = { x = place.x, y = place.y }, size = { width = place.w, height = place.h },
    appearance = place.appearance or bare(board) and frame(false) or nil, minHeight = place.least })
  board.ready = false
  registerWidgetEvent(board.id, "luamsg", function(message) heard(board, message) end)
  setWidgetProperty(board.id, "content", (StickMUD.page:gsub("@KIND@", board.kind)))
  boards.all[board.name] = board
  board.shown = getWidgetProperty(board.id, "visible") ~= false
end

-- Opens a window, also one that the player closed.
local function show(board)
  showWidget(board.id, true)
  boards.follow()
end

-- Also when nothing changes for the others, as the player can set each window's title bar in MudForge too.
function boards.titles(on)
  settings.set("titles", on)
  settings.set("titlesMissed", boards.all.panels2 == nil)
  for _, board in pairs(boards.all) do
    if board.kind ~= "vitals" then
      dress(board)
      boards.send(board, boards.look(board))
    end
  end
end

function boards.showAll()
  for _, board in pairs(boards.all) do
    show(board)
  end
end

-- ---- The panels -------------------------------------------------------------------------------------------------

function panels.register(def)
  if not panels.defs[def.id] then
    panels.order[#panels.order + 1] = def.id
  end
  panels.defs[def.id] = def
end

-- The windows on screen that have this panel in front.
local function boardsWith(id)
  local found = {}
  for _, board in pairs(boards.all) do
    if board.shown and board.kind == "panels" and settings.get(board.front) == id then
      found[#found + 1] = board
    end
  end
  return found
end

local function drawTabs(board)
  local list = {}
  for _, id in ipairs(panels.order) do
    local def = panels.defs[id]
    list[#list + 1] = { id = id, title = def.title, icon = def.icon, note = def.note and def:note() or nil,
      fresh = def.fresh and true or nil }
  end
  boards.send(board, { t = "tabs", tabs = list, front = settings.get(board.front) })
end

function panels.tabs()
  boards.tabsWaiting = true
end

local function drawPanel(def, topic, ...)
  local shown = boardsWith(def.id)
  if not shown[1] then
    return
  end
  if not def.box then
    -- The shared panels reckon with a width and a height, though the page lays them out.
    def.box, def.w, def.h, def.textSize = { def = def }, 360, 600, 14
    def:build(def.box)
  end
  turnCalls(def)
  def:draw(topic, ...)
  local view = def.view and def:view() or StickMUD.parts.view(def)
  for _, board in ipairs(shown) do
    boards.send(board, { t = "view", panel = def.id, view = view })
  end
end

-- What comes in one message leads to one drawing.
local function flush()
  boards.timer = nil
  local waiting = boards.waiting
  boards.waiting = {}
  for id in pairs(waiting) do
    local done, problem = pcall(drawPanel, panels.defs[id])
    if not done then
      log("StickMUD: the panel " .. id .. " failed: " .. tostring(problem), "error")
    end
  end
  if boards.tabsWaiting then
    boards.tabsWaiting = false
    for _, board in pairs(boards.all) do
      if board.shown and board.kind == "panels" then
        drawTabs(board)
      end
    end
  end
end

local function soon()
  boards.timer = boards.timer or tempTimer(0, flush)
end

function panels.refresh(id)
  if panels.defs[id] then
    boards.waiting[id] = true
    soon()
  end
end

-- Only the values at the right of the rows, once a second.
function panels.values(def, values)
  for _, board in ipairs(boardsWith(def.id)) do
    boards.send(board, { t = "values", panel = def.id, values = values })
  end
end

local function changed(def)
  return function()
    if boardsWith(def.id)[1] then
      panels.refresh(def.id)
    elseif def.news then
      def.fresh = def:news() or def.fresh
    end
    if def.note or def.news then
      boards.tabsWaiting = true
      soon()
    end
  end
end

-- After a window has left this panel. It goes on while another window shows it.
local function left(id)
  local def = panels.defs[id]
  if not boardsWith(id)[1] then
    timers.stop("panel." .. id)
    if def and def.away then
      def:away()
    end
  end
end

local function pick(board, id)
  local before = settings.get(board.front)
  if not panels.defs[id] then
    return
  end
  settings.set(board.front, id)
  panels.defs[id].fresh = nil
  if before ~= id then
    left(before)
  end
  -- First, as a page leaves out what comes for a panel that is not in front.
  drawTabs(board)
  panels.refresh(id)
end

-- MudForge does not tell of each way to close a window or to open it again, so this looks once a second. What came in the
-- meantime is drawn when the window is back.
function boards.follow()
  for _, board in pairs(boards.all) do
    local shown = getWidgetProperty(board.id, "visible") ~= false
    if shown ~= board.shown then
      board.shown = shown
      local id = board.kind == "panels" and settings.get(board.front)
      if id and shown then
        panels.defs[id].fresh = nil
        drawTabs(board)
        panels.refresh(id)
      elseif id then
        left(id)
      end
      StickMUD.card.follow(board)
    end
  end
end

-- Brings a panel to the front of this window, or else of the first one, also when that was closed.
function panels.open(id, board)
  board = board or boards.all.panels
  show(board)
  pick(board, id)
end

local function openPanels(name, front, title, place)
  local board = { name = name, kind = "panels", front = front }
  function board.draw()
    if not panels.defs[settings.get(front)] then
      settings.set(front, "room")
    end
    drawTabs(board)
    panels.refresh(settings.get(front))
  end
  function board.hear(event, data)
    if event == "tab" then
      pick(board, data.id)
    end
  end
  boards.open(board, title, place)
end

local function openSecond()
  local size = getWindowSize()
  openPanels("panels2", "other", "StickMUD players",
    { x = math.max(size.width - 780, 0), y = 60, w = 370, h = math.max(math.floor(size.height * 0.5), 260) })
end

function boards.start()
  boards.waiting = {}
  local size = getWindowSize()
  openPanels("panels", "main", "StickMUD",
    { x = math.max(size.width - 400, 0), y = 60, w = 380, h = math.max(math.floor(size.height * 0.45), 260) })
  if settings.get("second") then
    openSecond()
  end
  for _, id in ipairs(panels.order) do
    local def = panels.defs[id]
    for _, topic in ipairs(def.topics) do
      bus.on(topic, "panel " .. id, changed(def))
    end
  end
  timers.every("boards", boards.follow)
  bus.on("room", "boards", recolor)
  bus.on("settings", "boards", function(key)
    if key == "theme" or key == "textSize" then
      for _, board in pairs(boards.all) do
        boards.send(board, boards.look(board))
      end
      -- A banner has a picture for the day and one for the night.
      for id in pairs(panels.defs) do
        panels.refresh(id)
      end
    elseif key == "accent" then
      recolor()
    elseif key == "second" and settings.get("second") then
      openSecond()
      -- Without a gui titles while it was away, the window keeps what the player chose for it.
      if settings.get("titlesMissed") then
        dress(boards.all.panels2)
        settings.set("titlesMissed", false)
      end
    elseif key == "second" and boards.all.panels2 then
      if StickMUD.card.board == boards.all.panels2 then
        StickMUD.card.close()
      end
      destroyWidget(boards.all.panels2.id)
      boards.all.panels2 = nil
      left(settings.get("other"))
    end
  end)
end

-- Asks in the window where the click was.
function boards.confirm(question, word, fn)
  boards.calls = {}
  if boards.current then
    boards.send(boards.current, { t = "confirm", question = question, word = word, call = boards.call(boards, fn) })
  end
end

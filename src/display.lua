-- The colors of the game's text and the gags. Every change goes to the game as the command that a player would type, and
-- the panel shows what the game then says, also after somebody typed one.
local boards, display, panels, state = StickMUD.boards, StickMUD.display, StickMUD.panels, StickMUD.state
local capital = state.capital

local pages = { { "messages", "Messages" }, { "gags", "Gags" }, { "channels", "Channels" }, { "links", "Links" },
  { "styles", "Headings" } }

local panel = { id = "display", title = "Colors", icon = "gear", topics = { "display" }, page = "messages",
  open = { messages = { combat = true }, channels = { channels = true }, links = { links = true },
    styles = { styles = true }, gags = { combat = true }, edit = { color = true } } }

local function again()
  panels.refresh("display")
end

-- A click that sends something. The panel is drawn again when the game has answered.
local function does(fn, ...)
  local args, count = { ... }, select("#", ...)
  return boards.call(panel, function() fn(unpack(args, 1, count)) end)
end

local function turns(fn)
  return boards.call(panel, function()
    fn()
    again()
  end)
end

-- What the page needs to write words as the game would.
local function painted(look)
  local dark = state.display.background ~= "light"
  local fore = display.hex(look.color) or dark and "#c0c0c0" or "#000000"
  local back = display.hex(look.back) or dark and "#000000" or "#ffffff"
  local on, lines = look.effects, {}
  if on.reverse then
    fore, back = back, fore
  end
  for _, one in ipairs({ { "underline", "underline" }, { "strikethru", "line-through" },
    { "strikethrough", "line-through" }, { "overline", "overline" } }) do
    if on[one[1]] then
      lines[#lines + 1] = one[2]
    end
  end
  local kind = on.underline ~= "on" and on.underline or nil
  return { kind = kind, line = display.hex(look.line), color = fore, back = back, bold = on.bold and true or nil, italic = on.italic and true or nil,
    lines = lines[1] and table.concat(lines, " ") or nil }
end

local function gagPicks(item)
  local hidden = display.hidden(item)
  return { { text = capital(item.shown), chosen = not hidden, name = item.name .. ": " .. item.shown,
    call = does(display.gag, item, "show") }, { text = capital(item.hidden), chosen = hidden,
    name = item.name .. ": " .. item.hidden, call = does(display.gag, item, "hide") } }
end

-- A title that opens and closes what is under it. Returns whether it is open.
local function fold(blocks, list, id, text)
  local open = panel.open[list]
  blocks[#blocks + 1] = { kind = "fold", key = "fold " .. id, text = text, open = open[id] or false,
    call = turns(function() open[id] = not open[id] or nil end) }
  return open[id]
end

-- ---- The lists --------------------------------------------------------------------------------------------------

local function edits(tab, group, item)
  local key = "set " .. group.id .. " " .. (item and item.id or "")
  return key, turns(function()
    panel.editing, panel.from = { tab = tab, group = group.id, item = item and item.id }, key
  end)
end

local function addGroup(blocks, tab, group)
  if tab == "gags" and group.command then
    local hidden = 0
    for _, item in ipairs(group.items) do
      hidden = hidden + (display.hidden(item) and 1 or 0)
    end
    blocks[#blocks + 1] = { kind = "hint", text = string.format("%s: %d of %d hidden or shortened.",
      capital(group.desc or group.name), hidden, #group.items) }
    blocks[#blocks + 1] = { kind = "picks", name = group.name, picks = {
      { text = "Hide all", key = "hide " .. group.id, call = does(display.gag, group, "hide") },
      { text = "Show all", key = "show " .. group.id, call = does(display.gag, group, "show") } } }
  elseif group.command then
    local key, call = edits(tab, group)
    blocks[#blocks + 1] = { kind = "setting", key = key, name = "All of " .. group.name, note = capital(group.desc),
      call = call }
  end
  -- The groups above it hold each of these already.
  for _, item in ipairs(group.id == "others" and {} or group.items) do
    if tab == "gags" then
      blocks[#blocks + 1] = { kind = "setting", key = "set " .. group.id .. " " .. item.id, name = capital(item.name),
        note = display.hidden(item) and item.hiddenDesc or item.shownDesc, picks = gagPicks(item) }
    else
      local value = state.display[tab][item.id]
      local gag = tab == "messages" and display.gagOf(item.id)
      local key, call = edits(tab, group, item)
      blocks[#blocks + 1] = { kind = "setting", key = key, name = item.name, note = capital(item.desc), call = call,
        look = painted(display.read(tab, value)), says = display.words(tab, value), picks = gag and gagPicks(gag) or nil }
    end
  end
end

local function addList(blocks)
  local tab, any = panel.page, false
  if tab ~= "gags" then
    blocks[#blocks + 1] = { kind = "hint", text = "Click a name to change how it looks." }
  end
  for _, group in ipairs(state.displayCatalog.groups) do
    if group.tab == tab then
      any = true
      if fold(blocks, tab, group.id, group.name) then
        addGroup(blocks, tab, group)
      end
    end
  end
  if not any then
    blocks[#blocks + 1] = { kind = "hint", text = tab == "links"
      and "Your links can't be colored here, because MudForge did not say that it shows links."
      or "The game has nothing to set here." }
  end
end

-- ---- The editor -------------------------------------------------------------------------------------------------

local function addEffects(blocks, about)
  local plain, others = {}, {}
  for _, effect in ipairs(display.effects(about.tab)) do
    local now = display.effectNow(about, effect.name)
    if #effect.values > 2 then
      local picks = {}
      for i, value in ipairs(effect.values) do
        picks[i] = { text = capital(value), chosen = now == value, key = effect.name .. " " .. value,
          name = effect.name .. ": " .. value, call = does(display.setEffect, about, effect, value) }
      end
      others[#others + 1] = { kind = "picks", name = effect.name, title = capital(effect.name), picks = picks }
    else
      plain[#plain + 1] = { text = capital(effect.name), chosen = now == "on", key = "effect " .. effect.name,
        call = does(display.setEffect, about, effect, now == "on" and "off" or "on") }
    end
  end
  blocks[#blocks + 1] = { kind = "picks", name = "Effects", picks = plain }
  for _, one in ipairs(others) do
    blocks[#blocks + 1] = one
  end
end

local function addColors(blocks, about, what, title)
  local now = display.colorNow(about, what)
  if not fold(blocks, "edit", what, title .. ": " .. now) then
    return
  end
  local swatches = { now ~= "none" and { text = "None", key = what .. " none", name = title .. ": none",
    call = does(display.setColor, about, what) } or nil }
  for _, name in ipairs(state.displayCatalog.colors) do
    swatches[#swatches + 1] = { text = name, hex = display.hex(name), chosen = now == name, key = what .. " " .. name,
      name = title .. ": " .. name, call = does(display.setColor, about, what, name) }
  end
  blocks[#blocks + 1] = { kind = "swatches", swatches = swatches }
end

local function addEditor(blocks, about)
  local item = about.one
  blocks[#blocks + 1] = { kind = "sample", text = about.name, look = painted(display.lookOf(about)) }
  if about.desc then
    blocks[#blocks + 1] = { kind = "hint", text = capital(about.desc) .. "." }
  end
  blocks[#blocks + 1] = { kind = "hint", text = item
    and "Now: " .. display.words(about.tab, state.display[about.tab][item.id]) or "A change here goes to all of them." }
  local gag = item and about.tab == "messages" and display.gagOf(item.id)
  if gag then
    blocks[#blocks + 1] = { kind = "picks", name = gag.name, picks = gagPicks(gag) }
  end
  addEffects(blocks, about)
  addColors(blocks, about, "color", "Text color")
  addColors(blocks, about, "back", "Background")
  if about.tab == "links" then
    addColors(blocks, about, "line", "Line color")
  else
    blocks[#blocks + 1] = { kind = "button", call = does(display.setPlain, about),
      text = about.tab == "styles" and "The game's own color" or "No color or effects" }
  end
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel:build()
end

function panel:draw()
  state.askDisplay()
end

function panel:view()
  if not (state.display and state.displayCatalog) then
    return { kind = "blocks", blocks = { { kind = "words", text = state.display and "Asking the game for its colors."
      or "Your colors and gags show here once the game has told of them. Until then, type colors or gag." } } }
  end
  local about = display.subject(self.editing)
  local buttons, blocks = {}, {}
  if about then
    buttons[1] = { text = "Back", key = "back", name = "Back to the list",
      call = turns(function() self.editing = nil end) }
  end
  buttons[#buttons + 1] = { text = "Undo", key = "undo", name = "Take back your last change",
    call = does(display.undo, self.page) }
  blocks[1] = { kind = "bar", buttons = buttons }
  if about then
    addEditor(blocks, about)
    return { kind = "blocks", blocks = blocks, at = "edit " .. (self.from or ""), focus = "back" }
  end
  local picks = {}
  for i, page in ipairs(pages) do
    picks[i] = { text = page[2], chosen = page[1] == self.page, key = "page " .. page[1],
      call = turns(function() self.page = page[1] end) }
  end
  blocks[2] = { kind = "picks", name = "Kinds of settings", picks = picks }
  addList(blocks)
  return { kind = "blocks", blocks = blocks, at = self.page, keep = true, focus = self.from }
end

panels.register(panel)

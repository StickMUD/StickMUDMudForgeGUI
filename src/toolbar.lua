-- The buttons in MudForge's toolbar that show and hide the windows. A phone has no toolbar.
StickMUD.toolbar = StickMUD.toolbar or {}

local toolbar = StickMUD.toolbar
local boards, settings, timers = StickMUD.boards, StickMUD.settings, StickMUD.timers

local buttons = {
  { name = "panels", label = "Panels", tip = "Show or hide the StickMUD panels" },
  { name = "panels2", label = "Players", tip = "Show or hide the second window of StickMUD panels" },
  { name = "chat", label = "Chat", tip = "Show or hide the StickMUD chat" },
  { name = "vitals", label = "Vitals", tip = "Show or hide your health and effects" },
}
local bar

local function showing(name)
  local board = boards.all[name]
  return board ~= nil and getWidgetProperty(board.id, "visible") == true
end

-- A window can also be closed by its cross or by MudForge's own buttons, and MudForge does not tell of them all.
local function follow()
  for _, button in ipairs(buttons) do
    local on = showing(button.name)
    if button.on ~= on then
      button.on = on
      bar.set(button.name, on)
    end
  end
end

-- Forced, as a window that the player closed stays closed otherwise.
local function press(button, on)
  local board = boards.all[button.name]
  if not board then
    return false
  end
  button.on = on
  if on then
    showWidget(board.id, true)
  else
    hideWidget(board.id, true)
  end
end

function toolbar.start()
  -- An older MudForge has none.
  bar = toolbarArea and toolbarArea("windows", { title = "StickMUD" })
  if not bar then
    return
  end
  for _, button in ipairs(buttons) do
    button.on = showing(button.name)
    bar.toggle(button.name, { label = button.label, tooltip = button.tip, on = button.on,
      hidden = button.name == "panels2" and not settings.get("second"),
      click = function(on) return press(button, on) end })
  end
  StickMUD.bus.on("settings", "toolbar", function(key)
    if key == "second" then
      bar.set("panels2", { hidden = not settings.get("second") })
    end
  end)
  timers.every("toolbar", follow)
end

plugin = {
  id = "stickmud",
  name = "StickMUD",
  version = "@VERSION@",
  author = "Tamarindo@StickMUD",
  description = "Panels, chat and vitals for playing StickMUD.",
}

loadModule("compat.lua")
loadModule("shared/Core_Bus.lua")
loadModule("shared/Core_LookData.lua")
loadModule("shared/Core_Timers.lua")
loadModule("shared/Core_Realms.lua")
loadModule("shared/Core_State.lua")
loadModule("shared/Core_Looks.lua")
loadModule("page.lua")
loadModule("settings.lua")
loadModule("typing.lua")
loadModule("shared/Core_Display.lua")
loadModule("boards.lua")
loadModule("parts.lua")
loadModule("shared/Parts_Things.lua")
loadModule("card.lua")
loadModule("shared/Panel_Room.lua")
loadModule("shared/Panel_Bag.lua")
loadModule("character.lua")
loadModule("shared/Panel_Effects.lua")
loadModule("shared/Panel_Skills.lua")
loadModule("shared/Panel_Players.lua")
loadModule("flair.lua")
loadModule("party.lua")
loadModule("shared/Panel_Events.lua")
loadModule("shared/Panel_Help.lua")
loadModule("display.lua")
loadModule("chat.lua")
loadModule("vitals.lua")
loadModule("toolbar.lua")
loadModule("map.lua")
loadModule("commands.lua")

function init()
  StickMUD.settings.load()
  StickMUD.boards.start()
  StickMUD.chat.start()
  StickMUD.vitals.start()
  StickMUD.toolbar.start()
  StickMUD.map.start()
  StickMUD.card.start()
  StickMUD.commands.start()
  StickMUD.compat.start()
  StickMUD.looks.start()
  StickMUD.state.start()
end

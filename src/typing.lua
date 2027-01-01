StickMUD.typing = StickMUD.typing or {}

local typing = StickMUD.typing

-- Which buttons were pressed since the player connected, for the shared script with the choices.
typing.chosen = typing.chosen or {}

StickMUD.bus.on("connected", "typing", function()
  typing.last, typing.chosen = nil, {}
  StickMUD.bus.emit("chosen")
end)

-- Whether a command may go to the game now. If not, the player is told why.
function typing.mayGo()
  local why = StickMUD.state.notSignedIn()
  if why then
    echo("Not sent. " .. why, "#ffaa55")
  end
  return not why
end

-- Puts the start of a command on the command line for the player to finish. MudForge does not tell a plugin what is
-- typed there, so it takes the place of that.
function typing.lead(command)
  if typing.mayGo() then
    focusPrompt(command .. " ")
  end
end

-- The backslash keeps the game from putting the player's own aliases there in place of a command of ours. show prints
-- the command in the terminal. True when it was sent.
function typing.press(command, show)
  if command:find("[%c]") or not typing.mayGo() then
    return false
  end
  if show then
    echo("> " .. command, "#a7aaa8")
  end
  sendDirect("\\" .. command)
  return true
end

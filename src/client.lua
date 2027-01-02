-- What the panels need to know of the client they run in. The page for BeipMU has a file of its own in place of this one.
StickMUD = StickMUD or {}
StickMUD.client = {
  name = "MudForge",
  -- Whether the windows have title bars, can be closed, and have a map that can be a landscape beside them.
  titleBars = true,
  closes = true,
  landscape = true,
  connects = "To show them, MudForge asks whether StickMUD may connect to supporters.stickmud.com. Choose Always Allow.",
  links = "Your links can't be colored here, because MudForge did not say that it shows links.",
  sound = "MudForge's own speaker icon turns all sound off at once. What is playing is in its settings, under Audio.",
}

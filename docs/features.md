# What each client has

`tools/features.py` writes this page from `features.json` here, in `beipmu`, and in the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Change it there.

The web client on [play.stickmud.com](https://play.stickmud.com) runs the GUI for Mudlet, so it has what Mudlet has.

- **Yes:** the client has it, and a test keeps it.
- **In its own way:** the client serves the same need with what its platform offers.
- **No:** the platform can't do it, or it was decided against.
- **Planned:** decided, and not built yet.
- **Not decided:** nobody has said yes or no yet.

| Feature | Mudlet | MudForge | BeipMU | Why or how |
| --- | --- | --- | --- | --- |
| Room: who and what is here, with what can be done with each | Yes | Yes | Yes | |
| Bag: gold, the bank and what is carried, also inside containers | Yes | Yes | Yes | |
| Character: experience, stats, conditions, equipment and the session | Yes | Yes | Yes | |
| Character: the guild's level, rank, post and powers | Yes | Yes | Yes | |
| Effects: afflictions, defenses and abilities, with their times | Yes | Yes | Yes | |
| Skills: what is trained, and what was trained in this session | Yes | Yes | Yes | |
| Players: who is on, with a filter | Yes | Yes | Yes | |
| A player's card, with Find, Invite and a box for a tell | Yes | Yes | Yes | |
| A player's honors as icons on the card | Yes | Yes | Yes | |
| The looks of supporters: hearts, words, clan tags, and all nine parts of flair in the list and on the card | Yes | Yes | Yes | |
| A switch that keeps other players' flair still | Yes | In its own way | In its own way | Nothing moves while the player's system is set to reduce motion. |
| Your flair: try on every part of a look and wear it | Yes | Yes | Yes | |
| Support: what each tier adds, and buttons to support the game | Yes | Yes | Yes | |
| Party: each member's health, spell points and fatigue | Yes | Yes | Yes | |
| Events: what runs, the leaders, and what comes next | Yes | Yes | Yes | |
| Help: the game's help pages by category, with a filter | Yes | Yes | Yes | |
| Colors: effects, colors and hiding for each message, channel, link and heading | Yes | Yes | Yes | |
| Chat in tabs, with times, replies and a count of what is unread | Yes | Yes | Yes | |
| Chat shows each channel in the colors that the player gave it | Yes | Yes | Yes | |
| Vitals: the character's points, the enemy, and effects that run out | Yes | Yes | Yes | |
| More room for the effects beside the vitals: a row of their own | Yes | In its own way | In its own way | The effects in the window Vitals go on in the next row when one is full. |
| A bar with the vitals for a small screen | Yes | In its own way | No | On a phone, MudForge puts a strip of its own gauges above the quick actions. BeipMU: It runs only on Windows. |
| A banner for a special moment, such as a new level | Yes | Yes | Yes | |
| The map in a panel, with the exits as a compass | Yes | In its own way | In its own way | MudForge has a map of its own, and the panel Room has the exits. BeipMU: The panel Room has the exits. |
| Watch: the game's videos in a panel | Yes | No | Planned | MudForge plays only the sound of a video from the game. The game sends videos only in its media test room. BeipMU: They can play in the panel, and come in a later version. |
| Buttons for channels and for each kind of sound | Yes | Yes | Yes | |
| A speaker that turns all sound off and on, and shows which | Yes | In its own way | In its own way | MudForge has a speaker icon of its own. A click on it mutes the game's sound. BeipMU: It plays the sound itself. |
| Three layouts, and panels that can go to another place or be turned off | Yes | In its own way | In its own way | MudForge arranges the windows itself, and there is a second window for panels. BeipMU: The windows are in one panel, which BeipMU docks. There is a second window for panels. |
| Colors for day and for night | Yes | Yes | Yes | |
| An accent color in place of gold | Yes | Yes | Yes | |
| The game's own window takes the interface's background | Yes | In its own way | No | The player sets it in MudForge's settings. The README has the two colors. BeipMU: Its colors are set in its own settings. |
| A text size for each panel, in its menu | Yes | In its own way | In its own way | One size for all windows, with a command. BeipMU: One size for all windows, in Settings. |
| Names and roles for a screen reader on all that can be used | Yes | In its own way | In its own way | The page of each window names its controls and says aloud what changed. |
| The map as a landscape that you walk through | No | Yes | No | MudForge's own map does this. BeipMU: It has no map that a page can draw on. |
| Buttons in the client's toolbar that show and hide the windows | No | Yes | No | In Mudlet the panels are part of its window, with a rail of icons. BeipMU: A page can't add buttons to its toolbar. |
| Title bars that can be turned off | No | Yes | No | In Mudlet the panels are part of its window and have no title bars. BeipMU: The windows are in one panel and have no title bars. |
| A question before the supporter service is asked for anything | No | Yes | Yes | MudForge itself asks the player for permission, so the interface first says what it is for. |
| A command that lists the interface's own commands | No | Yes | No | In Mudlet only the panel Settings has these choices. BeipMU: A page can't read what is typed in the game's window. The panel Settings has all the choices. |
| A command line in the panel | No | No | Yes | BeipMU can't give the keyboard back to the game's window after a click in the panel. |

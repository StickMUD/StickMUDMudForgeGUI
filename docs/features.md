# What each client has

`tools/features.py` writes this page from `features.json` here and in the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Change it there.

The web client on [play.stickmud.com](https://play.stickmud.com) runs the GUI for Mudlet, so it has what Mudlet has.

- **Yes:** the client has it, and a test keeps it.
- **In its own way:** the client serves the same need with what its platform offers.
- **No:** the platform can't do it, or it was decided against.
- **Planned:** decided, and not built yet.
- **Not decided:** nobody has said yes or no yet.

| Feature | Mudlet | MudForge | Why or how |
| --- | --- | --- | --- |
| Room: who and what is here, with what can be done with each | Yes | Yes | |
| Bag: gold, the bank and what is carried, also inside containers | Yes | Yes | |
| Character: experience, stats, conditions, equipment and the session | Yes | Yes | |
| Character: the guild's level, rank, post and powers | Yes | Not decided | Worth adding. Its data is there already. |
| Effects: afflictions, defenses and abilities, with their times | Yes | Yes | |
| Skills: what is trained, and what was trained in this session | Yes | Yes | |
| Players: who is on, with a filter | Yes | Yes | |
| A player's card, with Find, Invite and a box for a tell | Yes | Yes | |
| A player's honors as icons on the card | Yes | Not decided | The card has the same facts as rows of text. |
| The looks of supporters: hearts, words, clan tags, and all nine parts of flair in the list and on the card | Yes | Yes | |
| A switch that keeps other players' flair still | Yes | In its own way | Nothing moves while the player's system is set to reduce motion. |
| Your flair: try on every part of a look and wear it | Yes | Yes | |
| Support: what each tier adds, and buttons to support the game | Yes | Not decided | "Your flair" has the links to support the game as text. |
| Party: each member's health, spell points and fatigue | Yes | Yes | |
| Events: what runs, the leaders, and what comes next | Yes | Yes | |
| Help: the game's help pages by category, with a filter | Yes | Yes | |
| Colors: effects, colors and hiding for each message, channel, link and heading | Yes | Yes | |
| Chat in tabs, with times, replies and a count of what is unread | Yes | Yes | |
| Chat shows each channel in the colors that the player gave it | Yes | Not decided | Worth adding. Most of what it needs is there already. |
| Vitals: the character's points, the enemy, and effects that run out | Yes | Yes | |
| More room for the effects beside the vitals: a row of their own | Yes | In its own way | The effects in the window Vitals go on in the next row when one is full. |
| A bar with the vitals for a small screen | Yes | Not decided | Find out first how the windows look on a phone. |
| A banner for a special moment, such as a new level | Yes | Not decided | Worth adding. The shared scripts report the moments already. |
| The map in a panel, with the exits as a compass | Yes | In its own way | MudForge has a map of its own, and the panel Room has the exits. |
| Watch: the game's videos in a panel | Yes | Not decided | Find out first what MudForge does with a video from the game. |
| Buttons for channels and for each kind of sound | Yes | Not decided | The game's own commands do the same. |
| A speaker that turns all sound off and on, and shows which | Yes | Not decided | The game's own commands do the same. |
| Three layouts, and panels that can go to another place or be turned off | Yes | In its own way | MudForge arranges the windows itself, and there is a second window for panels. |
| Colors for day and for night | Yes | Yes | |
| An accent color in place of gold | Yes | Not decided | |
| The game's own window takes the interface's background | Yes | Not decided | |
| A text size for each panel, in its menu | Yes | In its own way | One size for all windows, with a command. |
| Names and roles for a screen reader on all that can be used | Yes | In its own way | The page of each window names its controls and says aloud what changed. |
| The map as a landscape that you walk through | No | Yes | MudForge's own map does this. |
| Buttons in the client's toolbar that show and hide the windows | No | Yes | In Mudlet the panels are part of its window, with a rail of icons. |
| Title bars that can be turned off | No | Yes | In Mudlet the panels are part of its window and have no title bars. |
| A question before the supporter service is asked for anything | No | Yes | MudForge itself asks the player for permission, so the interface first says what it is for. |
| A command that lists the interface's own commands | No | Yes | In Mudlet the panel Settings has these choices. |

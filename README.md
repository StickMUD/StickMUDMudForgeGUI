# The StickMUD GUI for MudForge

Panels, gauges, a chat window and player cards for playing [StickMUD](https://www.stickmud.com) in
[MudForge](https://mudforge.org). It is the sister of the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI) and shares its icons, colors and the scripts that read
the game's data.

## Installing it

Connect to StickMUD with MudForge. The game offers the GUI, and MudForge asks whether to install it.

The GUI brings its own arrangement of the windows, which fits itself to the size of MudForge. MudForge keeps the one you
had, and puts it back when you uninstall the package.

After an update, restart MudForge, or reload the page in a browser. Until then it runs the version before.

## Making it yours

On a computer, **Panels**, **Chat** and **Vitals** in the bar at the bottom show and hide the windows, also one that you
closed with its cross. To move the buttons or take them off, right-click the bar and choose **Customize toolbar…**.

Type these in the game:

| Command | Does |
|---|---|
| `gui theme day` or `gui theme night` | changes the colors |
| `gui text 11` to `gui text 24` | changes the size of the text |
| `gui second on` or `off` | a second window of panels |
| `gui times on` or `off` | the time beside each line of chat |
| `gui titles on` or `off` | the title bars of the panels and the chat |
| `gui colors` | opens the colors of the game's text, and which messages are hidden |
| `gui flair` | opens your own look: colors, pictures and words |
| `gui show` | brings the windows back |
| `gui map` | says how to see the map as a landscape |
| `gui help` | lists these commands |

Without its title bar, drag a window by the dots above its tabs. The button beside them opens the settings of the
window. Hide a window with its button in the bar at the bottom.

`gui on` and `gui off` belong to the game: they say whether it offers a GUI at all.

## Hearts, colors and words

What players have chosen for their names and cards comes from StickMUD's supporter service, not from the game. The
service is asked for nothing until you press **Show them** in the list of players or in **Your flair**, unless a version
before 1.9.0 has told you about it already. MudForge then asks whether `stickmud` can reach `supporters.stickmud.com`.
Choose **Always Allow**. If you deny it, or press **No thanks**, everything else still works. After **No thanks**, **Your
flair** keeps the button in case you change your mind.

After **Deny**, or when the question closed by itself after 30 seconds, restart MudForge to be asked again. MudForge
keeps an **Always Deny** until you uninstall the package.

Your own look is in the panel **Your flair**, the one with the heart. You can also click your own name and press **Your
flair** on your card. Try on what you like, then press **Wear this**. A card shows all of it, as in the Mudlet GUI.
Nothing moves while your system is set to reduce motion.

In a browser, MudForge sends these requests through its own server, also the pass that lets you change your look. The
pass is for that one character's look only, and it ends after ten minutes.

## The graphical map

MudForge can draw its map as a landscape that you walk through. It is off until you switch it on, once in each world:
open the settings of the map with its cog, go to **Map Style**, and choose **Graphical RPG mode**. StickMUD then
tells the map who is in the room with you, the time and the weather, which doors are open, and what the buildings are.
It shows only the room you are in, and only what you can see there.

## Changing the code

`src/main.lua` is the plugin, the other files in `src` are its modules, and `src/ui` is the page that draws each window.
The files in `src/shared` come unchanged from the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Do not edit them here. To fetch them again, name the
folder with your clone of that repository, for example:

    python3 tools/sync.py ../StickMUDMudletGUI

Build the package and run the tests, with Python 3 and Lua 5.1:

    python3 tools/build.py
    lua5.1 tests/run.lua

`lua5.1 tools/preview.lua` writes `dist/preview.html`, which shows every window without MudForge.

## Releasing it

Wait until all that the version needs is live. 1.7.0 and later need version 0.3.0 of the supporter service and its proxy
file, or **Wear this** fails.

1. Change `VERSION`.
2. Build with the folder that the file will be downloaded from:
   `python3 tools/build.py https://github.com/StickMUD/StickMUDMudForgeGUI/releases/download/<version>`
3. Publish `dist/stickmud-mudforge-<version>.mfp` as a release with that version as its tag, marked as a pre-release. The
   game reads the releases from GitHub every hour, and offers a pre-release only to testers.
4. When it works for them, take the mark off. Everybody is offered it within the hour, or at once after
   `gui release refresh` in the game. Put the mark back to go back to the version before.

GitHub gives the game the sha256 of the file, and MudForge refuses a file that differs from it. So never replace the
file of a release: publish a new version.

## License

The code and the icons are under the [MIT License](LICENSE). The pictures belong to StickMUD Entertainment, LLC, and the
fonts are under the SIL Open Font License 1.1. [CREDITS.md](CREDITS.md) has the details.

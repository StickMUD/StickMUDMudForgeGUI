# The StickMUD GUI for MudForge

Panels, gauges, a chat window and player cards for playing [StickMUD](https://www.stickmud.com) in
[MudForge](https://mudforge.org). It is the sister of the
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI) and shares its icons, colors and the scripts that read
the game's data. [What each client has](docs/features.md) lists their features side by side.

## Installing it

Connect to StickMUD with MudForge. The game offers the GUI, and MudForge asks whether to install it.

The GUI brings its own arrangement of the windows, which fits itself to the size of MudForge. MudForge keeps the one you
had, and puts it back when you uninstall the package.

After an update, restart MudForge, or reload the page in a browser. Until then it runs the version before.

## Making it yours

On a computer, **Panels**, **Chat** and **Vitals** in the bar at the bottom show and hide the windows, also one that you
closed with its cross. To move the buttons or take them off, right-click the bar and choose **Customize toolbar…**.

The panel **Settings** has buttons for these choices, and for the channels and sounds. You can also type them in the
game:

| Command | Does |
|---|---|
| `gui theme day` or `gui theme night` | changes the colors |
| `gui accent gold` | changes the color of tabs, headings and buttons: `gold`, `fire`, `water`, `earth`, `wind`, `spirit`, or `auto` for the color of the realm you are in |
| `gui text 11` to `gui text 24` | changes the size of the text |
| `gui second on` or `off` | a second window of panels |
| `gui times on` or `off` | the time beside each line of chat |
| `gui titles on` or `off` | the title bars of the panels and the chat |
| `gui settings` | opens the panel **Settings** |
| `gui colors` | opens the colors of the game's text, and which messages are hidden |
| `gui flair` | opens your own look: colors, pictures and words |
| `gui show` | brings the windows back |
| `gui map` | says how to see the map as a landscape |
| `gui help` | lists these commands |

Without its title bar, drag a window by the dots above its tabs. The button beside them opens the settings of the
window. Hide a window with its button in the bar at the bottom.

`gui on` and `gui off` belong to the game: they say whether it offers a GUI at all.

To give the game's own window the background of the panels, open MudForge's settings and go to **Display**,
**Appearance**, **Terminal Colors**. Choose **Background**, and enter `#14171c` for night or `#e7e9e6` for day.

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
[GUI for Mudlet](https://github.com/StickMUD/StickMUDMudletGUI). Do not edit them here. To copy them again, fetch in your
clone of that repository, and name its folder, for example:

    git -C ../StickMUDMudletGUI fetch --all --tags
    python3 tools/sync.py ../StickMUDMudletGUI

It copies from `master` as it was fetched, and stops when a file was edited here.

Build the package and run the tests, with Python 3 and Lua 5.1. GitHub runs them for each pull request:

    python3 tools/build.py
    lua5.1 tests/run.lua
    python3 -m unittest tests/test_sync.py

`python3 tools/sync.py --check ../StickMUDMudletGUI` says whether the copy in `src/shared` is still what the GUI for
Mudlet has. GitHub runs that too. A copy that was edited here fails, and one that is only older gives a warning.

`lua5.1 tools/preview.lua` writes `dist/preview.html`, which shows every window without MudForge.

### How a feature reaches every client

StickMUD has an interface for Mudlet, which the web client on play.stickmud.com runs too, and this one. Each uses the
best that its client offers.

1. The game and the supporter service come first. What they add must not break a client that doesn't know it.
2. Plan for every client at once: it gets the feature, serves the same need in its own way, can't have it, or gets it
   later. That one client can't have it is never a reason to leave it out of the others.
3. The shared part goes into the GUI for Mudlet, with its tests and a line in its `features.json`.
4. Copy it here in the same piece of work, also when this interface doesn't show it yet. The tests then ask for an answer
   in `features.json` here. After that, `python3 tools/features.py` writes [the list](docs/features.md) again. An issue in
   the GUI for Mudlet says when the copy is behind. To close it, start the workflow "Compare MudForge's copy of the
   shared scripts" there once the copy is merged.
5. Each client is released when it is ready.
6. play.stickmud.com moves to the new GUI for Mudlet with a release of its own.
7. `help flair` in the game, and other pages that name clients, change once players have the release.

## For BeipMU

[BeipMU](https://github.com/BeipDev/BeipMU) is a client for Windows that can show a web page beside the game. The folder
`beipmu` has such a page. It runs the same scripts as MudForge: `host.lua` and `app.js` give them the functions that
MudForge has, and `line.js` is a command line, as BeipMU can't give the keyboard back after a click. What is different
is in `beipmu/client.lua` and `beipmu/features.json`.

Build it and run its tests with Node 24 and Chrome, after `python3 tools/build.py`:

    npm ci --prefix beipmu
    node beipmu/build.mjs
    npm test --prefix beipmu
    lua5.1 tests/run.lua --client beipmu

To see it with a game server on this computer, type
`node beipmu/tests/live.mjs <port> <name> <password> <picture>`. It signs in and saves a picture.

play.stickmud.com serves the page at `/beipmu/`, from a release here that the
[web client](https://github.com/StickMUD/StickMUDWebClient) names. To release it:

1. Raise `beipmu/VERSION`, and build with `node beipmu/build.mjs --release`.
2. `gh release create beipmu-<version> dist/stickmud-beipmu-<version>.zip --latest=false`. Without `--latest=false` it
   would take the place of MudForge's package as the latest release.
3. Name the version and the sha256 that the build printed in the web client, and release that.

## Releasing it

Wait until all that the version needs is live. 1.7.0 and later need version 0.3.0 of the supporter service and its proxy
file, or **Wear this** fails.

1. Change `VERSION`.
2. Fetch the GUI for Mudlet, and build with the folder that the file will be downloaded from:
   `python3 tools/build.py https://github.com/StickMUD/StickMUDMudForgeGUI/releases/download/<version>`
   This looks for your clone of the GUI for Mudlet beside this one, or where `--mudlet <path>` says. It stops when the
   copy in `src/shared` is behind. For a fix that can't wait, `--behind "<reason>"` goes on.
3. Publish `dist/stickmud-mudforge-<version>.mfp` as a release with that version as its tag, marked as a pre-release. The
   game reads the releases from GitHub every hour, and offers a pre-release only to testers.
4. When it works for them, take the mark off. Everybody is offered it within the hour, or at once after
   `gui release refresh` in the game. Put the mark back to go back to the version before.

GitHub gives the game the sha256 of the file, and MudForge refuses a file that differs from it. So never replace the
file of a release: publish a new version.

## License

The code and the icons are under the [MIT License](LICENSE). The pictures belong to StickMUD Entertainment, LLC, and the
fonts are under the SIL Open Font License 1.1. [CREDITS.md](CREDITS.md) has the details.

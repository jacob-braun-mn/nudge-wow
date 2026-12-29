# Nudge for WoW Forever

A small break reminder for World of Warcraft: Forever. Every 25 minutes it shows
a popup telling you to move and change posture, with a 25-second countdown and a
Done button.

It never appears during combat. If a fight starts while it's showing, it hides
and comes back about 5 seconds after the fight ends.

This is the in-game version of [nudge](https://github.com/jacob-braun-mn/nudge),
a menu bar reminder for Mac.

## Install on Windows

1. On this page, click the green **Code** button, then **Download ZIP**.
2. In your Downloads folder, right-click `nudge-wow-main.zip`, choose **Extract
   All**, then **Extract**.
3. Open the extracted folder until you see a folder named `Nudge`. There may be a
   second `nudge-wow-main` folder inside the first.
4. Open your WoW Forever folder. In the Battle.net app, select WoW Forever, click
   the gear next to **Play**, then **Show in Explorer**. Open `_forever_`, then
   `Interface`, then `AddOns`. The usual location is:

   ```
   C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns
   ```

   If `Interface` or `AddOns` doesn't exist, create it with exactly that name.
5. Copy the `Nudge` folder into `AddOns`. Windows may ask for administrator
   permission. When you're done, this file should exist:

   ```
   ...\_forever_\Interface\AddOns\Nudge\Nudge.toc
   ```

6. Close WoW completely if it's open, then start it again.
7. On the character screen, click **AddOns** and check that **Nudge** is on.
8. In game, type `/nudge now` to see the popup.

### If it doesn't work

- **Nudge isn't in the AddOns list:** the folder is probably one level too deep,
  such as `AddOns\nudge-wow-main\Nudge`. Move `Nudge` directly into `AddOns`.
  Also check that you used `_forever_` and not `_retail_` or `_classic_`.
- **It says "out of date" after a game patch:** get the latest version from this
  page. If there isn't one, turn on **Load out of date AddOns** in the list.
- **`/nudge` does nothing:** make sure the addon is on, then type `/reload`.

### Update or remove

To update, download the ZIP again and replace the `Nudge` folder in `AddOns`. Your
settings are stored separately, so you'll keep them. To remove Nudge, delete that
folder.

## Minimap icon

The icon on the edge of the minimap shows the minutes until the next nudge. Hover
over it for the exact time.

- **White number:** minutes until the next nudge.
- **Gray number:** paused, with the minutes left in the pause.
- **`!`:** a nudge is showing, or waiting for combat to end.

Drag the icon to move it around the minimap. Click it to open the settings.

## Settings

Go to **Options > AddOns > Nudge**, type the number of minutes between nudges, and
press Enter. It can be 1 to 240, and the default is 25. A new number restarts the
countdown.

The settings can't be opened from the icon during combat.

## Commands

| Command | What it does |
| --- | --- |
| `/nudge` | Show the time left and the list of commands |
| `/nudge now` | Show the reminder now |
| `/nudge every 20` | Change the interval, from 1 to 240 minutes |
| `/nudge pause 60` | Pause for that many minutes (60 if you leave it out) |
| `/nudge resume` | End a pause and restart the countdown |
| `/nudge sound` | Turn the sound on or off |

The interval, sound setting and icon position are remembered. The countdown restarts, and any
pause ends, when you log in or `/reload`.

If another break reminder is running on the same computer, pause it while you play.

## Change the message

Edit the `MESSAGE` line near the top of `Nudge/Nudge.lua`, copy the folder into
`AddOns` again, and type `/reload`.

After a game patch, the version numbers on the `## Interface` line of
`Nudge/Nudge.toc` may need updating. To see the current one in game, type
`/dump (select(4, GetBuildInfo()))`.

## Tests

You only need this if you change the code. The tests run the addon in a pretend
WoW client, using [LuaJIT](https://luajit.org) or Lua 5.1:

```sh
luajit tests/run.lua
```

## License

[MIT](LICENSE)

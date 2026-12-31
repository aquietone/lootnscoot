# Hailstone compatibility

lootnscoot runs on MacroQuest and on the Hailstone client. The differences are kept in `modules/client.lua`; on MacroQuest it calls the same functions as before.

This was written against Hailstone 0.7.8-nightly.20261227 using its changelog, source and program strings, and tested with simulated clients, using the Lua part of Hailstone's own ImGui layer. Looting, selling, banking and tribute have not been validated in game.

## Install on Hailstone

1. Copy this folder to `scripts/lua/lootnscoot` in the Hailstone folder.
2. Settings and databases go in `scripts/config/lootnscoot/LootNScoot/<server>/`. Hailstone gives each script its own folder below `scripts/config`, named after the script, which is where the first `lootnscoot` comes from. Scripts can't write anywhere else, so there is no `resources` folder. A prefix such as `[] ` is left out of the server name, so `[] Project Lazarus` uses `Project_Lazarus`, as on MacroQuest.
3. To keep existing rules, close MacroQuest and copy `AdvLootRules.db`, `Items.db` and `LootHistory.db` from `resources/LootNScoot/<server>/`, and the `.lua` settings from `config/LootNScoot/<server>/`, into that folder. If a database has a `-wal` file which isn't empty, copy that file too.

The server must allow scripts the `actions` permission for looting, selling and banking.

## What works differently

| MacroQuest | Hailstone |
| --- | --- |
| MQ2Nav plugin check | skipped, navigation is built in |
| `/lootall` | the loot window's Loot All button, answering its question |
| `/drop` when an item doesn't fit in any bag | the item stays on the cursor and looting pauses until `/lns resume` |
| `Item.CanUse` | class, race and required level are checked. Deity is not |
| `Window.Select`, `Window.SetText` | `/notify` with `listselect` and `newvalue` |
| `/executelink` | opens the item's display with `hailstone.inspect_item`, using the item ID in the link |
| `Spell.Inspect` when clicking a spell in the item details | does nothing |
| `LootChannel` set to a DanNet or EQBC channel (default `dgt`) | reports are shown on the looting character only. Set it to `g` for group chat |
| Group Commands menu, reload on other characters | sent with actors to group members running lootnscoot on the same computer |
| `${LNS}` TLO | not available |

If the client refuses `/destroy`, for example because it asks the player to confirm, the item is put back in a bag.

## User interface

Functions Hailstone's ImGui doesn't have get simple stand-ins: checkboxes for the toggles, text buttons for arrows and rule choices, letters or a cube for item icons, a plain text console, and a Menu button instead of the menu bar. The button which shows and hides the main window is labeled LNS. It is gold when there are new items and red while looting is paused. The items table shows all columns at first; hide them from its header menu. The Perf button is hidden without ImPlot.

## ImGui differences to keep in mind

Use `client.ImGui`, which adapts these functions on Hailstone. New ones which take an `ImVec2` may need an adapter too.

- `Button`, `SetNextWindowSize`, `SetNextWindowPos`, `SetNextWindowSizeConstraints` and the color functions take vectors. `PushStyleVar`, `BeginTable`, `BeginChild`, `Dummy`, `InvisibleButton` and `SetCursorPos` only take numbers.
- `BeginChild` takes true or false for the border in place of child flags.
- `MenuItem` is `(label, selected, enabled, shortcut)` and returns only whether it was pressed.
- `Begin` returns one value instead of two when the open argument is nil.
- `ImGuiKey` is `ImGui.Key`. There is no `ImGuiDir`, `ImGuiMod`, `ImGuiChildFlags` or `ImGuiTabBarFlags`, and some flags are missing from the others. `client.flags` makes a missing flag 0.
- `ImGuiCol` and `ImGuiStyleVar` lack some names too. `PushStyleColor` and `PushStyleVar` take a missing one as the text color or the opacity, without an error, so the themes skip those. The tab colors have their current names, such as `TabSelected`.

## Lua differences to keep in mind

- Hailstone uses Lua 5.5: a `for` loop's variable can't be assigned, and `%d` needs a whole number.
- Unknown TLOs and members give nil instead of an error, so guard numbers and strings read from them.
- `Me` is nil while zoning although `GameState` stays `INGAME`. At startup `client.waitUntilInGame` waits for a character before the modules that read it are loaded.
- There is no `package` table, `io` or `mq.Utils`. Scripts write only below `mq.configDir`.
- Numbers in actor messages arrive as decimals. `client.integers` turns them back.
- `/shift` and `/autoinv` don't exist, use `/shiftkey` and `/autoinventory`, which work on both clients.

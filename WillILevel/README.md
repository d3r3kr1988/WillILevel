# Will I Level

**Version 1.3.5:** Removes the XP-bar mouseover tooltip and keeps the overlay in an independent UIParent frame. The overlay is positioned from the XP bar's screen coordinates instead of being parented or anchored to Blizzard's XP-bar frame. Quest tooltips remain available.

**Will I Level** estimates the experience you would receive by turning in selected completed quests.

## What it does

- Draws one green overlay on the XP bar for completed quests currently included in the calculation.
- Ignores incomplete quests entirely.
- Provides a graphical quest-selection window with checkboxes for completed quests.
- Lets you include or exclude individual completed quests using the window or slash commands.
- Saves excluded quest selections by quest ID across reloads and restarts.
- Newly completed quests are included by default unless you explicitly exclude them.

Quest XP is read with `GetQuestLogRewardXP(questID)`, using the client's current-level reward value.

## Slash commands

- `/wil` — opens the completed-quest selection window.
- `/wil window` — opens the selection window.
- `/wil status` — prints included completed-quest XP and the level-up prediction in chat.
- `/wil list` — lists completed quests, their current inclusion status, and their XP.
- `/wil toggle <number>` — toggles the quest at that number in the latest `/wil list`.
- `/wil include <number>` — includes that quest.
- `/wil exclude <number>` — excludes that quest.
- `/wil all` — includes all currently completed quests.
- `/wil none` — excludes all currently completed quests.

The window shows each completed quest with a checkbox and its XP reward. The selected XP total and level-up prediction update as selections change. Use **Select All**, **Deselect All**, or **Close** at the bottom of the window. The window can be dragged and the quest list scrolls when needed.

Quest numbers are based on the current completed-quest list. Run `/wil list` immediately before using a numbered command. The saved selection itself is tied to quest ID, not the list number, so reordering the quest log will not change your choices.

`/wil all` clears exclusions for quests that are currently completed. It does not affect excluded quests that are no longer in the log; if those quests are later completed again, their saved exclusion will still apply.

## Installation

1. Replace the existing `WillILevel` folder with the updated folder.
2. Confirm the folder contains `WillILevel.toc` and `WillILevel.lua`.
3. Restart the client or use `/reload`.

The TOC declares interface version `16001`.


## Version 1.2.1 layout fix

The Deselect All button is now directly above Select All. The quest scroll area ends higher in the window, leaving a dedicated footer area for both buttons and Close, so quest rows cannot scroll underneath the buttons.


## Version 1.2.2 quest navigation

Quest names in the selection window are now clickable. Clicking a quest name opens the
Forever quest log in the World Map UI and selects that quest. The checkbox remains a
separate control for including or excluding the quest's XP.


## Version 1.2.3 quest-selection timing fix

Quest selection is now deferred briefly until the World Map / quest-log interface has finished opening. When available, the client's quest-details helper is also used before explicitly setting the selected quest. A legacy quest-log-index selection fallback is included for clients that do not expose `C_QuestLog.SetSelectedQuest`.


## Version 1.2.4

- Keeps the quest names in the popup in their original first-seen order during the current session.
- Selecting a quest can cause the game quest log to rebuild or reorder its entries; the popup now remembers each quest's position so its list does not jump around.

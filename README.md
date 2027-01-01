# Will I Level

Shows how much XP your quests are worth, right on your XP bar, in **WoW Forever**, and tells you whether turning them in will get you to the next level.

![The XP bar, with current XP in blue, finished quests in gray and planned quests in green](screenshots/xp-bar.png)

*Part of the XP bar: blue is the XP you have, gray is from finished quests, and green is from quests you plan to finish. These are custom colors. Finished quests start out green and planned quests start out blue.*

## Download and install

1. Go to the [latest release](https://github.com/d3r3kr1988/WillILevel/releases/latest) and download the `WillILevel` zip file listed under **Assets**.
2. Unzip it into your AddOns folder: `World of Warcraft\_forever_\Interface\AddOns`
3. Check that you end up with `AddOns\WillILevel\WillILevel.toc`.
4. Restart the game, or type `/reload` if you are updating.

## How to use it

Finished quests are counted for you. To choose which ones count, type `/wil` or click the minimap button.

![The quest window, listing finished quests with their XP and a prediction that says YES](screenshots/quest-window.png)

- **Completed** lists the quests you're ready to turn in. Untick any you want to leave out.
- **Planned Quests** lists quests you haven't finished yet. Tick the ones you want to count.
- **Options** changes the colors on the XP bar, and turns the sound, on-screen message and minimap button on or off.

The line near the top says whether your finished and planned quests add up to a new level. Click a quest's name to open it in your quest log.

## Good to know

- When your quests are worth enough to level, the addon tells you in chat, with a sound and a message on screen.
- Hover over a quest to see its XP and whether it's being counted.
- Your choices are saved for each character.

## Commands

| Command | What it does |
| --- | --- |
| `/wil` | Open the quest window |
| `/wil planned` | Open the Planned Quests tab |
| `/wil options` | Open the Options tab |
| `/wil status` | Show your quest XP and the prediction in chat |
| `/wil list` | List your finished quests in chat |
| `/wil all` or `/wil none` | Count all of your finished quests, or none of them |
| `/wil minimap` | Show or hide the minimap button |

## Requests and problems

Ask for a feature or report a problem [here](https://github.com/d3r3kr1988/WillILevel/issues/new/choose).

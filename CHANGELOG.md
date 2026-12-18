1.1.27

- LFG: the whisper text is now the single source of the message you send. Edits used to be ignored whenever a personal duty was selected, which sent the built-in "class duty level" line instead; personal duties now fill a {duty} placeholder like the other placeholders.
- LFG: the whisper text is saved as you type and again when the box loses focus, so it is still there after a reload, the placeholder list is shown under the box, and the old default template is migrated to the new one that includes {duty}.
- Settings are no longer a popup window: they are a top-level tab next to Guild Activities and LFG, with a group menu on the left (General, LFG, Guild Activities, Chat, Characters, Guild) and that group's settings on the right.
- Themes are reduced to Dark and Light; the native palette is gone, and a saved "native" choice falls back to Dark.

1.1.26

- LFG: local-leader entry maps are now covered for many more instances, including the Deadmines, Scholomance, Stratholme, Hyjal Summit, Onyxia's Lair, Blackrock Spire, Blackrock Depths, Razorfen Kraul, Razorfen Downs, Uldaman, Maraudon, the Sunken Temple, and the Halls of Thane, for both Chinese and English clients.
- LFG: instance names that contain an apostrophe, such as Zul'Farrak and Onyxia's Lair, now match their entry zones; the apostrophe used to break the comparison.
- LFG: local-leader matching now walks up to three parent maps instead of a single one, so a leader in a sub-zone still counts, while world and continent maps are skipped so an entire continent is never treated as local.
- LFG: the role/member filters and the excluded-class filter are now dropdowns whose rows hold a checkbox and a number box, with role and class icons on each row.
- LFG: the "Local members" filter is now called "Local leader" and lives in the filter panel.
- LFG: the "Local" checkbox moved next to the whisper section title instead of sitting on a row of its own.
- LFG: fixed the filter panel not showing after the window was closed and reopened; the panel and the Filters button now always agree.
- LFG: refresh no longer hangs. Slow or partial results are painted as they arrive, a timeout unlocks the refresh button and says it is still waiting, and "searching" and "waiting for the server" are shown as separate states instead of looking like an empty result.

1.1.25

- Window resizing now works from all four edges and corners; previously the width could not be dragged.
- Dragging the left or bottom edge keeps the opposite edge in place, and size limits no longer snap the window smaller.
- The window now opens compact unless you have explicitly chosen the full window.
- The title-bar window toggle is now labeled by its destination: "寻求组队" in the full window and "公会活动" in the compact one, with matching tooltips.
- The compact window shows "寻求组队" next to the WGA wordmark.
- The compact window shows a dim "拖动边缘可缩放" hint that truncates instead of wrapping on narrow widths, explains resizing and per-mode sizes on hover, and stays hidden in the full window.
- LFG: the compact window now also shows the exact-match and local-members checkboxes, with the toolbar tightened so the controls do not overlap.
- LFG: the group list returns to the top after a refresh or a new search.
- LFG: listing rows and tooltips show only the leader's map name, and the playstyle tag is gone.
- LFG: the Filters button and the filter panel stay in sync after closing and reopening the window.
- LFG: groups for Blackrock Depths, Barrow Deeps, and Dire Maul are now recognized when the leader is in a nearby zone.

1.1.24

- The main window can now be resized by dragging any edge or corner. Minimum sizes keep the lists and toolbars from overlapping, and the layout reflows while you drag.
- Fixed resize grips on the left/right edges and the four corners: they now straddle the window border, sit above the window's content, and the frame itself falls back to edge detection, so the width can be dragged as well as the height.
- Dragging an edge or corner no longer changes the mouse cursor. The client only ships diagonal resize cursors, which look wrong on edges and corners, so the default arrow is kept; resizing itself works exactly as before.
- The full window and the compact window each remember their own size, restored the next time the window opens.
- Added a window-size button on the title bar, next to Close, to switch between the full window and a compact window. The choice is remembered between sessions.
- The compact window shows only Looking For Group: the tab bar and the other modules are hidden, along with search, exact match, filters, and create.
- The minimap button now uses LibDataBroker + LibDBIcon (bundled with the addon) instead of a hand-drawn button that re-anchored itself on a timer.
- When a button collector (ElvUI, MBB, etc.) takes the minimap button over, it is no longer force-positioned; the hide/show setting still applies.
- The saved minimap position is migrated from the old angle value to LibDBIcon's minimapPos, so existing setups keep their spot.
- LFG: after a refresh (manual refresh or new search results) the group list scrolls back to the top, in both the full and the compact window.
- LFG: listing rows now show only the leader's map name instead of the "队长在" prefix; the row tooltip shows the same.
- LFG: listing rows no longer show the playstyle tag (休闲 / 认真 / 专家).
- The compact window shows "寻求组队" next to the logo, styled like the WGA wordmark.
- The compact window shows a dim "Drag an edge to resize" hint next to the wordmark; it truncates instead of wrapping when space is tight, explains resizing and per-mode sizes on hover, and stays hidden in the full window.

1.1.23

- Fixed the error spam inside battlegrounds: protected "secret" values from chat and group APIs are detected and skipped instead of being compared, concatenated, or used as table keys.
- Fixed the guild activity list failing to load as a whole file: module constants no longer exceed the 200 top-level local limit.
- Guild activities: rows with more than 5 members now use the same tank/healer/damage summary as LFG instead of member icons.
- Guild activities: non-battleground activities no longer read party members while you are in a battleground.
- Chat: channel messages received inside a battleground are no longer recorded.
- LFG: filters now include a minimum and maximum group size.

1.1.22

- Added three level-60 raids to the Forever catalog: Barrow Deeps, Hyjal Summit, and Onyxia's Lair.
- Guild activities: dungeons and raids are now separate categories, with dedicated filters, creation options, and instance pickers.
- Raid activities require at least one selected raid, and only raids that fit the host's level are listed.
- LFG: the category dropdown now includes raids, sorted right after dungeons.

1.1.21

- LFG: added an "Exact match" checkbox. When several activities are selected, only groups whose activities match all of them exactly are shown.
- The create button is now split by page: "Create Guild Activity" sits on the guild activities toolbar, and "Create LFG" on the LFG toolbar opens the game's premade group creation panel.
- LFG: renamed the "Settings" button to "Filters".
- Guild activities: removed the status text below the toolbar.
- Search boxes now show an in-box hint instead of a separate "Search" label.

1.1.20

- Private chat: only the latest 80 messages are rendered, with cached line layout, so the transcript scrolls smoothly.
- Left player/channel list is now sorted by last message time, newest first.
- LFG: replaced "Block" with "Report", which reports the listing to the game and adds the leader to the local blacklist.
- Temporarily disabled the ad keyword filter because listing descriptions are unreadable Kstrings.

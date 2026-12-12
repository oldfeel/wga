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

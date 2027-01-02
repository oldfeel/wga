1.1.45

- Bags: manage selling, disenchanting, discarding and purchasing in one window, with per-character selections, ignore lists and filters. Equipment sets and selected consumables are protected from sale.
- Consumables: browse class-specific recommendations, save selections per character and search the auction house. The assistant shows available buffs and selected out-of-stock items, with quick food and drink buttons and combat-safe reminders.
- Services: the former charity page supports additional service categories and duty settings.
- Characters: talent bindings include warrior stance and action-bar options.
- Class: the warrior Battle Shout monitor is available again.

1.1.44

- Characters: each talent row in Settings → 角色 now shows the same spec summary as the mouse tooltip, such as 防护(0/35/16).
- Characters: Settings → 角色 can bind each talent group to an equipment set and a Cooldown Manager layout. Switching talents can auto-equip that set and switch the cooldown layout. An optional switch, off by default, can also change talent and cooldown layout after you equip a bound set.

1.1.43

- Gear upgrades: saving the dungeon cache no longer errors when an equipped slot returns no item id. Unreadable or restricted slot ids are stored as 0.

1.1.42

- Characters: opening the 3D preview no longer hits a stack overflow while the model dresses. Dressing no longer re-enters itself when the model finishes loading.

1.1.41

- Characters: the character page can switch between a 2D portrait and a 3D model dressed from the current outfit or another character's snapshot. Drag to turn the model, and scroll to zoom.
- Instance lock: a movable icon near the player portrait records dungeon and raid entries and lock messages for the last 24 hours. Click it to open the list.
- Class: the warrior Battle Shout monitor shows only in combat. Remaining time is kept from the out-of-combat aura read.
- Charity: the left side lists Buff, portal, teleport, lockbox, and layer switch. Duty settings can add a note that duty players can see.
- Charity: the layer-switch page can query players in the current zone and whisper a custom invite request. The result list can be searched by subzone, name, or class, and 同一位置 fills the player's current subzone.
- Chat: pausing a group also hides matching public channel messages, and matching say and yell, including their speech bubbles. Own messages stay visible.
- Chat: the chat page can search names and message text. While the search box has text, refresh pauses. Clearing the search resumes refresh.
- Chat: messages show the time. Today is HH:MM; other days are MM-DD HH:MM.

1.1.40

- Chat: group pause is saved per character and stays paused after reload.
- Chat: group keywords are shown in a wrapping row, and each keyword has a delete button in its top-right corner.
- Chat: enchant, dungeon, raid, and battleground groups also match common shouts that omit 附魔, 副本, 团本, or 战场. Weekly dungeon shouts with 周常 go to both Quests and Dungeons. Existing characters pick up the new keywords once, and stored messages are regrouped.
- Gear upgrades: opening the auction house loads the 装备提升 tab again. Buyout prices show gold, silver, and copper.
- Bags: upgrade gains show again after login when bag marks are on.

1.1.39

- Chat: pausing a group stops that group from collecting new messages, the same way mute hides a player. Other groups keep collecting. Hovering the pause button explains this. Switching groups leaves the paused group paused.

1.1.38

- Modules: chat, orders, gear upgrades, group finder, charity, guild activities, tooltips, merchant helpers, and class helpers are separate addons. Each can be turned off in the addon list, and most load only when needed.
- Characters: after a talent change, the spec name is read from talent points when the game leaves it empty. A single talent group is labeled 天赋.
- Enchant orders: recipes often shouted in chat are favorited once per character. Armor kits keep only the highest tier: 毛皮护甲片, 秘法毛皮护甲片, and 力效毛皮护甲片.
- Class: warriors get a Battle Shout monitor under the player portrait. It shows the remaining time, can be dragged, and in the last 30 seconds or with no buff the icon grows and flashes gold or red. The switch is under Settings → Class → Warrior and defaults on.

1.1.37

- Merchant: Settings → General can turn on auto repair, guild repair first, and selling gray junk. All three default off. Opening a merchant repairs gear or sells gray non-quest junk the vendor will buy, then chat lists the summary.
- Bags and quest rewards: upgradeable gear keeps the item level at the top left and shows the gain at the bottom right. Settings → General can turn this off. It defaults on, uses the current spec weights, and recalculates after a talent change. These marks compare only with worn gear.
- Gear upgrades: scoring uses the item's own stats. Set bonuses and applied enchants are not counted.

1.1.36

- Group finder: right-click a listing to skip that leader for a set time. The default is 4 hours, and Settings → Looking For Group can change it. Skips are saved per character, do not report the listing, and do not add the leader to the blacklist. The listing tooltip says so in red under the note. The filter panel has a Skip tab that lists each leader with the remaining time, name above the time, and can remove one entry or clear the list.
- Guild activities: the activity list and the create page no longer have a guild dropdown. The guild being viewed, and the guild used when creating, follows the guild selected on the left. The create page still lets you choose the host character.

1.1.35

- Gear upgrades: rogues, hunters and fury warriors list one-hand and off-hand weapons separately. A one-hand weapon can be listed for either hand. Dual-wield scoring counts off-hand weapon DPS at half, applies the dual-wield talent, and compares the whole weapon set. A two-hand weapon and a dual-wield set are not added together.
- Gear upgrades: auction and dungeon lists show weapon DPS and speed, and both columns can be sorted. Items without those stats show a dash.
- Gear upgrades: opening the page reuses saved dungeon results instead of scanning again. Slot grouping keeps both dual-wield hands, and the dungeon column lines up with its header.
- Characters: Refresh beside gear upgrade recaptures the current character and redraws the page. Viewing another character asks to reload the interface.
- Settings: saving a snapshot after changes is on by default. Hovering each background checkbox explains what it does.
- Group finder: an info button beside the whisper row lists each variable and its current value. Whisper item level uses currently equipped gear and keeps one decimal.
- Characters and activities: average item level is the equipped average, kept to one decimal.

1.1.34

- Gear upgrades: the dungeon tab is now 副本 and also lists Forever raids 深穴, 海加尔峰 and 奥妮克希亚的巢穴. Each instance has a checkbox, with 全选 and 按部位分组. Only checked instances are scanned, and Refresh rescans those same instances. Dungeon rows use the blue Dungeon map mark; raid rows use the green Raid mark.
- Gear upgrades: grouping by slot lists each slot as count | max gain, the same way as the auction-house list. The right-hand list shows the source instance, and the same item is counted once across checked instances. Slot grouping parses and scores by slot, starting at the head. Opening the upgrade page starts in instance grouping. Item, gain, slot and instance column headers are plain text without button borders.
- Gear upgrades: Settings → General can change the minimum gain and each stat weight for the current spec. Changed weights are marked. Restore defaults resets that spec.
- Group finder: a Dalaran City listing also counts as local when the leader is in Hillsbrad Foothills, Silverpine Forest or Dalaran.

1.1.33

- Gear upgrades: the dungeon tab lists recommended instances with upgrade count and estimated max gain, such as `18 | 56`. Results load from cache; Refresh rescans. Opening the page selects the first dungeon. The hint names the selected dungeon and states that the estimate follows class and spec.
- Gear upgrades: shields are listed only for classes that can use them. The character-page auction list tells you to buy from the auction-house upgrade tab. Back to gear sits at the top right, matching the gear-upgrade button.
- Characters: switching in from another tab opens character details. Reopening the addon restores the last upgrade page.
- Chat: right-click a name for wga target and guild invite under Other Options. The popup can target, trade, and use class charity actions. Mages can trade water and bread stacks, cast Arcane Intellect, and open city portals.

1.1.32

- Gear upgrades: scoring and slot counts run only while the character-page upgrade panel or the auction-house upgrade tab is visible. Bag and item updates while that page is closed are applied the next time it opens, so fighting and looting no longer rescan every saved upgrade.

1.1.31

- Gear upgrades: an auction row can be clicked to buy. The addon searches the live auction house again, confirms the current buyout with formatted gold, silver and copper, and only then places the bid. The item tooltip opens to the right of the icon so it does not cover the confirm dialog.
- Gear upgrades: bag gear raises the comparison baseline, so an item already in the bags is not listed as an upgrade. Unread bag items are skipped instead of emptying the whole list.
- Gear upgrades: each finished slot appears while the scan is still running. Opening the page scores and draws only the selected slot. The character-page auction list uses the same slot sidebar and item, gain and buyout columns as the auction-house tab.
- Gear upgrades: slot counts follow the live list, slots with no upgrades ignore clicks, and reopening the addon returns to the gear-upgrade page that was open.

1.1.30

- Gear upgrades: the auction-house upgrade list searches each slot on the live auction house, filters by usable class armour or weapon, and keeps the level range from the player's level minus 10 through the current level. Results are stored per character, grouped by slot, and rescored against the gear currently worn.
- Gear upgrades: comparison uses a class and spec aptitude score instead of GearScore. Stats are read from item data and the item tooltip, then weighted for the current role. The list shows the gain as an approximate number, columns line up with the headers, and a help icon on the refresh row explains the rules.
- Gear upgrades: the auction house has an 装备提升 tab styled like the native auction UI. Shopping, selling, cancelling and Auctionator pages are hidden when that tab opens. Two-hand weapons are listed separately and compared with the current main-hand plus off-hand set. Mage ranged searches use wands.
- Charity: duty settings are saved per character. Services that the current class cannot provide are hidden, and older account-wide settings migrate to the first character that logs in after the update.
- Minimap: right-click opens a short menu for group finder, charity and characters.

1.1.29

- Enchant orders: enchant and item-enhancement details now show the enchant's real effect instead of a recipe/reagent sentence. The client's spell description for an enchant recipe only says "attach this reagent to that slot", so effect text is now generated by `scripts/gen-enchant-data.mjs` from `SpellItemEnchantment`'s effect fields and the `SpellEffect` rows they reference: `+5 武器伤害` for Superior Impact, `全属性+4` for Greater Stats, `击中时可能：力量+100，回复100点生命值` for Crusader, `护甲+16；耐力+2` for a medium armour kit, and so on. Entries whose effects cannot be decoded (a few custom enchantments) fall back to a category sentence such as `装备后获得额外强化效果`, never to reagent text. `WGA.ENCHANT_DATA` gains `eff` (schema 2) and the addon no longer calls `C_Spell.GetSpellDescription` for enchant effects; the recipe detail shows a single `效果：` line instead of a description plus a separate stats line, and picker rows and order details read the same text.
- Enchant orders: the Orders tab is now a left-hand list with two tabs (我发起的 / 公会订单) and a fixed detail panel on the right, instead of two side-by-side columns and per-row buttons. Rows are two lines (name, price), the first order of the active tab is selected automatically, and send, complete, delete, whisper, trade and search all live in the detail panel and act on the selected order. The detail panel stays visible at every window width; the list narrows instead so both keep usable space. Rows and tooltips show the selected/hovered order's send state (channel and time) rather than a broadcast count.
- Enchant orders: the sent text now always puts the human-readable sentence first and the `WGAE1` / `WGAE2` protocol segment last. The detail panel has an editable message box that shows only the human part; the protocol is rebuilt on every send, pasted protocol text is stripped, and the default message is "有没有人帮我 <附魔>（<效果>）· <部位> · <自带材料/需要制作者提供材料>，谢谢". The parser locates the protocol segment anywhere in the message but requires it to end the line, so older protocol-first messages and messages with a custom prefix both still parse, and the text before the protocol is stored as the order's message (including orders you post by hand in guild chat).
- Enchant orders: five send buttons in the detail panel — 说 / 喊 / 公会 / 交易 / 大脚 — mapping to `SAY`, `YELL`, `GUILD` and the 交易 / 大脚 channels found by name (a ` - 城市` suffix is tolerated). Missing channels and being outside a guild are reported by name, per-order sends are throttled by a 2-second cooldown (replacing the old rebroadcast gap and three-broadcast cap), combat sends are queued and sent after combat, and the queued channel is preserved.
- Enchant orders: item-enhancement orders now include the finished product. The detail lists a `成品 <物品> ×N` line with its unit price, the total next to the price includes the product as well as the materials, and the Auctionator search adds the product to the list, so a kit, spur or scope order can be bought outright when no enchanter is around.
- Enchant orders: orders whose materials are all in your bags get a green check at the top right of the row. Bag counting covers every bag with slots (including reagent bags) and falls back through `C_Container`, the old container API and the item link for the item id; rows and tooltips also say `材料已齐` or `还差 N 个 <材料>`, and a missing-materials verdict is written to `WGADB.debug.ui_log` once per order.
- Enchant orders: the 搜索 button in the material section now builds an Auctionator temporary shopping list for the selected order and jumps to Auctionator's shopping tab (`API.v1.MultiSearchAdvanced` with name, exact match and quantity), instead of only printing material names. It is enabled only when Auctionator is loaded, the order has materials or a product, and the auction house is open; the reason (no Auctionator, no entries, auction house closed, old Auctionator without temporary lists) is shown under the button.
- Enchant orders: new 发起交易 button. With a player targeted it starts a trade, puts the equipped item for the order's slot into the "不会被交易" slot, fills the normal trade slots with the order's reagents from your bags, and whispers the order text to the target. The target name is read from `UnitFullName`, whose two parts are both treated as the name on this server, and is tried as the joined name, then space-separated, then the first part alone. Every failure (bound or missing equipment, client-restricted reagent placement, target in party, dead or offline, whisper rejected) is reported in chat, and the order's rows are marked `（待放入）` while the trade is open.
- Enchant orders: guild messages you posted yourself are now ingested. They used to be dropped as `self_echo`, so an order typed by hand in guild chat never appeared in the list; they are now accepted as 我发起的 orders with status sent, and an existing draft with the same id is merged instead of conflicting.
- Enchant orders: shield and off-hand item enchants are now a separate category from off-hand weapons. The generator maps inventory types 14 and 23 to `SHIELD` / `HOLDABLE`, shield and buckler armour subclasses are recognised, and the addon's slot order, filter list and character-page markers use the same two slots, so a shield equipped in the off-hand lists shield enchants instead of weapon enchants. Older orders and markers stored as `OFFHAND` are resolved to the new slots on lookup.
- Enchant orders: prices in the detail list now show how old the Auctionator quote is (`历史价 · 3 天前扫描`, `今天扫描` or `时间未知`) through the new `WGA.EnchantPriceAge`, which reads Auctionator's price age for the item.
- Enchant orders: creating an order from the character picker now also selects that order after switching to the Orders tab, clearing the filters first if they would hide it.
- Characters page: gear tooltips now build the item's real tooltip from its full link first, so random suffixes and affix prefixes (such as "引导者之恐惧龙指") and the item's own damage, armour and stat lines appear instead of the name-and-level stub. If the client accepts the link but only produces one or two lines, the tooltip falls back to the full snapshot lines, then to `SetItemByID`, and finally to the short name, item level and type; the first line is patched to the full name in every case.
- Characters page: item level is no longer appended to the item name. It is drawn as a gold, outlined corner badge on the item icon, resolved from the snapshot, `GetDetailedItemLevelInfo`, `GetItemInfo` and finally the tooltip's "物品等级" line, repainted when `GET_ITEM_INFO_RECEIVED` arrives, and a level that cannot be resolved at all is logged to `WGADB.debug.ui_log` with the sources that were tried.
- Characters page: the ruleset next to the character header now shows just the detected name (`PvP`) instead of `规则集 PvP（自动）`.
- LFG: the search box is gone, together with the local filtering path and its debug dumps. The freed width is given back to the toolbar: filter and refresh buttons grow first (up to a cap), then the category and activity buttons take the rest, and the layout still shrinks them in that order when the window is narrow.
- LFG: new 自动接受邀请 checkbox beside 精确匹配. An invite from a leader you whispered inside the application window is accepted automatically; the window is configurable in Settings (minutes, default 10, 1–120) and the same value drives both the "已申请" row colouring and auto-accept, taking effect on the open list immediately. An existing group or combat still leaves the invite to you, and after auto-accepting the WGA window closes as if you had closed it yourself.
- LFG: party invite popups (`PARTY_INVITE`, Group Finder's `LFGInvitePopup`) are raised above the WGA window, which is a toplevel dialog and used to hide them, and the popups are hooked so ones opened later still come to the front. Blizzard's browse-entry tooltip is guarded against stale result ids so hovering old rows no longer errors.
- Settings: new 订单 group holding the enchant-order entry points that used to sit on the LFG page (`打开角色附魔标记`, `/wga enchant`, `/wga orders`); the LFG page keeps the 自动接受邀请 window setting.
- Widgets: buttons can be given a Theme palette tone (`SetTone`) that colours the outline and label, and the contained fill, so primary, secondary and muted actions are visually distinguishable.

1.1.28

- Enchant orders: fixed item enhancements showing a completely unrelated item name (for example an armour kit reading "猫笼(白猫)"). An equipped item enhancement is stored in the item link as its enchant id (such as 8489), which can collide with a real item id, while the picker data is keyed by item id; the character-page marker now maps the enchant id back to the real item id before looking up the name, and `EnchantGetDisplay` resolves the same way for any caller that passes an enchant id with the item kind.
- Characters page: the snapshot time under the character header now reads like "2026年12月18日 21:46" instead of the raw ISO string, and hovering it shows how long ago the snapshot was taken ("3 分钟前"). The conversion uses the addon's own date helpers and plain integer maths, since the client has no `os` library.
- Enchant orders: the picker has a search box under its title. Typing filters enchants and item enhancements by name as you go, clearing it restores the full list, favourites stay pinned and hidden recipes stay at the bottom with their dividers, and an empty result shows an explicit "no match" hint. The three-line row layout and the button group width are unchanged.
- Enchant orders: the favourite and hide icons now share one size constant, one vertical anchor on the row and one inset for their textures, so both sit on the same visual centre as the Order button; the source textures are no longer cropped.
- Enchant orders: the picker's favourite and hide buttons are now bare 22×22 icons with no button background or border; the icon fills the button with `SetAllPoints` and is centred, the default texture coordinates are used (no cropping), the drawn fallback star is centred the same way, and hovering only brightens the icon. The button group width, row text width (216px) and the click zones were recomputed.
- Enchant orders: fixed "WGA 下单后续步骤失败" after creating an order. The saved-variable log showed `step=switch-tab err=Frame:SetScript(): Cannot assign script handler for 'onclick' (script type not supported by this object)`: the order row is a plain frame, which this client does not allow to handle `OnClick`, so opening the Orders tab threw. Rows now select on `OnMouseUp` (left button only), and row script/`EnableMouseWheel` assignments are wrapped in `pcall`.
- Enchant orders: the picker's favourite and hide buttons now look full-size. The buttons are 20×20 with 18×18 icons, texture padding is cropped with `SetTexCoord`, and the drawn fallback star matches the same visual size; the row text width and the click zones were recomputed for the wider button group.
- Characters page: enchant markers are only drawn on slots that actually have enchant or item-enhancement candidates. Shoulders, trinkets, rings, shirt, tabard and relic no longer show a useless plus placeholder; slots with an existing enchant still show the enchant icon.
- Enchant orders: the picker's favourite button no longer uses a raid-target icon. It tries the client's own favourites/star textures (`Interface\Common\FavoritesIcon`, `FavoritesIcon-Active`, `ReputationStar`) and only uses one when `GetFileIDFromPath` confirms it exists; otherwise it draws its own eight-point star from plain colour textures. Both states are told apart by colour (gold when favourited, grey otherwise).
- Enchant orders: recipe details are no longer cut off with an ellipsis. Wrapped lines are measured after layout, the panel grows to fit them, and when the client has no spell description the addon writes its own one-line effect summary derived from stats, name keywords (threat, weapon damage, spurs, scope, resistances, gathering skills), reagents and slot instead of saying "客户端未提供说明". The wording is our own; DungeonsForeverProf was only consulted for the approach, not for text or data.
- Enchant orders: order rows are now selectable with a highlighted background, and a right-hand panel shows the selected order (enchant or item enhancement, slot, status, author, time, self-supplied flag, reagent list with cached unit prices, notes and order id). Below 880px the detail panel hides itself so both lists keep usable width; compact mode still shows only LFG.
- Characters page: the enchant marker no longer covers the item icon. Left-column rows put it to the right of the icon, right-column rows to the left, and the weapon/off-hand/ranged row puts it centred underneath; the icon and name in weapon cells are centred inside their own cell.
- Enchant orders: the picker is narrower (420 instead of 480) and the three-line rows are re-measured for it, so names, effect summaries and prices keep usable width next to the row buttons.
- Enchant orders: each picker row now has a favourite star as well as the hide icon. The row buttons read Order → Favourite → Hide from left to right, favourited recipes are pinned to the top under an "已收藏（N）" divider (same style as the hidden divider), and both states are saved per character. The hide button also uses one verified icon for both states and is tinted green when hidden; row buttons are re-synced after the picker lays out and on every scroll event, so the unhide button on hidden rows is no longer missing.
- Characters page: the weapon, off-hand and ranged row is now centred and split into three equal cells that follow the row's width, with each cell's icon and name centred inside it.
- Main window: the Characters tab now sits between Guild Activities and Orders (LFG, Guild Activities, Characters, Orders, Chat, Guild, Settings).
- Enchant orders: fixed the Order button doing nothing, which surfaced as `EnchantOrders.lua:150: attempt to call a nil value`. The client has no `math.randomseed` (and no `math.random`), so the session sequence is now seeded from a `hash16` of time, character, realm and `GetTime()`; no order-id path calls `math.*` random functions any more.
- Enchant orders: rows with bound reagents now name them instead of showing "绑定材料" (for example "5金 + 暗影之皮", "无报价 + 暗影之皮、魔化皮"), and long reagent lists are truncated to the row width.
- Enchant orders: the recipe detail now shows the client's own effect text for the recipe spell, and prints "说明：客户端未提供说明" when the client has none, so entries such as "附魔手套 - 威胁" are no longer empty.
- Enchant orders: the recipe detail panel now contrasts with the list in both skins: a deeper `panelSoft` background, a 1px accent outline on all four edges, a 26px tinted title band and an accent-coloured title, all repainted on skin change.
- Enchant orders: hidden recipes are stored per character as `角色名@服务器` instead of the bare character name, so alts and same-name characters on other realms keep separate hidden lists; saves keyed by name alone are migrated to the current realm.
- Enchant orders: new "Orders" tab with My Orders and Guild Orders, showing enchant icon and name, slot, self-supplied-materials flag, status, age and note excerpts, with per-row broadcast, copy, complete and remove actions.
- Enchant orders: orders travel over the guild channel as `WGAE1 <id> <enchant> <mats> <slot>`; two-hour expiry, rebroadcast every ten minutes up to three times, duplicate and author-conflict protection, rate limiting and a 200-order cap.
- Enchant orders: orders created in combat are queued and sent after combat ends; the broadcast button is disabled while in combat instead of failing silently.
- Enchant orders: receiving an order keeps up to two guild lines from the same author before and after it as a local note.
- Enchant orders: gear in the Characters tab now shows a small enchant marker; click it to pick a slot-appropriate enchant and create a draft order.
- Enchant orders: filters for slot, materials and status plus an enchant-name search, saved between sessions; each column renders 50 rows at a time with Load More.
- Enchant orders: material summary for your active orders with unit and total prices, read from Auctionator when available and otherwise from an asynchronous auction-house scan with a 30-minute cache, a manual Refresh Prices button and explicit combat/instance restrictions.
- Enchant orders: test mode (`/wga enchant test`) sends and listens on SAY only, marks test orders separately and never mixes with real guild data.
- Enchant orders: `/wga enchant` opens the Characters tab and highlights the markers, `/wga orders` opens the Orders tab, and both switch the compact window to the full window first.
- Enchant orders: clearing expired orders now asks for confirmation.
- Enchant orders: the picker now lists permanent item enhancements as well as enchants, including armor kits, Mithril Spurs and scopes, taken from the Blacksmithing, Leatherworking and Engineering recipes in the client data; each row is marked as an enchant or an item enhancement. Temporary effects such as sharpening and weightstones are excluded for now.
- Enchant orders: item enhancements create, store and broadcast orders like enchants, but travel as `WGAE2 <id> I <item> <mats> <slot>`; the order list, tooltips and whispers say which kind an order is, and existing `WGAE1` enchants keep working.
- Enchant orders: the picker is sorted by the skill required to learn each recipe, highest first, with ties keeping their original order and entries without a value last. The picker no longer has a self-supplied-materials checkbox and always creates orders with your own materials, and the specialization recommendation marker and spec-based ordering are gone.
- Enchant orders: each picker row shows the total price of its materials from Auctionator, the client's cached auction data or the existing price cache; materials are looked up once per picker, a missing cache triggers one background refresh instead of per-row scans, and rows without complete prices show "price unknown".
- Enchant orders: added `/wga enchant price <itemID>`, which prints each Auctionator price lookup layer, the realm key used, and any error; the price lookup also initializes Auctionator's database when needed and decodes serialized saved-variable realms with LibCBOR as a last resort.
- Enchant orders: fixed price lookups failing because `os.time`/`os.clock`/`os.date` do not exist in the client sandbox; time and date now go through `WGA.NowEpoch`/`WGA.FormatTime`, and expired caches are handled when the time source resets.
- Enchant orders: picker rows now distinguish missing quotes from lookup failures: when every material has a price the row shows the total, otherwise it shows "该材料无报价" or "N 种材料无报价", and the tooltip lists each material's unit price or "无报价".
- Enchant orders: `/wga enchant price <itemID>` now also writes its output to `WGADB.debug.price_log` (last 40 entries), and `/wga enchant price dump` stores the current price cache and lookup state for reading from SavedVariables.
- Enchant orders: prices now also read the client's replicated auction data (`C_AuctionHouse.GetNumReplicateItems` / `GetReplicateItemInfo`, unit price = buyout / count) in background slices, the same source DungeonsForeverProf uses, and the picker repaints when the scan finishes.
- Auctionator integration: shopping lists now use `API.v1.ConvertToSearchString` + `API.v1.CreateShoppingList(callerID, listName, strings)` like DungeonsForeverProf, instead of guessed add-item function names.
- Characters page: the ruleset selector is now read-only and auto-detected from realm information (`GetRealmName` / `GetNormalizedRealmName` / `GetRealmInfo`); a detected value migrates the old saved manual choice, and when detection fails the old value is kept, then `PVP`.
- Enchant orders: clicking a slot marker now opens the picker whenever the slot has enchants or item enhancements; slots with only item enhancements, such as legs and ranged, used to refuse to open. Price lookup errors can no longer stop the picker from opening; such rows fall back to "price unknown".
- Enchant orders: recipe skill values now come from the required skill of the formula item instead of the inflated trivial skill thresholds, so Crusader and Greater Stats show 300 instead of 320-360.
- Enchant orders: prices in the picker rows, the material tooltips and the material summary now use the client's gold/silver/copper icons and skip zero units, so a copper-only price no longer reads as "0 gold 0 silver"; the copied text stays plain.
- Enchant orders: every picker row now has an explicit Order button with a hover tooltip; when an unfinished order for the same enchant or item enhancement, slot and mode already exists, the button becomes a dimmed "Already ordered" and clicking it only reports that order's id and status, so duplicates are avoided. Clicking the whole row still creates the order.
- Enchant orders: Characters-tab gear rows now show only the item name (and item level); the slot label and the subtitle such as "皮甲 · 胸部" are gone, since the equipment position already conveys the slot. Enchant markers and click-to-open still work, and transmog details remain in the tooltip.
- Enchant orders: picker rows show the enchant effect again under the name: stat bonuses such as "敏捷+5 · 耐力+3" (five equal stats collapse to "全属性+4"), and a category line such as "武器伤害", "触发效果", "永久强化" or "附魔效果" when the entry has no stat data, so no row is left with a blank second line. Row height is back to 38 with a 42 step; price and the Order button stay on the right.
- Enchant orders: the picker's Order buttons no longer sit inside the clickable row, so a click can no longer be swallowed; creating an order (or hitting an existing one) now switches to the Orders tab, expanding the compact window first, and reports the order id and status in chat.
- Enchant orders: item enhancements without client item data (such as the server-custom 233802) no longer show "物品强化 #id" with a blank icon. The name falls back to the recipe spell name and the icon to the recipe spell texture before the generic question mark, item data is requested on demand, and `GET_ITEM_INFO_RECEIVED` repaints the picker once names arrive.
- Enchant orders: order creation is now traced hop by hop. Every step from the button click through `EnchantCreateDraft`, the save check, marker and badge refresh to the tab switch is wrapped in `pcall`; failures are written to `WGADB.debug.ui_log` and reported in chat as "下单失败：<error>", and a successful run records the order id, whether dedupe hit and whether the order actually reached the save file. `/wga enchant uilog` prints the trace in game.
- Enchant orders: the recipe detail is now a panel built from Widgets/Theme paper instead of a native tooltip, drawn above the list and picker with an adaptive anchor (above the row first, then below, then to the left) so it is no longer covered, and it repaints when the skin changes.
- Enchant orders: picker rows now use a three-line layout (name, effect summary, price on its own line) so long prices no longer fight the buttons for space; the Hide icon (minimize glyph, a green maximize glyph while hidden) sits right next to the Order button as a vertically centered group at the row's right edge, with the same tooltip, and the row's click-zone fallback follows the new geometry.
- Enchant orders: rows with bound reagents now show the computed amount plus the reagent names (for example "5金 + 暗影之皮"), or "无报价 + 暗影之皮" when the tradable part has no price or nothing can be priced at all, instead of replacing the whole amount with a "材料绑定 · 不可交易" label.
- Enchant orders: picker rows gained a Hide button. Hidden recipes move below a divider at the bottom of the list, are drawn greyed out and semi-transparent, and can be unhidden from the same button; the state is saved per character (`角色名@服务器`) and never touches existing orders.
- Enchant orders: the picker's Order and Hide buttons now live on the picker frame itself, above the scroll area and at a higher frame level, and the row also dispatches clicks by cursor position, so a click on the right side always reaches the action. Row and button mouse events, hide toggles and picker opens are written to `WGADB.debug.ui_log` (last 40 entries) and can be printed in game with `/wga enchant uilog` to prove a click arrived.
- Enchant orders: missing material prices now say why. Materials with a non-zero `Bonding` flag are shipped in `EnchantData.bound_mats` and shown as "材料绑定 · 不可交易" instead of "无报价", both in the row price and in the material tooltip, so bound dungeon or quest reagents are not mistaken for an auction house gap.
- Enchant orders: recipes that depend on materials from raids the server has not opened are now filtered out. The generator keeps an editable exclusion list per raid (MC, BWL, AQ, Naxx; each with an `open` switch) and logs every dropped entry with its reason. "熔火护甲片" (18251, needs MC Core Leather) and "比兹尼克247x128精确瞄准镜" (18283, needs an MC Lava Core) are gone, leaving 26 item enhancements.
- Enchant orders: the same obtainability check now also applies to enchants. A recipe is dropped when its reagents or product do not exist in the client's ItemSparse, so "附魔胸甲 - 活跃属性" (enchant 7645, spell 1213616, reagents 234010/234011 missing) is gone: 146 enchants and 179 recipes remain. Recipes whose recipe item is absent from ItemSparse are kept, since many real recipes share that trait.
- Enchant orders: item enhancements are now limited to recipes a player can actually obtain. The generator requires the crafted item and every reagent to exist with a name in the client's ItemSparse, dropping dangling entries whose item data is missing; 233802, 233803 and 235529 were removed, leaving 28 item enhancements instead of 31.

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

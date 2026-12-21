# GuildHelper

GuildHelper is an all-in-one guild hub inside World of Warcraft — built for **WoW Forever** as well as Classic and Retail, with full support for **11 languages** and **5 live-switchable designs**.

No external websites, no accounts, and **no automatic guild chat spam by default** — background synchronization is bundled, throttled, and silent.

## Highlights

- **11 languages** (`enUS`, `deDE`, `esES`, `esMX`, `frFR`, `itIT`, `koKR`, `ptBR`, `ruRU`, `zhCN`, `zhTW`), switchable live independently of the game client.
- **5 live-switchable designs & customizable sidebar:** Material Dark, Material Light, Obsidian, WoW Forever (native Blizzard style), and Daylight UI — plus reorderable and hideable tabs (`All tabs` / `Groups only` presets).
- **Live Guild World Map:** See online guild members on the world map, including flight-path indicators, zone markers, optional name/level labels, and Hardcore death/SOS pins.
- **Full 98-Slot Guild Bank:** View every tab, search across all tabs, and let the guild leader control public vs. rank-restricted visibility.
- **Raids, Loot & Prep:** Plan raids with WoW calendar sync, mass invite, missing-player tracking, **Soft-Reserves**, **Roll Helper (`/ghroll`)**, **Raid Check** (attunements, consumables, buffs), boss/loot history (Master Looter & trade tracking, multi-day Raid IDs), and 30/60-day/all-time attendance rates.
- **Professions, Crafting Orders & Mailbox Panel:** Browse guild recipes, check reagents and bag/bank stock, place guild crafting orders, and manage order handovers right at the mailbox.
- **Guild Polls, Events & Hardcore Suite:** Run guild polls, schedule recurring events with waitlists and reminders, and unlock a full **Hardcore** suite (24h dungeon lockouts, Self-Found tracking, Graveyard & Lineage, `/ghsos` alerts, Level Race) automatically on Hardcore realms.
- **Quiet by design:** Automatic live-group guild chat reposts are off by default (leader opt-in only), side-by-side Pop-up & Chat toggles give fine-grained control, and a 1-click **Pop-ups: On/Off** toggle mutes all pop-ups whenever you want peace and quiet.

## Features

### Dashboard

- Message of the day, guild information, and guild news with filter checkboxes.
- **Guild Discord & Website links** (configurable by officers and the guild leader under Management, 1-click copy from the Dashboard header).
- Live guild statistics: online / total members, GuildHelper users, average item level.
- **Who is where**, **Guild professions**, and **Online history** chart showing when your guild is most active (also powering **Best Guild Times** suggestions for events and raids).
- Integrated guild chat history with clickable links and direct input.

### Members & My Characters

- Searchable, filterable member table with primary and secondary column sorting (saved per character), AFK/DND status icons, avatars, specs, professions, notes, Twitch names, version column, and last seen.
- Automatic main/alt linking across all your characters in the guild.
- **My Characters** overview showing all your account characters in the guild with gold and `/played` tracking (stored locally).
- Classic Era / TBC / Wrath / Cata / Mists: live **Layer** column showing who is on your layer.

### Group Finder, Raids & Loot Prep

- **Dungeons & Outdoor:** Live Dungeon, Planned Dungeon, Quest (with **Shared Quests**), and Zone tabs with multi-dungeon selection, level filtering, optional roles, slot reservations, and **Dungeon Watch** alerts.
- **Raids:** Live Raid and Planned Raid tabs with WoW calendar synchronization, role/spec & optional-role sign-ups, **Best Guild Times** suggestions, Raid planning vs. Sign-ups split, **Invite all** (with automatic party-to-raid conversion), and a **Missing (N)** list/filter showing planned players who are not yet in the group.
- **Loot & Prep:** Integrated **Soft-Reserves** per planned raid (shown in raid details, sign-up tooltips, item tooltips, and Raid History; officers can set limits, lock lists, or toggle Soft-Reserves guild-wide), **Roll Helper (`/ghroll [Item]`)** with SR → `+1` → roll sorting and winner announcements, and a **Raid Check** for attunements, consumables, and buffs.
- **Raid History & Attendance:** Tracks guild raid bosses, Rare+ loot (including Master Looter icons, `[SR]` tags, and loot trades), multi-day Raid IDs, and **30-day / 60-day / All-time attendance rates** per player.
- **Optional guild & community chat posts:** Publishing or updating a listing only posts when you click the button (optionally also to an officer-configured Community channel); automatic reposting is disabled by default and can only be enabled by the guild leader.

### Professions, Crafting Orders & Wanted / Giveaway

- Recipe database with skill level ("Learned at"), reagent tooltips, and item comparisons.
- Guild crafting orders with craft count, provided materials, bag/bank stock checks, and an integrated **Mailbox panel** (also supports Daylight UI).
- **Wanted & Giveaway** board for guild requests and giveaways with comments and live sync.

### Guild Bank, Events, Polls, Calendar & Guild Log

- **Guild Bank:** Original 98-slot view, cross-tab search, and per-tab release controls by the guild leader.
- **Events & Calendar:** Create one-time or **recurring** guild events (weekly, biweekly, monthly) with custom icons, role RSVPs, **max capacity & automatic waitlist**, **15-minute reminders**, **Best Guild Times** pills, comments, and WoW calendar import; view guild events, WoW events, and planned groups in month or week view.
- **Guild Polls:** Create guild polls (open to all members by default, optionally restricted to officers), vote live, and see unread poll counts in the sidebar.
- **Guild Log & Custom Congrats:** Tracks level-ups, profession milestones, dungeon/raid clears, Legacy achievements on WoW Forever, joins/leaves, Hardcore deaths, and rank changes — with customizable per-category **Congratulation messages** (live preview + placeholders like `{name}`, `{fullname}`, `{level}`, `{instance}`) and an opt-out yellow max-level chat announcement.
- **Ideas & Bugs:** Built-in guild board for suggestions and bug reports with voting, comments, and subscriptions.

### Hardcore Suite (Hardcore Realms)

- Automatically activates on Hardcore realms.
- **24h Dungeon Lockouts (<60):** Tracks guild dungeon lockouts in a dedicated tab plus badges in Group Finder and Member details.
- **Self-Found:** Detects and displays Self-Found status with a member filter and guards on Crafting Orders, Wanted & Giveaway, and Guild Bank.
- **Graveyard & Lineage:** Tracks guild deaths, deadliest zones/mobs, successor character linking (`Life #N`), fading World Map death pins (MapUtils toggleable), and zone danger alerts.
- **SOS & Escort (`/ghsos`):** Broadcasts an emergency alert with blinking World Map SOS pins and nearby guildmates.
- **Level Race:** Milestone tracking and guild leaderboard.

### Guild Bridge & Management

- **Officer & Leader controls:** Define officer ranks, optionally restrict raid creation or poll creation to officers, toggle Soft-Reserves guild-wide, configure a shared **Community channel**, and set shared **Guild Discord** and **Website** links.
- **Guild Bridge:** Link multiple guilds via a shared hidden chat channel with relayed guild chat (`<Guild> message`) and shared member info.
- **Quick Guild Invites:** Clickable `[ginv]` links in chat plus an optional secret keyword prompt.

### Notifications & Customization

- **Side-by-side Pop-up & Chat toggles** for every category (Group Finder, Raids, Crafting Orders, Feedback, Wanted & Giveaway, Events, Polls, Guild Log, Max Level, Hardcore SOS) with low-noise defaults.
- Automatic pause during combat, dungeons, raids, or battlegrounds.
- **1-click Mute all pop-ups** toggle right in the sidebar footer and in Settings.
- **Tabs & Order:** Hide or reorder sidebar tabs in Settings (`All tabs` / `Groups only` presets).

## Supported WoW Versions

- **WoW Forever**
- Retail
- Mists of Pandaria Classic
- Cataclysm Classic
- Wrath of the Lich King Classic / Titan Reforged
- The Burning Crusade Classic
- Classic Era

## Usage

- Open the window with `/guildhelper`, `/guhe`, the minimap button, or the configurable keybinding (default `Shift+J`).
- Resize the window from the bottom-right grip, `Shift+drag` to scale, `Right-click` to reset.
- Extra commands: `/ghroll [Item]` (Roll Helper), `/ghsos` (Hardcore SOS), `/ghmute` & `/ghreport` (addon message diagnostics).

## License

All Rights Reserved, see `LICENSE`.

## Author

D4KiR

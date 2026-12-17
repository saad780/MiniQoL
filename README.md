# Mini QoL

Mini QoL is a set of small quality-of-life modules for WoW Forever (interface
`16001`), in one addon with one settings panel.

| Group | Module | What it does |
| --- | --- | --- |
| World | **Maps** | World map that zooms into minimap detail, service icons, waypoints, walking and zone quest routes |
| World | **Explore** | Nearby gear upgrades, world search, the Zone planner and Next Up leveling advice |
| World | **Dialogue** | A parchment NPC chat and quest window in place of the game's, with number keys for options and rewards and Space to accept or complete |
| World | **Experience** | XP and reputation gains in chat, kills and time to level, floating text |
| World | **Fishing** | Louder splash, one-key casting, lures, an outfit swap and a catch log |
| Character | **Gear** | Upgrade arrows, loot prompts, quest reward advice and item scores for your build |
| Character | **Alt Gear** | Every character's gear, viewable from the character sheet |
| Character | **Professions** | Skill-up chances and sorting in the recipe list |
| Character | **Regen** | A bar under the player frame that times every health and power tick |
| Character | **Movement Speed** | A small, movable percentage of your normal running speed |
| Bags & mail | **Vendor** | Sells junk and marked items at any vendor |
| Bags & mail | **Auction House** | Saved shopping searches, live price comparisons and posting from your bags |
| Bags & mail | **Mail** | Says who new mail is from, and lists your alts and contacts beside Send Mail |
| Bags & mail | **Alt Mail** | Mark bag stacks for an alt with a key press, then mail them in one go |
| Mini QoL | **AI Chat** | Ask questions in a keyboard-friendly popup connected to your API provider or self-hosted agent through a Windows companion |
| Mini QoL | **Quick Bar** | A bar of buttons you place on screen for Mini QoL, Target Finder, the Zone planner, World search, Nearby upgrades and Next Up |

Maps, Gear, Vendor and Experience were the standalone addons Wayfinder, Gearwise,
Peddler and XP Counter. Their saved settings carry over unchanged.

Open `/mqol` or click the Mini QoL button by the minimap. The **Overview** lists every module with
an on/off switch; click one for its settings. Each module page has its switch at
the top right, and the bigger ones (Maps, Explore, Gear, Fishing, Regen) split
into tabs. Search, at the top, finds settings and modules by name or description.
Click a result's name to jump to its setting, or press Enter for the first match.
`/mqol maps`, `/mqol alt mail` and so on open a module's
page directly; `/mqol nearby`, `/mqol find` and `/mqol planner` open Explore's tools.
Dialogue, Alt Gear, Regen, Movement Speed and the Quick Bar switch on and off at once.
The panel shows which modules are waiting for a reload.
The game's AddOns list holds a single **Mini QoL** entry whose only job is to
open the panel. Other addons keep their own settings and minimap icons.

The **Quick Bar** sits at the top of the screen with buttons for Mini QoL
(right-click it for the bar's settings), Target Finder, the Zone planner, World
search, Nearby upgrades and Next Up, plus Alt Mail if you tick it. Drag it anywhere by
any button. Its page in `/mqol` chooses the buttons, a row or a column, their
size and spacing, the backing, fading until you point at it, hiding in combat
and locking it in place. A button steps aside while its module is off, and
`/mqol bar` hides or shows the whole bar.

Open `/mqol speed` and turn on **Movement Speed** to see your current speed.
It starts at 12 px in white and hides at 100% and while standing still. Both
filters, text size and speed colors are adjustable. Tick **Unlock to move**,
drag the highlighted percentage, then untick it to lock it in place.

Hover a quest item in your bags or bank for **Quest item advice**. Mini QoL shows
which quest uses it, when to carry it, and when your character bank can hold it
for later. It suggests discarding dedicated quest items only after verified
turn-ins. Toggle it under **Settings → Item tooltips**.

Open **Explore → World search** or type `/mqol find arrows`. Search by item
name, link, ID, category, equipment slot, required level, quality, source or
zone. Try `rare bow`, `leather boots level 10`, `12-slot bag`,
`water vendor Mulgore`, `light leather skinning` or `copper ore mining`. Select **Items** and
enter a creature, quest, profession or merchant name to see associated items.

Choose **Sources** to see other locations. Filter by **Vendors**, **Gathering**,
**Drops**, **Crafting**, **Quests** or **Containers** where available. Choose
**Waypoint** for a mapped source or **Stock** for a seller's inventory.
**Find item** follows an item that starts a quest or a container you need
to open. **Back** returns to your previous results. **Next** shows more matches.

Search includes every named item in the bundled database, including historical
records. An item with no known source may be unavailable. Locations, drop
rates and stock are estimates. Prices show the bundle size when known, and
the last price seen by your character at that seller takes precedence.

Open **Explore → Next Up** or type `/mqol next` to compare nearby turn-ins,
unfinished quests, new quest pickups, and enemies worth grinding. Each row
shows estimated XP per minute for the remaining work, walk and known return
trip. Hover to see quest and kill XP separately. Kill estimates allow for
party size and spend the available rested bonus once per route. Experience
learns from recent kills, and Questie supplies enemy levels and drop rates
when known. Next Up remembers objective counts seen in your quest log for
future pickups.

Next Up and Zone planner share a zone catalog and the same quest prerequisites.
Zone planner aims to finish the zone. Next Up ranks the time and XP of each
trip from your current position. It compares individual quests, clusters of
up to four quests over about 15 minutes, and local chains of up to six quests
over about 30 minutes. A low-reward errand can rank first if it opens a
productive chain. Each follow-up includes its pickup, work and return trip.
Next Up shows live choices while the zone catalog loads, then updates the
ranking. Wayfinder refines walking estimates in the background.

The top recommendation starts with the action you can take now. Hover to
see its stops. Possible follow-ups count toward the estimate only when
Questie can verify their prerequisites and the local stops are mapped.
Next Up waits for the actual offer before pointing you to a new pickup.
For quests started by an item, Next Up and the live zone route wait until
the item is in your bags. They name the item to right-click. A banked copy
doesn't count. Next Up resumes after you accept the quest. The zone route
shows the item reminder under the arrow while guiding you to other available
work. If only the bag action remains, the reminder replaces the direction.
Right-click the arrow to skip a bag action. Once you accept the quest, its
objectives and hand-in join the route. If a quest also starts at an NPC or
an object, that option stays available. The Zone
planner checklist shows where to look for a missing starter, including
chance drops, containers and vendors when the source is known.

**Follow** sends the first stop to the arrow and updates the route as you
progress. Completed follows help calibrate times for the current session.
**Skip** hides a recommendation for 30 minutes. Skipping a route leaves its
individual quests available. Right-click
**Skip** on a quest pickup or objective to choose **Never suggest this quest**.
**Restore skips** brings it back for that character. Completed quests still
appear as turn-ins.
When ten or fewer quest slots are free and at least five finished quests have
known turn-in locations, **Start turn-in run** follows those stops in order of
distance. It keeps the current stop until its quests are handed in, and picks
up newly completed quests along the way. Choose **Stop following** to end it.

With Questie and QuestieDB loaded, Next Up can find unaccepted quests and
more precise objective locations. It uses the game's markers for logged
quests when it needs to. The **Dungeons** view shows relevant level ranges,
unfinished quests, and an entrance waypoint where coordinates are available.
Uldaman's waypoint leads to the main entrance in the northern Badlands.
Wayfinder can route across water while Water Walking, Levitate, or an Elixir
of Water Walking is active.

Open **Explore → Zone planner** or enter `/mqol planner Stonetalon Mountains`
to plan a zone with Questie and QuestieDB for Forever enabled. The first
stops show what to pick up or finish before traveling. The itinerary groups
nearby objectives and turn-ins, puts prerequisites before their follow-ups,
and shows where a chain takes you outside the zone. Click **Waypoint** for
directions to a known stop. The plan updates as you quest and gain levels.
Quests with missing locations or unmet requirements appear under **To check**.
**Shared sources** lists incidental work, such as cloth that also drops in
other zones. Coverage follows your installed quest data.

Choose **Route this zone** in the Zone planner to put numbered stops on the world
map, minimap and Shift+M zone map when you arrive. **Live route** lists the
same stops. For the zone you're already in, use `/mqol route`. The route
starts at your character, groups work in creature camps, and schedules
each turn-in after the remaining objectives. An available pickup can join
the route when the detour fits your settings and you have a free quest slot.

Click a stop to follow its quest with MiniQoL's arrow. Click a shared marker
again to cycle quests. **Ctrl-click** skips or restores a stop for this
character. **Shift-click** makes it next, following any prerequisites first.
Right-click the waypoint arrow and look under **Zone route**. Right-click a
stop and choose **Mark complete** to advance the plan. **Cancel zone route**
ends the route. Manual completion applies to the route planner only.
`/mqol route why` explains omissions, `/mqol route reset` restores skipped and
manually completed stops, and `/mqol route off` stops routing. **Maps → Quest route**
controls the pickup level window, walking preferences and map appearance.

The continuous map keeps where you panned and zoomed for as long as it is open,
and for 45 seconds after you close it. Opened later than that, or opened and
closed without being moved, it shows the whole zone you are in (or your city),
the way the game's own map opens. The map layer is remembered for the play
session. **Track my location** follows
your character across map reopens until you click the button again. Dragging
the map pauses tracking until you release it.

In a fight the map is left as the game shows it: the wheel doesn't zoom and
nothing moves it by itself (a drag still pans), so the quest tracker and the
game's map buttons keep working. It catches up when the fight ends. Ctrl-click
sets the game's own waypoint on the zone you clicked, and Shift-clicks go to
other addons. With the game's Gamepad UI on, the continuous map leaves the
world map to the game (closing it with the controller would be blocked) and
comes back when you switch to mouse and keyboard.

Under **Maps → Waypoints → Route style**, choose **Direct** for the
shortest walkable route, **Balanced** (the default) to favor roads with short
detours, or **Roads Always** to follow roads even on longer detours. Mini QoL
includes the router and walking maps for Eastern Kingdoms, Kalimdor, and Zephras
Isle. The arrow looks ahead along the walking route to your next transport stop
or objective. The label and distance refer to that stop or objective: the
distance is the walk left along the route, not the straight line, and beside it
is how long that takes at the speed you're moving (or would run or ride at,
standing still). **Show the time to get there** turns the time off. Turn off
**Follow walking turns with the arrow** under **Maps → Waypoints** to
use the direct bearing again. You can switch while a route is active.

The addon ships with precomputed terrain and lift connections for all three
route styles. Wayfinder recalculates lift connections when water walking,
zone danger or a custom trail affects the route. A short walk can skip the
wider search when every route out of the area would cost more.

**Show ant trails** (under Waypoints, on by default) draws the walking route
on the continuous world map, the zone map (Shift+M) and the minimap. Follow the dots around obstacles
and to any flight master, dock or portal on the way. Outside walking map
coverage, the dots lead straight to the next stop or waypoint. **Ant trails on**
chooses which maps show the dots, and **Ant trail color** sets their color.

Inside a building, cave or tunnel the world map only shows the roof or the hill
above you. **Indoor view** (under **Maps → Map**, on by default)
draws the rooms around you in the map's bottom right corner instead, from the
game's own room maps (the ones the minimap shows indoors), north up, with you in
the middle. The game doesn't tell addons how high you are, so the floor shown is
worked out: the ground floor when you come in, then the stairs and doorways you
take. If it's wrong, pick a floor with the buttons on its left (G, B, 2 ...); your
pick holds until you walk on a few yards or take a staircase. Click **Expand**
to fill the map, then left-drag to pan. **Center** resumes following your
character and **Collapse** returns to the corner. Both sizes show nearby
quest objectives and waypoints. The expanded view also shows the active
trail, quest area and numbered Zone planner stops. Scroll to zoom
and click **x** to hide the view until you next go indoors. The zone map
(Shift+M) has the same controls. `/wf indoors` says what it knows about where
you stand.

Middle-click a destination to get travel instructions for any flight, boat,
zeppelin, tram or portal that gets you there sooner. At the stop, the guide
names the ride or flight to take. After arrival it continues toward your original
pin. Hover over the waypoint arrow to see the remaining trip, including any
ports where you should stay aboard. Flights use this character's discoveries.
A new departure can be learned on the way. The arrow also calls out an
undiscovered flight master you pass on foot.
A ready Hearthstone is suggested whenever the cast and the remaining trip
from your bound inn beat the quickest route from here. Hearthstones, flights and transports each
have a default-on switch under **Maps → Waypoints**.

When you release your spirit, the waypoint arrow points at your corpse. Coming
back to life completes that waypoint, wherever it happens, and the arrow returns
to the waypoint it was on before. **Point the arrow at your corpse** under
Waypoints turns this off.

Middle-click a quest in the quest log, the objective tracker (its title, lines
or quest icon) or Questie's tracker, and the waypoint arrow points at where its
creatures or objects stand thickest for what you still need (a camp of ten
boars a little further on beats one stray boar next to you when you need
eight), or at where to hand it in once it is complete. Once you're among them
the arrow rests and the area they're spread over is outlined with the ant
trail's dots: what you're after is somewhere inside it. The waypoint follows the
quest: it moves as objectives are finished and goes when the quest is handed in
or abandoned. Middle-click the same quest again to stop. With Questie loaded its
quest data picks the spot; otherwise the game's quest markers do. **Middle-click
a quest to follow it** and **Outline a quest's area once you're in it** under
Waypoints turn these off.

On the small zone map (**Shift+M**), click **Expand** at the bottom left to
look ahead. Left-drag to pan, scroll to zoom, and use **Center** to follow
your character again. **Collapse** restores the small map. The expanded view
keeps the quest markers, waypoints, numbered stops and active ant trail in
place as you pan. It also checks Questie for missing objectives. Hover an
objective for progress and middle-click to follow the quest. **Zone map
(Shift+M)** on the Maps page's Map tab turns either part off. Icon tooltips on
both maps say how far away the icon is and which way ("240 yd northeast").

When you lead a group, the waypoint your arrow is on goes to the members who
have Mini QoL and lands on their arrow; remove yours and theirs goes too, and
chat says who got it. A waypoint on your corpse is never shared. Each side has
its own switch under **Group waypoint**.

On a Skyborne character, Maps puts each Elemental Convergence on the map
and minimap as you come across it, so you can find your way back to cast
Skysight there and be Charged for the hour. Nothing has to be cast: a
convergence is added, where it actually is, once the game shows its marker on
your minimap. Maps reads that marker itself; if one shows and isn't added,
hold the mouse over it on the minimap. Casting Skysight within reach of one (25
yards) adds it too, marked as approximate until its marker places it. Seeing
one in the distance adds nothing, because that doesn't say where it is.
`/wf convergence` marks one by hand where you stand, Shift-click removes an
icon, and **Elemental Convergences** under Icons turns them off. If QuestieDB
supplies a translation, Wayfinder recognizes the marker in that language. Other races
are not shown them.

With the Polestar leveling guide installed, **Show Polestar's guide on this
arrow** under Waypoints points the arrow at the guide's next travel stop, then
at its objective. The ant trail shows the walking route. Turn on Polestar's own
**Let a following addon show the way**
(Guide, Arrow & routes, Other waypoints) and Polestar's arrow steps aside while
this one shows the way. Polestar moves the waypoint on when a goal is done;
removing it yourself lets that goal go in Polestar too, until the guide moves on.

Mini QoL writes down what each of your characters is wearing whenever it
changes. The **Alts** button on the character sheet, at the bottom right of the
character beside the lower trinket slot (left- or right-click), lists
your other characters: pick one and their gear takes the place of yours on the
sheet, with the usual item tooltips, until you pick yourself again or close the
sheet. A character is added the first time it logs in with Mini QoL on. The
**Alt Gear** page turns this off or forgets characters you no longer play.

Mini QoL says when mail arrives: who it is from, in chat and on screen with a
sound, and what is waiting when you log in. Each auction that sells is marked on
screen as the game announces it. The game only tells addons the last three
senders of unread mail, so a second letter from someone whose first is still
unread goes unsaid. On the Send Mail tab, a box beside the mailbox lists your
other characters and the people you have mailed in the last month, the ones
mailed most first: click a name to put it in the To field, with "share" as the
subject unless you have typed one, right-click a person to take them off, and
drag the box by its title to move it. Your characters are added as they log in,
or straight away if Syndicator knows them. The **Mail** page turns either part
off.

A slim bar under the player frame's health and power bars times your regen:
one row for health, one for mana, energy or rage, drawn with the player
frame's own bar art inside the game's cast bar frame. A greyed-out row means
nothing is coming back (full, in combat, or dead). After a spell that costs
mana, the mana row drains through the five-second rule; once it empties, regen
is under way and each row fills toward the next tick, flashing as it lands.
The number on a row is what the last tick gave (for rage, what it loses each
tick out of combat). When the game keeps your health or power secret from
addons, the number is the last tick measured or what your regen rate gives;
`/mqol regen` says which. The **Regen** page turns either row or the
numbers off, and sets the look (unit frame art or the classic flat texture;
cast bar frame, thin line or no border; where the number sits, its size and
color) and the size and place (the player frame's width or your own, row
height, the space between rows, the gap below the player frame and a sideways
nudge). **Reset** puts the look and size back.

**Alt Mail** opens from the envelope by the bags, its page in Mini QoL, or
`/altmail`. For each group, pick a character from **Choose alt** or type a custom
recipient name, then click **Save**. The group displays the recipient’s name
unless you enter an optional label. Hover over a stack and press
**Ctrl+Shift+1** or **Ctrl+Shift+2** to mark it. The numbered envelope follows
that stack in stock bags, Bagnon, or Baganator. Enable automatic sending per
group, or use **Send Now** at a mailbox.

Gear prompts when you loot an upgrade, and **Space** equips it while that
prompt is open. When a looted item scores exactly what you are wearing, a small
badge waits at the edge of the screen instead: hover it to see your character
side by side in both versions and keep whichever you prefer. Items you turn down
never ask again.

With the game's Gamepad UI on, Mini QoL's right-click menus and dropdowns draw
themselves outside the game's controller system (with
[ControllerSafeMenu](https://github.com/ArtisanGW/ControllerSafeMenu)), since a
menu an addon opens through the game's own breaks its controller handling
until a reload. Seen "Interface action failed"? `/mqol blocked` lists which
addon the game blamed, and for what, since login. Once a login, a line in chat
points out a click or command that's easy to miss; `/mqol tip` shows the next
one, and the **Mini QoL** page turns them off.

## Download and install

Download **MiniQoL-1.5.0.zip** from the [latest release](https://github.com/saad780/MiniQoL/releases/latest).

1. Exit WoW and back up your addon settings.
2. Extract the `MiniQoL` folder into your game's `Interface/AddOns` directory.
3. Move only the standalone `Peddler`, `Gearwise`, `Wayfinder` and `XPCounter`
   folders to a backup outside `AddOns`. Keep every other addon installed.
4. Start WoW and enable Mini QoL.

Downloads contain clean defaults. Your existing MiniQoL saved settings are kept.
To import settings from the four standalone addons, the optional Windows
installer creates account/addon backups and checks that unrelated addon folders
are unchanged. Supply your own account directory explicitly:

```powershell
.\tools\Install.ps1 -AccountRoot "C:\Path\To\World of Warcraft\_forever_\WTF\Account\YOUR_ACCOUNT"
```

Use `-AddonRoot` if your game is outside the installer's default location.
Backups go into `addon-backups` under your Windows user profile unless you supply
`-BackupParent`. Run the installer from a source checkout, with Python and `lupa`
installed, while WoW is closed.

**Dialogue** replaces the game's gossip and quest windows with one of its own,
about the same size and in the same place: the NPC's portrait and name in a
bronze header, the text on parchment (or the panel's dark bronze, under *Look*),
then the options, objectives and rewards. Drag the header to move it; *Window
size* and *Window position* are on its page. Keys are part of the window:
**1–9 / 0**, including the numpad, pick options and reward choices, **Space**
accepts, continues or completes a quest, and **Esc** leaves. Selecting a reward
and turning in the quest are separate actions, a PvP or gold-costing quest asks
first, and Gearwise's upgrade arrows still mark the rewards. Keys yield to
typing, combat, popups, settings and gamepad mode. Switch *Mini QoL dialogue
window* off to keep the game's own windows, with the same keys on top of them.

## AI Chat on Windows

Start the companion from the source checkout with Python 3.10 or later. Use a
model ID available from your provider. `--ask-key` prompts for the key privately.

```powershell
python tools\AIChat.py --model gpt-6.1-terra --ask-key
python tools\AIChat.py --mode responses --model gpt-6.1-terra --ask-key
python tools\AIChat.py --mode messages --model claude-sonnet-4-6 --ask-key
```

For a custom endpoint, use `--base-url` with your provider's API path, including
`/v1` where required. `chat` is the default mode and appends `/chat/completions`.
`responses` appends `/responses`, and `messages` appends `/messages`. Use
`--endpoint` when the provider gives you the full POST URL, such as an Azure
deployment URL with an `api-version` query parameter.

```powershell
python tools\AIChat.py --base-url http://localhost:11434/v1 --model llama3.2
python tools\AIChat.py --base-url https://agent.example.com/v1 --model hermes-agent --ask-key
```

The Hermes example uses its OpenAI-compatible API and the model ID advertised
by that Hermes server. For a custom JSON endpoint that returns `{"reply":"..."}`,
use `--mode agent --endpoint <full URL>`. The companion sends `request_id` and
`messages`, an array of objects with `role` and `content` fields.

### Provider settings file

Save a JSON file for each provider you use. This example configures an
OpenAI-compatible gateway with extra headers and model-specific parameters.

```json
{
  "mode": "chat",
  "baseURL": "https://gateway.example.com/v1",
  "model": "organization/model-id",
  "apiKeyEnv": "MY_MODEL_API_KEY",
  "timeout": 180,
  "headers": { "X-Project": "miniqol" },
  "headerEnv": { "X-Gateway-Key": "MY_GATEWAY_KEY" },
  "requestOptions": {
    "temperature": 0.3,
    "max_tokens": 1024,
    "chat_template_kwargs": { "enable_thinking": false }
  }
}
```

```powershell
python tools\AIChat.py --config .\my-provider.json
```

Keep the settings your provider needs. `apiKeyEnv` and `--api-key-env` name the
environment variable containing the main key. `headerEnv` maps additional HTTP
header names to environment variable names. For an Azure-style `api-key`
header, use `"headerEnv": { "api-key": "AZURE_OPENAI_API_KEY" }`. The companion
also accepts `MINIQOL_AI_API_KEY` for the selected endpoint, `OPENAI_API_KEY`
for OpenAI's API, and `ANTHROPIC_API_KEY` for Claude's API. Use HTTPS for
credentials and custom headers sent to a remote host.

`requestOptions` takes the exact JSON field names supported by your endpoint.
For example, a Responses endpoint may use `max_output_tokens` and
`"reasoning": { "effort": "low" }`, while a Chat Completions endpoint may use
`max_completion_tokens` or `max_tokens`. The companion supplies the model,
conversation, and synchronous response settings. It displays the text result,
and any agent tools run on the provider's side. Use `python tools\AIChat.py --help`
to see command-line options.

### In game

1. In WoW, type `/mqol ask`, or open **AI Chat** in Mini QoL. You can bind
   **Toggle Mini QoL AI Chat** in the game's **Keybindings** menu.
2. Enter a question and press **Enter**, then **Ctrl+C** to send the selected
   prompt to the companion.
3. After the Windows chime, press **Ctrl+A**, then **Ctrl+V** in the same field
   to display the reply. Scroll the transcript to see earlier replies. Choose
   **New chat** to clear it.

WoW addons use the clipboard for this handoff. If you copy something else
while waiting, use **Select prompt** and copy it again to recover the reply.
Each request sends your question and up to three previous turns from this
chat to the configured provider. The transcript is kept for this WoW session.

## Auction price sync on Windows

With MiniQoL and Python 3.10 or later installed, run this from the source checkout
and adjust the game folder if needed.

```powershell
python tools\SyncAuctions.py --install --game "C:\Program Files (x86)\World of Warcraft\_forever_"
```

The companion starts at Windows sign-in. It looks for the exact WoW Forever
installation and checks [auctionhouse.tk.gg](https://auctionhouse.tk.gg/data/)
at game start and hourly during play. It stays idle with the game closed.
The installer reads the region from the game configuration. Use `--region us`
or `--region eu` to override it. The download covers Alliance and Horde markets
in that region. Neutral Blackwater markets are excluded.

Open `/mqol auctions` to see the selected market, the number of items and the
snapshot age. MiniQoL uses the game's ruleset even on realms without a name.
WoW reads the file at login or with `/reload` anywhere. If the download finishes
after login, reload to pick it up. Snapshots expire after six hours. The companion
keeps its last good data and a log under `%LOCALAPPDATA%\MiniQoL\AuctionSync`.

**QoL Sell** shows sales pace beside your bag count. Tooltips show estimated
24-hour volume, how many hours could be compared, and the last estimated sale
when available. Confirmed commodity purchases are included in volume. Gear
sales are estimates. Stock turnover compares estimated units sold with average
listed stock, so it can exceed 100%. The pace label requires at least 18
observed hours for synced data. A recent daily average appears after at least
36 hours of earlier observations across separate daily windows within a week.
Items with a random suffix share sales estimates across variants. Their prices
come from matching in-game listings.

Newer local prices and usable scan pairs take priority, including on a tie.
A complete local scan clears quotes for missing listings and preserves price
history. A partial scan updates only what it read. The hourly volume remains
visible beside a newer local estimate for context.

## Authors and credits

Most of the addon implementation is by **[saad780](https://github.com/saad780)**:
the MiniQoL shell, panel, runtime, NPC shortcuts, integration/build tools,
Gearwise, Wayfinder's original implementation and XP Counter. The bundle also
includes these contributions from other projects:

| Component or contribution | Credit | Terms |
| --- | --- | --- |
| [Gearwise](https://github.com/saad780/Gearwise) | saad780 | MIT; original notice retained |
| [Gearwise stat values](src/Modules/Gearwise/README.md#stat-values) | Informed by [SixtySim](https://sixtysim.com/data/) for WoW Forever build 1.60.1.71346 | Free to use with credit |
| [Wayfinder](https://github.com/saad780/Wayfinder) and [XP Counter](https://github.com/saad780/XPCounter) | saad780, with the Wayfinder contributions below | GPLv3 in this distribution |
| [Peddler](https://www.curseforge.com/wow/addons/peddler) | Cartas @ Bloodfang-Classic and upstream contributors; Forever adaptations by saad780 | Upstream public-domain dedication; local adaptations GPLv3 |
| [Carbonite All-in-One](https://github.com/IrcDirk/Carbonite-All-in-One-Retail-Classic) town-service and transport data | Carbonite contributors, maintained by IrcDirk | GPLv3 |
| [Polestar](https://github.com/fitzforge/polestar) walking router and maps | Polestar contributors, Cillian Berragan, and Leffe | GPLv3; upstream notices retained |
| [OpenMap](https://github.com/openmap-world/openmap) scroll controller and coordinate/layout adaptations | OpenMap contributors | MIT; notice retained |
| [ControllerSafeMenu](https://github.com/ArtisanGW/ControllerSafeMenu) | Artisan | MIT; notice retained |
| Game-derived map masks and client artwork | Blizzard Entertainment; mask tracing/generation by OpenMap contributors | Separate asset rights; see the retained provenance notices |

The panel's layout is inspired by [Leatrix Plus](https://www.curseforge.com/wow/addons/leatrix-plus)
by Leatrix, and the dialogue window and NPC shortcuts by [Dialogue UI](https://www.curseforge.com/wow/addons/dialogueui)
by Peterodox. Their code and artwork are not bundled. See
[THIRD_PARTY.md](THIRD_PARTY.md) for source locations, modifications and full
attribution, including the distinction between software and game artwork.

## License

The **combined Mini QoL software distribution is licensed under GNU GPL version
3 (`GPL-3.0-only`)**, including its Carbonite-derived data. See [LICENSE](LICENSE).
You may use, modify and redistribute it under those terms; it comes without
warranty. Retained MIT notices and Peddler's upstream public-domain dedication
continue to apply to their respective components. The GPL does not grant rights
to Blizzard's game artwork or trademarks. See [COPYRIGHT](COPYRIGHT) and
[THIRD_PARTY.md](THIRD_PARTY.md) for the scope of each notice.

## Auction house

At an auctioneer, three tabs join the game's own. They are built from the
auction house's own art and controls, so they look like the rest of it.

**QoL Buy** searches by name or pasted item link, or browses with **Filters**:
category, subcategory, slot, required level, the most you will pay per item,
sort order, the client's usability and rarity filters, and exact names.
**Favorites** searches the items you have starred. Results list each item's
lowest price and how many are for sale; click a column to sort. Pick a result
for its listings: a commodity shows its price tiers with a quantity box, **Max**
and the running total; other items list each auction to buy out or bid on. The
price is checked again on the click, and the game confirms the final total.

The category browser is on the right. With Gearwise active, choose **Filters**
and turn on **Upgrades only** to show gear it recommends for your current build
and equipment. Click **Upgrade %** to sort the loaded results, or choose
**Highest upgrade %** in the filters. Browse scores use the auction's sample
item and individual auctions use their own item links.

**Lists & recent**, below the categories, opens your shopping lists and recent searches.
**Add search** puts the current
search (with its filters) on the list, **Search list** runs every search on it
in turn and gathers the results, and right-clicking a search moves, edits or
removes it. The list menu makes, renames and deletes lists, and copies your
Auctionator shopping lists across. **Recent** keeps your last twenty searches.
**Full scan** checks every listing and records the lowest buyout per unit for
each item. The auction window shows the percentage read. Opening the auction
house starts a scan if there is no completed scan for your realm and faction,
or if the last one is more than 24 hours old. The button shows scan progress and
the cooldown. Hover over it to see when the last scan completed and when you can
scan again.

**QoL Sell** lists your bags by item type, stacks counted together, with each
item's last known auction price. Pick one and it fills in the whole stack, your
default duration, and a price from your rule, saying where the price came
from. Click a listing under **Current prices** to price against it; **Price
history** shows the lowest price seen each day, and **Your postings** what you
posted before. After **Post**, the next item is picked for you; **Skip** moves
on without posting.

**Alt + right-click** a bag item to mark it for auction, or right-click its
row in **QoL Sell**. A blue **AH** appears on marked slots in the default bags
and Baganator. Use the same action to remove the mark. The mark stays
with that item type and variant on your character, including future copies.
The Auction House page in `/mqol` picks other keys under **Marking modifier**,
counts your marks and clears them. Vendor marking takes a click that matches
both, and the page warns when your keys include its keys.
When you talk to an auctioneer with marked items in your bags, **QoL Sell**
opens the **Marked items** queue and fills in your default price and duration.
Click **Post marked** for each listing. **Skip** passes over the current item
for this visit and **All bag items** returns to the regular Sell list.

**QoL Cancel** lists your auctions with their time left. **Undercut scan**
checks each item's live price and marks the auctions someone has undercut;
**Cancel undercut** cancels them one click at a time, as the game requires.

**Settings**, on every tab, chooses the selling rule: match the lowest buyout,
undercut it by a percentage, or by a fixed amount (typing in a box picks that
rule). With no buyouts listed, price at a multiple of the vendor price (twice
by default) or leave it to you. It also sets the default duration, whether to
keep your price when your own auction is already the cheapest, whether to move
to the next item after posting, and whether to show auction and vendor sell
prices in item tooltips. Under **Mini QoL**, prices show the total value of the
matching items in your bags. Hold **Shift** to add the price per item in
parentheses. **Est. AH sales** supports both [Auction Sync](#auction-price-sync-on-windows)
and local scans. It compares two completed full scans about 15–28 minutes
apart and estimates sales from stock that disappeared before expiry. Stay at
the Auction House after the first scan and Mini QoL will try a follow-up when
the server cooldown ends. Cancellations and relistings can affect the estimate.
Short samples with fewer than three estimated units show the observed change
without projecting a daily rate. The estimates are stored locally.
**Auction House** and its tooltip prices are
on by default.
Mini QoL names other active auction addons in chat when it detects them.
You can switch the module off in `/mqol auctions` and reload.

In **QoL Sell**, green rows mark items whose recorded auction price is at least
5% above vendor by default. In **Auction settings**, check a percentage, a
coin amount per item, or both. An item must meet every checked minimum.
Clearing both boxes turns the highlight off. With the Vendor module enabled,
hold your Peddler marking modifier (Ctrl by default) and right-click an item
in the Sell list to toggle its vendor mark. A coin beside its name shows
that Peddler will sell it at a vendor.

## Professions

The recipe list shows your estimated skill-up chance on each learned recipe,
and the crafted item's tooltip shows the same estimate. **Sort**, next to the
recipe filters, can order recipes within their categories by name, skill-up
chance or how many you can craft. **Game order** restores the original order.
Check **Hide categories** in the Sort menu to apply the sort across one list.
The Gamepad UI uses the game's original recipe list. Under **Professions** in
`/mqol`, **Estimate Working Overtime** optionally includes the Legacy talent
in yellow and green skill-up estimates.

## Build and validation

The `MiniQoL` directory is the installable addon. Original component inputs live
under `src/Modules`, and the shell under `src/MiniQoL`.

```powershell
python -m pip install lupa
python tools/build.py --output build/clean
python tests/run.py build/clean/MiniQoL
```

The first build compiles Wayfinder's terrain and lift connections. It checks
every grid against the source decoder and caches verified maps in
`build/walking-cache`. Changing the maps, costs, router or compiler rebuilds
the cache automatically.

The builder accepts exactly the four named components and rejects unrelated
addon folders. A normal build contains defaults, not personal settings. The
optional `--account` import creates a private local profile snapshot; keep those
builds, account backups and `WTF` data out of source control and releases.

Every build includes a WoW Forever gear catalog for **Nearby upgrades** (`/mqol nearby`)
and item searches (`/mqol find [name]`). It loads when you first use it. The catalog
includes vendors, quest rewards, creature drops, dungeon entrances and chests.

World search also ships with its own catalog of containers, supplies, merchant
inventories, NPCs, quests, creatures, gathering nodes and dungeons. To regenerate
it, run `python tools/import_world_search.py <forever-db-checkout>` using the
World search revision in [THIRD_PARTY.md](THIRD_PARTY.md).

Personal builds can still use `--outrider-data "<WoW AddOns directory>"` to import
the installed Outrider packs, including additional World Search data. Outrider can
stay disabled in game. Keep those imported packs in your local build.

Offline checks cover scope, Lua compilation, source references, settings, panel
navigation, NPC shortcuts, native map API mixin lookups during player sampling
and session-only map views. In-game validation of the combined addon remains
pending.

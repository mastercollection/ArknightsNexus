# ArknightsNexus

ArknightsNexus is an app that helps Arknights players with operator data, item
data and operator promotion planning. It is a Flutter app for Windows,
Android and the web (https://mastercollection.github.io/ArknightsNexus/);
layouts adapt to the window width (bottom tabs on phones, an icon
rail on wider windows, master-detail operators on PC).

## Layout

| Path | Contents |
| --- | --- |
| `lib/app/` | App root, router and the responsive shell (`shell.dart`) |
| `lib/ui/redesign/` | Design tokens and the shared widget kit of the current layout (one import, `rd_widgets.dart`) |
| `lib/ui/` | Older shared widgets (dialogs, messages, media) still used by screens |
| `lib/i18n/` | `nexus_messages.g.dart` (5 locales) plus per-area additions in `extra/`; the selected region is also the UI language |
| `lib/features/` | Screens: home, operators (list/detail), items (list/detail), plan (index/operator), stages, account, settings; `tools/` (the tool registry and its hub) and one folder per tool; `shared/` (providers several screens read) |
| `lib/services/` | Region sync, data normalizers, cache-backed queries, data packs, plan costs, Penguin Stats, image cache, diagnostics |
| `lib/repositories/` | Storage: region cache, user data, image cache, and the blob store for data that can be downloaded again |
| `lib/raw_models/`, `lib/domain/` | Upstream table models and the cached snapshot DTOs |
| `tool/` | `build_snapshots.dart`: builds the published region snapshots and data packs; `fetch_gamedata.dart`: downloads the upstream data the full-data tests read |
| `windows/runner/` | Windows runner, with the text recognition behind the recruitment tag reader |
| `web/` | Web entry page, manifest and icons |
| `site/` | Static pages published next to the web app (about, privacy policy, 404 redirect) |
| `worker/` | Cloudflare Worker that runs the game account login for the web build |

## Develop

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

Release builds: `flutter build windows --release`, `flutter build apk --release`,
`flutter build appbundle --release`. Android release signing reads
`ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and
`ANDROID_KEY_PASSWORD`; without them the debug key is used. Tagging `v*` runs
`.github/workflows/release.yml`, which publishes the Windows build, and the
Android ones once the signing key is set up as described at its top. Started by
hand on a branch, it only checks that everything builds.

`lib/i18n/nexus_messages.g.dart` holds the original translations; do not edit
it by hand. Put new strings in the matching `lib/i18n/extra/<area>.dart` with
values for all five locales.

The game account import calls the Yostar and game servers directly on
Windows and Android. The browser cannot (no CORS headers), so the web build
signs in through the account proxy Worker in `worker/` and has no import
unless it is built with
`--dart-define=NEXUS_ACCOUNT_PROXY_URL=https://<worker>.workers.dev/`. The
Pages workflow passes the repository variable `NEXUS_ACCOUNT_PROXY_URL`;
see `worker/README.md` for deploying the Worker.

## Game data flow

The app needs one normalized `RegionSnapshot` per region (operators, items,
building formulas, terms, stages, enemies, recruitment and the names behind
raw ids). It gets it in this order:

1. **Published snapshot (default).** `.github/workflows/pages.yml` runs
   `tool/build_snapshots.dart`, which fetches the raw tables and normalizes
   them with the app's own code (`lib/services/region_source.dart`), and
   publishes the result on GitHub Pages:
   `https://mastercollection.github.io/ArknightsNexus/data/manifest.json` plus
   `data/v{schemaVersion}/{region}/snapshot.json` (schema 11: about 22 MB of
   JSON per region, about 2.6 MB as served gzipped).
   `PublishedSnapshotSyncService` reads the manifest, skips the download when
   the cached snapshot already has the published `VersionControl`, otherwise
   downloads the snapshot, checks its size and SHA-256, decodes it on a
   background isolate and derives the summary, status and terms files from
   it.
2. **Raw upstream tables (fallback).** When the manifest or snapshot cannot
   be fetched or verified, the region or this app's
   `RegionSnapshot.schemaVersion` is not published, or the published copy is
   older than the cached snapshot, the app logs the reason and falls back to
   `DartRegionSyncService`: about 100 MB of tables from
   `raw.githubusercontent.com/ArknightsAssets/ArknightsGamedata`, normalized
   on the device.

Besides what the detail pages show, a snapshot carries:

- per operator, the facets the list filters and sorts by (position, branch
  and faction ids, damage kind, module types, maximum stats, how it is
  obtained, and whether it is recruitable, limited, a kernel operator, a
  summoner or has an ammunition skill), its base skills, trust bonus,
  potential modifiers and module missions. Module stories are not stored;
- per enemy, the archive order, formatted ability lines, linked enemies, race
  tags, skill points and the stats each level row defines;
- per stage, the EXP and LMD rewards and the ids of its Challenge Mode and
  six-star variants;
- a `recruit` block: the tags recruitment offers, the pool by operator id and
  the rarity bands of the recruitment times, with rarities on the operators'
  1 to 6 scale;
- a `reference` block: the names behind the raw ids (factions, branches, base
  rooms, enemy races, map tiles, devices), the enemy grade brackets, the
  weekly opening days of the supply stages and the forced openings. For
  operators borrowed from a region that is ahead, the published snapshot adds
  the faction, branch and room names only that region has, in its language.

`gacha_table.json` is the one required upstream table that may be missing: a
recruitment table that is absent upstream (HTTP 404) or cannot be read leaves
the `recruit` block empty with a `problem` text and does not fail the sync.
Any other failed download fails the sync.

Operators, items and stages are read through their services. The blocks no
service exposes are read through `regionSnapshotProvider`,
`regionReferenceProvider` and `recruitDataProvider`
(`lib/features/shared/region_snapshot_providers.dart`), which are empty while
the region has no data.

A stage's map and spawn schedule are not in the snapshot: `StageService`
fetches the stage's level file (tens of kilobytes) from the same upstream
repository when its page opens, on every platform, and keeps the last few for
the session. `StageService.levelDetail` does the same for any other upstream
level file (a mode's operation, a contract map, a paradox simulation) and
shares that cache. A story environment stage of the main story names no file
of its own and plays that of its standard stage under its own rules; a stage
of a region ahead reads the file of that region. The upstream repository
lacks the level files of some older events; those pages show no map. `dart
run tool/fetch_gamedata.dart` downloads every region's tables and level files
(about 300 MB per region) for `flutter test --tags full-data --run-skipped
test/full_data`, which normalizes every stage and checks the whole snapshot
of each downloaded region.

The freshness check runs once per region per app session; the manual sync
buttons use the same order. A check that fails serves the cached snapshot.
Without one the region has no data, and the next read of it checks again;
nothing retries by itself, because that check is a whole download. When it
goes through, everything that reads the region's data reloads, as after a
manual sync. Pages can lag upstream by up to the hourly publishing interval
plus the build time.

Point the app at another data site (a fork or a local build) with
`--dart-define=NEXUS_DATA_BASE_URL=http://127.0.0.1:8765/data/`.

### Data packs

Besides the region snapshot, a tool can publish its own data file per region,
a pack. One `PackSpec` (in `lib/services/normalizers/packs/<id>_pack.dart`,
registered in `pack_registry.dart`) names the upstream tables it reads, turns
them into its data type in the site generator and decodes that type in the
app; a spec that is not enabled is never built, listed or loaded.
`tool/build_snapshots.dart` builds the packs in the same run as the
snapshots. They live outside the snapshot's schema folder, at
`data/packs/{region}/{pack}.json`, or `data/packs/{region}/{pack}/{shard}.json`
for a pack split into shards, and `manifest.json` lists them under a
top-level `packs` key (region, then pack id, then `formatVersion`,
`buildRevision`, `versionControl`, `sourceVersions` and one file entry with
path, SHA-256 and size per shard). The key is absent while no pack is
published, and apps that do not know it ignore it. A pack that fails to build
keeps its published copy when that has the spec's format; otherwise it is
left out, with a warning on the workflow run. It never fails the region's
snapshot.

A spec has two version numbers. `formatVersion` is the shape of the encoded
data: the app loads a published pack only when the manifest entry has the
value of its own spec, so bump it with every change of shape. `buildRevision`
is for fixes that change the content but not the shape: the generator
rebuilds a pack when it differs from the published one, and the app ignores
it. Otherwise a pack is copied from the published site as long as the
upstream versions it was built from are unchanged, independently of the
generator fingerprint.

The app loads a pack on demand through `PackService`: from the session, from
the copy stored on the device (`BlobStore`), or from the site, checked
against the manifest's size and SHA-256. There is no raw-table fallback:
without the site and without a stored copy a pack is unavailable. A pack may
be older or newer than the cached snapshot, so tools must tolerate ids either
side lacks.

Level index. The pack `level_index` lists, for every level file of a region,
the enemies the level names (`enemyDbRefs`), each with its reinforcement
level, whether the level changes it (and with that its main stats) or defines
it whole, the enemy a harder difficulty swaps it for, whether the game counts
it as an enemy of the level, and its spawns in four counts: fixed (every
run), per hidden group (with the difficulties the level's own rules turn the
group on in), random (an upper bound over random groups and the packs they
draw) and branch (summons, boss phases). Spawns of enemies the level does not
name, which only branches have, are kept apart per level (`unnamedSpawns`):
where an enemy may appear, counted nowhere. The index is keyed by level, not
stage: join it with `StageSummary.levelId` through `levelIndexKey`. One shard
per folder under `obt` plus `activities` (15 files, about 1.4 MB and 145 KB
gzipped per region). The pack is built only by the site generator, from a
checkout of the upstream level files: `dart run tool/build_snapshots.dart
--levels-dir DIR` (`DIR/{region}/gamedata/levels`), and
`--list-level-regions` prints the regions whose index is not current, so the
Pages workflow checks out only those. The hourly run also builds while a
region lacks a pack named in the workflow's `REQUIRED_PACKS`. The app reads
the pack through `levelIndexServiceProvider` (`LevelIndexService.level`,
`levels`, and `index` with `appearancesOf(enemyId)` and
`unnamedSpawnsOf(enemyId)`). Without the published site it fails with
`PackUnavailableFailure`, which `ToolFailureView` shows; a native build still
serves what it stored: single levels from their shard, the whole index once
every shard was loaded. For Integrated Strategies the index also says which
enemies a rule of the level changes outside emergency operations.

Story cast. The pack `story_cast` counts who speaks in which story, from
every script of the region's story archive. Only the site generator builds
it, from a checkout given by `--scripts-dir DIR`
(`DIR/{region}/gamedata/story`; it may be the one of the level files);
without one the published copy stays. `--list-script-regions` prints the
regions whose pack is not current, and the Pages workflow checks out only
those.

Search index. The pack `search_index` has what the search finds in the tools
with packs of their own (names, and what the rows say about them), in one file
of about 65 KB gzipped per region; the first search would load some twenty
files for it otherwise, ten times as much. The generator makes it from the
same tables with the specs in `searchIndexedPacks`, so a new
`buildRevision` of one of those asks for a new one here too (a test says so).
Without it, or without a part of it, the search reads the tools' own packs.

Regions ahead. The pack `preview` holds the enemies, stages, items, modules,
recruitment additions, terms and level devices a region ahead already has and
this one lacks, in the language of the region they come from. Nothing of it
is in the snapshot's lists, so no count or plan meets it by accident; CN has
no such pack. Medals, stories, illustrations, operator records and the
seasons of the modes come in the packs of their own tools instead, each entry
marked with its source. The pack `operator_forms` holds what is no operator
of the list: alternate forms, reserve operators, and the groups of operators
that are versions of one character.

### Building snapshots locally

```sh
flutter pub get
dart run tool/build_snapshots.dart --out build/site/data --regions kr
# optional: --previous-manifest https://mastercollection.github.io/ArknightsNexus/data/manifest.json
#           --fingerprint <hash>   (copy unchanged regions from the published site)
```

The tool is pure Dart; nothing it imports may depend on Flutter. To check a
local build end to end, serve its parent directory (for example
`python -m http.server 8765 --bind 127.0.0.1 --directory build/site`) and run

```sh
flutter test test/integration/published_snapshot_roundtrip_test.dart --run-skipped   --dart-define=NEXUS_DATA_BASE_URL=http://127.0.0.1:8765/data/
```

which installs KR from that site and compares it with a raw sync.

### GitHub Pages

The site root is the Flutter web app (`flutter build web --base-href
/ArknightsNexus/ --no-web-resources-cdn --pwa-strategy=none`); `site/` adds
`about.html`, `privacy.html` and `404.html` (it must not contain an
`index.html`), and `data/` holds the snapshots and data packs. Every deploy
replaces the whole site, so every build runs all three steps. The workflow runs hourly, on
pushes to `main` that touch `lib/`, `web/`, `assets/`, `pubspec.*`,
`site/` or `tool/`, and manually. The hourly run only builds when an upstream `data_version.txt`
differs from the published manifest or the generator inputs' fingerprint
changed; unchanged regions are copied from the published site after
checking their SHA-256, and a region that fails to build keeps its
published copy.

One-time setup by the repository owner: **Settings → Pages → Build and
deployment → Source: "GitHub Actions"**. Then run the "Pages" workflow once
from the Actions tab (or push to `main`).

## User data

`user_data.json` (schema 5) holds the favourites, the plan, the item counts
and the imported game account, plus `toolState`, one small JSON object per
tool keyed by the tool's id, and `prefs` (the region, whether unreleased
content is listed, and the Penguin Statistics server, which follows the
region until one is chosen). All of it travels with export and import. A tool
document may take 32 KiB and all of them together 256 KiB, counted on the
indented UTF-8 text; an import may be 2 MiB, both as a file and as the app
stores it.

A file exported by a newer version of the app is refused instead of being
loaded with parts missing. Files of schema 4 and older, including the Tauri
app's, load with empty tool state and default preferences, and an earlier
build still opens a schema 5 file and ignores the new keys. A tool document
the app could not write again (a hand-edited file can hold one) is left out
and the rest of the file loads.

## Tools

A feature that is not one of the main sections registers as a tool: one
`NexusTool` constant in its own `<area>_tool.dart` (id, hub group, icon,
order and a function returning its routes under `/tools/<slug>`), listed in
`lib/features/tools/tool_registry.dart`. A tool is hidden until its file says
`available: true`. As soon as one tool is available the app shows a Tools
section (`/tools`, the hub that lists the tools by group) in the rail and the
home sidebar, and the phone tab bar becomes Home, Operators, Plan, Items,
More: More opens the hub, which on phones also links to Stages, Account and
Settings. Back climbs tool page, tool, hub, home. Other features link to a
tool only through its link function (`enemyPath`, `eventPath`,
`recruitLookupPath`, `farmItemPath`, `storySetPath`, `gachaPlannerPoolPath`,
...) and only while the tool is available (`nexusToolsProvider` and
`offers(tool)`) and the region has the target.

The widget kit holds the pieces every tool page uses. `RdToolPage` is the
page frame (header with a back button that pops or falls back to the hub
through `toolBack`), with `RdToolLoading` and `ToolFailureView` for the
loading and failure states; the failure view explains a missing data pack
with the `kit.pack.*` strings. `RdFacetChips`, `RdFilterPanel` and
`showRdFilterSheet` build filters as a 300 px side column or as a sheet, and
`RdCountdownChip` shows the time left until a date. `RichTextContent` renders
game markup; `parseRichMarkup` (`lib/services/rich_description.dart`) chooses
the tag families that are highlighted (`ba` for operator texts, `cc` for base
skills, `lv` for stage texts), and `parseRichDescription` stays the operator
default. Two larger image kinds exist beside the icons,
`CachedImageKind.portraitCard` and `mapPreview`: they belong on detail pages,
are decoded at the size they are shown, and open full-window through
`showRdImageViewer` only after a tap.

A tool shows a level with the content of the stage page, the widget
`StageDetailBody` (`lib/features/stages/stage_detail_body.dart`). It takes a
stage of the stage table (`StageSource`) or any upstream level file
(`LevelSource` over a `LevelRef`) and shows the same map, playback and enemy
list; for a level file the sanity cost, briefing, rewards and difficulty
switch are left out, because only the stage table has them. The tool hosts
the level on its own route `/tools/<slug>/level/:level`, where the segment is
`LevelRef.toParam()` and is read back with `LevelRef.tryParse()`; the body
changes no route itself (back and variant picks are callbacks). The host may
pass the level's code and title later or leave them blank: the page reloads
only for another level file, and a level without them is titled by its file
name. The map accepts extra drawing (`StageMapOverlay`) and reports taps on
tiles (`StagePlayer.onTileTap`); both use `StageMapGeometry`, the same tile
positions the map is painted with.

Widget tests of a tool use `pumpTool` and `fakeTool` from
`test/support/tool_test_support.dart`, which inject their own tool list; no
test asserts which tools the app has registered or enabled.

## Features by screen

With "Include unreleased content" on, the default, lists, tools and the
search also show what a server that is ahead already has: operators, modules,
outfits, stages, events, enemies, items, stories, illustrations, medals and
seasons of the modes. It carries the unreleased badge, keeps the official
text of its source, stays out of the region's own counts and disappears with
the setting. The paragraphs below only say where it differs. What no table of
the game states and the app concludes or limits by itself is said on the page
or its help sheet; the numbers of that kind are named here too.

Main sections:

Home opens with an event strip (`lib/features/home/home_event_strip.dart`):
running events and seasons of Integrated Strategies, Contingency Contract and
Reclamation Algorithm with a countdown, events whose rewards can still be
claimed, and what opens next. A tile opens its event, or the guide of its
season. The strip reads the `events` pack, whose `modeWindows` carry the
seasons, and is left out while the pack is not available. Below it are the
linked account with an estimate of the current sanity and shortcuts to the
first eight available tools. The plan summary is recomputed when home becomes
the visible page again and when the operator plan page saves. On phones,
pulling the page down syncs the region.

Search: the search button at the top of the rail or sidebar, the one in the
header of the Tools page, or Ctrl+K (Cmd+K on macOS) opens one field for
everything the app has pages for: operators, items, stages, enemies, events,
stories, illustrations, outfits, medals, the entries of the game modes, tools
and pages. It finds names, code names, stage codes, zones, archive codes,
classes, branches, skills and talents in the language of the selected region,
and tools by the words players use for them. Case, accents and full-width
letters do not matter, and names are found without their apostrophes and
hyphens too (`kaltsit`, `thrmex`). It lists the last ten opened results when
nothing is typed. Arrow keys, Page Up/Down and Enter work throughout. It
searches on the device; nothing you type is sent anywhere. A kind of content
is a `SearchSource` in `lib/features/search/sources/`, listed in
`search_sources.dart`; it shows only while its tool is available and loads
its data when something is typed.

Operator list: filter by rarity, class and branch (a class opens its
branches), position, attack type, recruitment tags, affiliation (a nation >
group > team tree), obtain category (recruitment, recruitment only, kernel,
limited or festival), modules, mechanic tags (summons, ammo-type skills,
special badge; derived from the game data and labelled so), status terms,
ownership and favourites. Sort by release, rarity, name (not in the CN and TW
regions, whose names have no usable order in the data), class, max HP, ATK,
DEF or cost in either direction, and by elite phase and level with an
imported account; stat orders use the table's numbers without trust,
potential or modules and say so. The search box matches names, code names,
classes, branches, tags, terms, affiliations, skills and talents and suggests
them as you type. Every tile has a favourite star, and Amiya's names her
other classes. A switch adds the operators nobody can obtain, whom the game
only lends; they count nowhere. The address keeps filters, sorting and
direction, so a list can be linked:
`/operators?class=Guard&rarity=6&sort=maxHp`.

The operator page (`lib/features/operators/operator_detail_view.dart`) shows
the code name, a melee / ranged chip and how the operator is obtained: the
game's own line with badges for public recruitment, kernel headhunting and
the limited or festival mark of the handbook and the `gacha` pack. The
recruitment badge links to the calculator's lookup. A tap on the portrait
opens the full art in the kit's viewer (`charpor/<id>_2.png`, then `_1`); an
operator whose art the image source lacks gets a message. The stats tab can
add full trust, a potential rank and one module stage to the numbers. The
sums come from `operatorEffectiveStats` in
`lib/services/operator_stats.dart`, pure functions over `OperatorDetail` that
the DPS calculator shares; talents and skills are not applied, and the page
says so. Module cards list their unlock missions with a link to the stage, a
skill's range is drawn over the normal range with the added and removed cells
marked, and a block under the tabs links the operators of the same branch.

Every operator in the data has a page, also those the list leaves out.
Amiya's Guard and Medic classes have pages of their own, with a switch
between the three classes; the tables file the modules of all three under the
Caster, and `tmplId` tells which class a module is for. Pages link the other
versions of the same character, and the modules a region ahead has follow the
region's own.

Sections beyond the page's own tabs live in
`lib/features/operators/sections/`: `operatorSections` lists them, each in
its own file with an `available` flag and an `appliesTo` test, and the page
builds a section only while its tab is open. They are base skills, outfits,
the files (recruitment contract, token, basic information, physical exam,
archive files and promotion record, each with its unlock condition), the
voice actors per language with the text of every voice line, including the
few the game gives no title, the records, story appearances and the Paradox
Simulation. The story of each module stands on its card. A record shows its
introduction and what unlocks it, and opens in the story reader. The
simulation shows briefing, condition and reward, and its map opens in the
stage view with the squad the level gives, as no other operators can be
brought. The appearances list the stories in which the operator speaks, by
the number of lines under exactly that name; lines under another name or as
"???" are not counted. Records and simulations come from the
`operator_extras` pack. Tests override `operatorSectionsProvider`.

Stages are grouped the way the game plays them: main story, events (each with
its zones, month and a mark for permanent ones), Annihilation, supplies,
chips and the Stationary Security Service. Search finds codes, names, zones
and events across every difficulty. A stage page shows the map with a
playback of the enemies' portraits, the game's picture of the map, and its
rewards by group with the measured drop rate, the sanity per item, the
stage's rank for that material and how many your plan still lacks. For an
event that stays open in Record Restoration it says which numbers are the
event's and which were measured in the permanent stage. The rates come from
Penguin Statistics (penguin-stats.io); the ranking is the app's own.
Annihilation operations show the reward of every kill count. The list ends
with the stages of regions ahead by event, with an estimated month where
there is one; their pages have no drop rates and no farming.

The stage page shows what each variant really is. Challenge Mode, Adverse
Environment, the story environment, six-star stages and the Emergency Supply
floors of the Stationary Security Service are variants of their operation,
each with its own life points, deployment limit, DP numbers, devices and
enemy stats as the level's rules set them; changed numbers are marked, the
rules are listed in words, and anything the app does not read is listed as
written. Where one rule adds to a stat and another multiplies it, the page
says that the order is assumed. The header shows the EXP and LMD of a clear,
the map marks and names its special tiles and devices (tap a tile to see what
it is), and enemies link to the enemy codex. Enemies the game does not count
are marked and left out of the total; the route numbers above the map include
them and say so. An enemy that stays on the map for ever does not lengthen
the playback. Where Record Restoration costs another amount of sanity than
the event did, the page and the stage lists show the record's cost, and its
EXP and LMD are worked out from it (10 per sanity) and marked as estimates. A
stage with a story links to the episode. A six-star stage's selectable
conditions are listed as the game's texts and are not applied to the numbers.

Plan: skill levels 2-7 are charged once per operator and masteries per skill;
the editor has one shared skill level (1-7) and a mastery picker per skill,
and plans saved with one level per skill collapse to the furthest level any
skill had reached (levels 8-10 stay that skill's mastery). The plan page has
two bulk actions behind a confirmation, "all to Elite 2 Lv.60" (sets the
target, so a higher target comes down to it) and "max everything", and the
operator page a "max target" button; none puts a target below the current
state. EXP is also shown as battle records against the owned ones, and the
LS-6 and CE-6 run estimate counts only what the inventory lacks. A cost table
lists EXP and LMD per rarity and elite phase, computed from the region's
level tables. `planShortageProvider` (`lib/features/plan/plan_shortage.dart`)
gives other screens need, owned and shortage per item of the saved plan, as
listed or expanded through the workshop recipes.

Each planned operator opens in place into its steps in game order (level caps
and promotions, skill levels, masteries, module stages); tapping a step
includes the ones before it, and progress already made sits behind "I already
have progress". The totals name the open stage with the least Sanity for each
missing material and an upper bound of the Sanity in total (drop data:
Penguin Statistics). A plan can be shared as a link or a code that holds
operators and targets only, and is previewed before it replaces or merges
with your own, or as a PNG picture with the operators, their targets and the
materials owned and missing. A picture holds 30 operators, a number of the
app's own; the rest go in the next one.

Amiya's Guard and Medic classes have plans of their own with only their
masteries and modules; elite phase, level and skill level stay in her own
plan, so nothing is charged twice. An older plan or share code that holds
their modules hands them over once. Modules of a region ahead can be planned
while unreleased content is shown. The totals say how many of them they
include, and a planned one stays in the plan and its cost when the setting is
turned off. Data that could not be loaded never removes anything from a plan:
the page says what the totals lack and offers to try again.

Account: after importing a game account the page shows how the roster stands:
owned operators, elite phases, max levels, potential, masteries and modules
per rarity, for every class or one. Put together your own stat tiles (for
example 6-star operators at elite 2 with mastery 3) and tap one to see the
operators behind it. The page also lists the operators public recruitment can
still give you and the whole depot by item class, each item opening its page.
The overview can be saved as a picture, without your UID unless you turn it
on, and the roster can be shared as a link or a code that carries everything
in itself, without the UID or the nickname and without any web service. Paste
a link or code from somebody else to look at their roster; nothing of it is
stored.

Item index: The Items page lists the depot with editable owned counts or,
with one switch, every item of the game: event currencies, sanity potions,
permits and vouchers, operator tokens, packs and furniture sets. Filter by
category, tier and source, or search by name, text or event. An item's page
shows its recipes with by-product chances, the recipes and operators that
need it, pack contents, shops, the events it belongs to, what sets it apart
from other items of the same name, the stages the game lists (every
Annihilation map by its own name), and the measured drops of Penguin
Statistics, sortable by rate, reports or sanity per item. Items of a region
ahead stand at the end of the list, and their pages have no drops or uses.
Items your plan still lacks carry a badge with the missing amount; on the
item's page it opens the best sources.

The settings hold the preferences the whole app reads: whether unreleased
content is listed, and which Penguin Statistics server the drop rates come
from (the data region's unless one is chosen). What changed in a version is
written in `assets/changelog/changelog.json`, newest first, one entry per
version with the same lines in all five locales; after an update the app
points to the entries between the old and the new version once. It goes by the
version in `pubspec.yaml`, so an entry is announced only after the version was
raised. The Pages build carries its commit (`NEXUS_BUILD`) and publishes it as
`app_build.json`; a running web app that finds another commit there offers a
reload and never reloads by itself. Before reloading it fetches the app's own
files (code, engine, fonts, bundled assets) past the browser's cache, which
GitHub Pages lets it keep for ten minutes.

Tools:

Enemy codex (Tools > Enemies, `/tools/enemies`): every enemy of the region's
in-game archive as a searchable grid (name, code, ability text; `?q=` in the
URL), sortable by archive order, code, name or a base stat, with six
multi-select filters (rank, race, attack method, movement, damage type,
status immunity) and a switch for enemies with reinforced levels. An enemy's
page (`/tools/enemies/<id>`, next to the list from 1000 px) shows its facts
and description, Base / Reinforced tabs, abilities with sub-headings, a
"removed by Silence" mark and tappable battle terms, stats with the archive's
grade letters and a percentile bar computed against the archive's base stats
(the letter of a value exactly on a bracket bound is the app's reading),
minimum-damage hints, an attack-range diagram (reached tiles are an
estimate), the nine statuses with the operators that apply each, linked
enemies and the raw skill/talent values (a reinforced level is completed from
the base level and says so). The enemies of a region ahead follow under a
heading of their own; their grades compare them with the region's archive,
and their stages are listed only once the region has them. The stage page's
enemy panel is built from the same blocks and links to the codex. All data
comes from the snapshot (`EnemyCodex` in `lib/services/enemy_service.dart`);
page blocks are registered in `lib/features/enemies/sections/`.

The enemy page lists every stage an enemy appears in: main story by episode
with its difficulties together, events newest first, Annihilation, Supplies
and Stationary Security Service, each with the number the fixed waves spawn
and a mark for reinforced levels. "+" and "May appear" mark random or
conditional spawns, and "Not in waves" an enemy the stage data only names.
"*" marks Icebreaker Games stages where one of the two difficulties swaps the
enemy for another and the data does not say which. Levels where the enemy
does not count towards the number of enemies are marked. Maps outside the
stage list are counted per mode and link to where it appears: the themes,
seasons and maps of the game modes, and the operators whose Paradox
Simulation has it. The list needs the published `level_index` pack, and some
old events have no level files upstream.

Recruitment calculator (Tools > Recruitment, `/tools/recruit`): mark up to
five tags of a recruitment slot, by tap or by typing the start of their
names, and see every one- to three-tag combination that matches someone, best
guarantee first, with the candidates as portrait chips that open the
operator. Results are for the longest recruitment time of the region's table;
a combination that only matches one- or two-star operators (Robot, Starter)
is judged at its own time band and says which timer to set. Top Operator and
Senior Operator follow the table's `specialTagRarityTable`. Sheets hold the
rules with the time bands read from the data, the shortest combinations that
guarantee four or five stars, the combinations that can return a chosen
operator (`recruitLookupPath`, `/tools/recruit?operator=<id>`) and the tags
to watch for favourite operators. A lookup row that only holds at a shorter
recruitment time takes that time to the calculator with its tags; the
calculator then judges every combination at that time until its time pill is
removed. A switch, off at first and kept for the session, counts the
operators that recruitment already returns in a region ahead; every
combination they change says what it returns today. With an imported account
each candidate shows "not owned" or its potential. The logic is
`RecruitEngine` (`lib/services/recruit_engine.dart`) over the snapshot's
recruit block; the marked tags and the chosen time live for the session in
`recruitSelectionProvider`. Every result assumes the game keeps the chosen
tags, which the rules sheet says.

On Windows the calculator also reads the tags from a picture file or the
clipboard. The text recognition of Windows works on the PC; the picture is
neither stored nor sent. It needs the recognition of the region's language,
which Windows installs with that language. A text counts as a tag when at
most a third of its letters differ from the name (a Korean syllable counts as
the two or three letters it is written with), and one not read exactly, or
with an unknown word right beside it, is marked as uncertain with the text
that was read. These limits are the app's own. The result is a proposal to
check: short tags are sometimes missed.

Farming helper (Tools > Farming, `/tools/farm`): for every growth material
the app ranks the stages that drop it by sanity per item, using the drop
matrix of Penguin Statistics (penguin-stats.io) for the chosen server. The
matrix is downloaded once per server, kept for four hours (on disk on native,
in memory on the web), renewed after that while the page is open, and can be
refreshed by hand; an older copy is used when the download fails. Cards show
the drop rate and the number of reported clears, mark Adverse and
limited-period stages, and hide stages with fewer than 100 reports unless the
filter is lowered. Weekly stages show their weekdays and whether they are
open on the server's current game day, craftable materials show their
workshop or factory recipe with the base by-product chance, and materials
nobody has reported yet fall back to the stages the game data lists. All
efficiency figures are estimates from player reports and are labelled as
such; the permanent copy of a past event stage is rated with the sanity cost
of Record Restoration, or where that is not known with the event's, which the
page then says.

The farming helper's events view (`farmEventsPath`) shows the running,
announced and upcoming events whose stages drop tier 3 or higher materials,
each compared with the best permanent stage. Where the chosen server has too
few reports, or the event has not started there, the rates measured on the CN
server stand in and are marked as an estimate. Both views can be narrowed to
what the plan lacks, and the filtered material table can be saved as an image.

Events (Tools > Events, `/tools/events`) lists every event of the selected
region, newest first, with search over event, currency and reward operator
names and filters for kind, contents and period. An event's page shows its
dates and reward deadline, the link between the first run and the rerun, the
Record Restoration date, the opening schedule, zones and stages (stages open
their own page), tier 3+ material drops, missions, sign-in totals and reward
operators. Events that only a server ahead has are listed as upcoming with an
estimated month, and lead to their stages and story. The page also lists the
event's medals, the enemies of the event's stages, Adverse Environment
included, and the modules and outfits released while the event ran; that list
compares dates only and claims no connection. It links to the event's story
and, while the event can be farmed, to the farming helper. The data comes
from the published `events` and `events_missions` packs.

Module missions (Tools > Module missions, `/tools/modules`) plans the
missions that unlock operator modules. By stage, it groups the missions of a
stage into as few runs as their squad rules allow, shows who may fill the
free places, and compares the kills a run needs with the fixed waves of the
stage (random and summoned enemies and those the game does not count are left
out, and whether a run can be cleared is not judged). By operator, it lists
both missions of each module. The missions of unreleased operators and
modules stand apart, outside the runs. With an imported account it starts
with the modules that can be unlocked now. `?stage=<id>` and `?operator=<id>`
open one stage or operator with filters of their own; `&ready=1` keeps a
stage to the modules that can be unlocked now.

Headhunting simulator (Tools > Headhunting simulator, `/tools/gacha`): pick a
banner from the region's data, or a type and its rate-ups, and pull 1, 10, 100
or 300 times. It tracks six- and five-star counts, the pulls since the last
six-star and the chance of the next one, keeps a collection for the session
that links to the operator pages, and saves the results as an image.
`gachaPoolPath(id)` (`/tools/gacha?pool=<id>`) opens it on one banner, also a
past or unreleased one. Banners only the CN server has had are listed with a
month estimated like that of an upcoming event, from the usual delay of recent
events. Rate-ups the tables do not name are inferred from the
operators who joined on the opening day and marked as such; where a limited
banner still lacks one of its two six-stars, the known one gets its own share
only and the page says so. The help sheet tells the game's numbers from the
app's own constants. The logic is `GachaSession`
(`lib/services/gacha_engine.dart`) on the `gacha` pack. The same pack adds
"recruitment only" to the obtain filter of the operator list, extends
"limited" to festival operators, and shows both on the operator page.

DPS calculator (Tools > DPS calculator, `/tools/dps`): two modes over the
same list of up to 24 operator builds, one row per skill. Operators start as
they are in the imported account or the plan and can be changed in promotion,
level, trust, potential, skill level, mastery and module.

Damage compares them against one enemy: set DEF, RES, HP and the number of
enemies, or pick an enemy and its level from the archive. A row shows
normal-attack DPS, DPS during the skill, damage per use, the average over the
whole cycle and the hits to kill; a chart draws up to eight skills across DEF
0-3000 or RES 0-100. Talents and module effects count where they raise ATK,
attack speed or damage, change the attack interval or ignore DEF or RES
without a condition. Summons that attack have a row of their own with their
normal attack only, times the number you set. Healing shows healing per
second and per use for medics and for skills that heal allies, for the
wounded allies in range you set. One summon of each kind and one ally at
first, and at most 10 and 12, are the app's own numbers, as are the bounds of
20 and 600 for attack speed.

The numbers are estimates from the game's tables. Effects with a condition or
a chance, damage types that depend on the enemy, Elemental damage, other
operators' buffs, barriers, fixed healing and healing by talents are left
out. A skill that is only partly covered, such as one that lowers the enemy's
DEF, is marked and names what is missing.

Placement simulator (Tools > Simulator, `/tools/sim`): put a squad of twelve
and a Support Unit on the map of any stage that has map data and see each
operator's range turned to where it looks, with the enemy route tiles it
covers, while the enemies' playback runs underneath. Tiles, deployment limit
and ranges follow the game's data and texts, including modules that expand
the attack range and skills that reach a straight line or the whole map;
elite phase, skill and module start from your imported account or fully
trained. A skill's summon can be placed beside its operator, with its own
range, and leaves the map with it. No combat is calculated, and ranges that
depend on a condition are not covered. Arrows and short labels can be drawn
on the map, layouts can be saved under a name, and one can be shared as a
link (`/tools/sim?layout=<code>`) or a code, which opens as a preview and
names what the region's data does not allow. The limits are the app's own: 20
layouts, 40 drawings per map, 24 characters per label, one of each summon per
operator. Operators can be placed with the keyboard alone.

Integrated Strategies (Tools > Integrated Strategies, `/tools/rogue`) is a
guide to every theme released in the selected region: floors and node types,
operations with map, briefing and an emergency switch, searchable
collectibles with their versions per difficulty grade and links to the event
choices that name them, events with every choice and the scenes it leads to,
squads with their upgrades, difficulty grades with starting resources, and
endings with their story hints. The node type of an event is inferred from
its id and marked so, as is the cause of a boss swap that no collectible
explains; floors and odds of events are not in the data and are not shown.
Collectibles can be marked as held, which shows the boss operations they
change. The Mechanics tab has what only one theme has (foldartals, thoughts,
Tongbao, ...) with its vouchers, battle tools, challenges and monthly squads,
whose rewards lead to their items.

The Enemies tab estimates HP and ATK for a chosen grade and floor. The data
does not say how the growth per floor adds up, so a range between both
readings is shown. Where operations set numbers of their own, the list shows
the range over them, and the enemy's sheet has those of each operation.
Enemies that only operation files define are marked as variants, and
operations of one name are numbered. These numbers are before an operation's
rules, which strengthen the enemies of emergency operations and of some
others; opening the numbers of an operation applies them.

Stationary Security Service (`/tools/sss`): the running season with its
countdown, areas, EC Units and missions; every area with both versions of its
floors (danger level, drops, stage links), first-clear rewards, boss, cards
and medals; tactical equipment A/B per class; and the season history. The
data comes from the `tower` pack (`climb_tower_table`, `medal_table`,
`enemy_handbook_table`).

Outfits (Tools > Outfits, `/tools/skins`): every operator outfit of the
region by brand or by release, with search and filters (on sale, rerun,
dynamic art, own voice lines, brand, how to obtain). An outfit shows its
illustrator, release date, the sale periods left in the game data and the
game's own texts; its full illustration loads only when it is opened. The
same information is in the Outfits section of an operator's page.

Outfit planner (Tools > Outfit planner, `/tools/skin-planner`): which outfits
the store sells now, which are announced, and the month in which outfits and
reruns a server ahead already had are likely to come, always marked as an
estimate. Outfits on the buy list are counted against the Originite Prime in
the depot and a monthly income, and the first one it does not cover is named.
The game data contains no prices, so every price is the one you enter.

Headhunting planner (Tools > Headhunting planner, `/tools/gacha-planner`):
enter Orundum, permits and Originite Prime (an imported account fills in the
first and the last), choose the income that counts and set the pulls for each
open, announced or coming banner. It goes down the schedule and shows the
pulls you will have, what is left for the next banner and the exact chance of
at least one copy of each target. The pulls since the last six-star are
carried over the planned banners as a probability for every number. Pulls
really made can be recorded per banner and day, with the target that came:
they replace planned ones and come out of the holdings, until the current
number of that currency is entered. Costs and regular income come from the
game's tables; shops and events have no total there, so those fields start at
0.

The planner's own assumptions, also listed on its help sheet: income counts
by full days, full weeks and the first day of a month; free pulls are one a
day while a banner is open, of which only the days left count; on a banner
with one rate-up the next six-star after 150 pulls is the rate-up (can be
turned off); standard banners share one pity count and kernel banners
another, every other banner has its own; all planned pulls are made, even if
the target comes early; recorded pulls used free pulls and banner tickets
first, then permits, then Orundum, and those on the day of the last six-star
came before it; where a target came and nobody entered when, the count is an
estimate until the day or the number is entered; and unreleased banners open
on the 1st of a month estimated from the CN dates. Each region keeps up to 60
records.

Stories (Tools > Stories, `/tools/stories`): a reader for the game's story
archive of main chapters, events, short-story collections and operator
records, with a search over titles, episode codes and operators. The
Storylines tab follows the game's own reading order, which is no timeline of
the world. A set shows the official synopsis of each episode and links to its
event and its pictures. The reader shows a script as text with every branch
of a choice, loads pictures only after a tap and reopens where you left off
(the place in the last 200 sets is kept). Stories of a region ahead have a
tab of their own, also stand on the storylines, and are read from that
region's scripts; most of their new pictures are not available yet, which the
reader says once. The index is the `stories` pack; scripts and synopses are
fetched from the game data one at a time, and the last 60 scripts stay on the
device.

A set's "Characters" card shows who speaks in it, from the `story_cast` pack.
It is closed until tapped, because it reveals who appears, and shows the
twelve speakers with the most lines (the app's own number), the others in a
sheet. Lines are counted per name shown in the script, the spellings of one
name together; voices without a name or shown as `???` are left out. A
speaker gets a portrait and a link when an operator of the region has exactly
that name, so scenes under another name are missing.

Gallery (Tools > Gallery, `/tools/gallery`): the story illustrations of the
game's own gallery by story, with title, caption and episode. Captions and
pictures stay covered until tapped while "Hide spoilers" is on, the default.
A picture the game puts together from several images is shown as one, here,
in the reader and in the viewer. There are no thumbnails upstream, so a
picture is downloaded only after a tap, one at a time or all of a story; the
size named before that counts 1.3 MB per picture, a round figure of the app's
own.

Holographic Combat Matrix (`/tools/crisis`): the seasons of the mode with
their stages, contracts and medals. Seasons a region lacks are shown in CN's
text, with the unreleased badge unless the region's medals know the season.
Pick contracts under the game's rules and see the score, the limits on your
side, which enemies come and how many, and their stats. The game data does
not say how contracts combine, so the stats are an estimate: `(base + adds) x
factors x (1 + sum of parts)`. Effects on skills, talents, devices and your
own units are shown as text only.

A second tab (`/tools/crisis/history`) has the past seasons of the
Contingency Contract: names and dates, medals with their conditions, the
rating bands of the later seasons and every map the medals name, opened in
the stage view. The game data has no contract lists, contract scores or stage
names, so maps go by their number and show the enemies without any contract.
The data comes from the `crisis` and `crisis_history` packs.

Reclamation Algorithm (`/tools/ra`) has a guide per season behind one search
box each. Tales Within the Sand (`/tools/ra/sand`): items and where they come
from, dishes with a picker that names the result, constructs, nodes with map
and enemies, raids, the challenges with their dates, rules and rewards,
weather, encounters, slug races, what each class does in Logistics Support
per level, the tech tree, Strange Territory and prices. Relaunch Anchor
(`/tools/ra/anchor`): items, recipes, blueprints, buildings, shops with their
offers and the price modifier of each slot, animals, energy, scenarios and
Undeveloped Areas with maps, targets, rewards and enemies, Plans, missions
and the storyline; names come from the region's own tables, but most other
texts exist only in CN and TW, and the other regions show them in Chinese
with a notice. What is inferred is labelled. The data comes from the
`ra_sand` and `ra_anchor` packs.

Stronghold Protocol (`/tools/autochess`): a guide to the seasons the region's
tables hold and the coming one: dates, rules, simulations, Dispatch Center
levels, rewards and the season shop; Alliances with their conditions, steps
and numbers at a chosen stack count; operators in normal and Elite form with
their Stronghold Abilities, and the slots for Custom Operators; equipment and
arts with their upgrades and fusions; strategies; the training enemies by
type, the enemies of every round and the bosses with their HP in a chosen
simulation; and the maps. The deck builder keeps to the season's places on
the field and the bench and to the equipment slots of each operator, shows
which Alliances are active and what the next step lacks, and shares a deck as
a link or a code. Decks are not rated or recommended. The data comes from the
`autochess` pack.

What the tables of the mode leave open is the app's reading: what they call
the deck is the bench beside the field; two copies of an operator, or an
Elite one, count once for an Alliance, at the first threshold too; Harmony
adds one to every core Alliance with an operator on the field; an operator
has two equipment slots in the seasons without a number for it; training
enemies, and those that come with them, take the place of listed enemies; the
boss HP without a difficulty is that of the easiest simulations; and the
factor of a simulation multiplies the points of a run, not the enemies. Up to
30 decks are kept, all seasons together.

Medals (Tools > Medals, `/tools/medals`): every medal of the region with its
condition, by category and set, with a search over names, conditions, sets
and events. A medal shows the medals it requires, its advanced version, the
periods in the game data in which it can be earned, and links to its set,
event, operator record or contract season. Medals the game hides stay covered
until tapped. The data comes from the `medals` pack.

Shared parts for the tools: share codes that fit in a link or a chat message,
saving a card as a PNG, an operator picker with search, class, rarity and
"owned only" filters, and a full-window image gallery with zoom from 10% to
400%. Full-size illustrations, story images and map previews are downloaded
only when they are opened and share 256 MiB on disk, the oldest going first.

## Web build

`lib/app/providers.dart` picks its implementations from
`platform_providers_io.dart` (Windows, Android) or `platform_providers_web.dart`
through a conditional import, so no `dart:io` code is reachable on the web:

| | Native | Web |
| --- | --- | --- |
| User data | `user_data.json` file (+ Tauri import) | same JSON in `localStorage` |
| Region data | files under the cache dir, published snapshot then raw fallback | in memory, published snapshot of the same site (`data/` next to the app) only |
| Data packs | files under the cache dir | in memory, the most recently used 32 MiB |
| Images | file cache | bytes fetched from the image URLs, the most recently used 32 MiB kept in memory |
| Logs | `app.log`, export / open folder | browser console |
| Export / import | save / open dialogs | download / browser file picker |

Routes use hash URLs (`/ArknightsNexus/#/operators/<id>`), so a reload never
hits a missing path on Pages; `site/404.html` forwards path-style links
(`/ArknightsNexus/operators/<id>`) to the hash form. Text renders with the
fonts CanvasKit fetches from `fonts.gstatic.com` (no bundled font).

```sh
flutter build web --release --base-href /ArknightsNexus/ --no-web-resources-cdn --pwa-strategy=none
```

## Compatibility with the earlier Tauri app

- Android uses the same application id (`com.nexus.arknights`), so a build
  signed with the same key updates the earlier app in place.
- On first launch, an existing Tauri `user/user_data.json` (schema 3) is
  imported once (Windows: `%APPDATA%\com.nexus.arknights`, Android: app data
  dir).
- Cached region snapshots carry a schema version; a mismatch triggers a full
  re-sync.
- Plan costs include module upgrade costs (the earlier app left them out).

## Disclaimer

ArknightsNexus is an unofficial fan-made project and is not affiliated with, endorsed by, or sponsored by Hypergryph Network Technology Co., Ltd., Studio Montagne, Yostar, or any other official rights holder.

Arknights and all related names, logos, characters, artwork, text, audio, and in-game assets are the property of their respective rights holders.

Any third-party copyrighted material present in this repository remains the property of its respective owner. If you are a rights holder and would like any material to be modified or removed, please open an issue or contact the project maintainer, and it will be addressed promptly.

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
`.github/workflows/release.yml`.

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
   `data/v{schemaVersion}/{region}/snapshot.json` (schema 10: about 22 MB of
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
repository when its page opens, on every platform, and keeps the last few
for the session. `StageService.levelDetail` does the same for any other
upstream level file (a mode's operation, a contract map, a paradox
simulation) and shares that cache. The upstream repository lacks the level
files of some older events and of the Story Mode stages; those pages show no
map. `dart run tool/fetch_gamedata.dart` downloads every region's tables and
level files (about 300 MB per region) for
`flutter test --tags full-data --run-skipped test/full_data`, which
normalizes every stage and checks the whole snapshot of each downloaded
region.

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
tool keyed by the tool's id, and `prefs` (whether unreleased content is
listed, and the Penguin Statistics server, which follows the region until one
is chosen). All of it travels with export and import. A tool document may
take 32 KiB and all of them together 256 KiB, counted on the indented UTF-8
text; an import may be 2 MiB, both as a file and as the app stores it.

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
`recruitLookupPath`, `farmItemPath`) and only while the tool is available.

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

# Reverse engineering torlink → Torlink Mobile

Upstream: https://github.com/baairon/torlink — `torlnk` v1.12.0, TypeScript, Node ≥ 22,
Ink (React) TUI, WebTorrent engine, MIT © 2026 bairon.dev. ~17k LOC incl. tests.
This document is what was extracted from the repo and how each piece maps to Flutter/Dart.

## 1. What the app actually is

Not a scraper for one site — a **fan-out search aggregator + download queue**:

1. A query goes to every registered `Source` concurrently (`ui/hooks/useConcurrentSearch.ts`).
   Results stream in per-source; a dead source is reported, never fatal.
2. Rows are merged by infohash (`ui/dedupe.ts`), sorted healthiest-first (`ui/sort.ts` defaultOrder).
3. Picking a row hands its magnet (or its `.torrent` link) to a WebTorrent-backed queue
   (`download/queue.ts`, 969 LOC) with persistence, resume, playlist generation and seeding.
4. Headless modes (`search` JSON, `seed`, `watch`, `serve`, `files`, `attach`) are CLI/server
   features — out of scope for the mobile port except `search`, whose JSON shape is the
   same `TorrentResult` model used here.

## 2. The core model (sources/types.ts → models/torrent_result.dart)

```ts
interface TorrentResult { infoHash, name, sizeBytes, seeders, leechers,
  numFiles?, source, magnet, added?, healthKnown?, link? }
interface Source { id, label, groups?, homepage, reportsHealth, search(query) }
```

`reportsHealth` matters: FitGirl (WordPress RSS) and SubsPlease report `seeders: 0` meaning
*unknown*, so an alive-only filter must never drop their rows. Preserved in the port
(`sourceReportsHealth` in `sources/registry.dart`, Settings → Alive only).
`link` (a row's own .torrent URL, which can carry a user key) is carried in the model and
never displayed — same rule as upstream.

## 3. Source-by-source port

| Upstream file | Endpoint / method | Dart file | Notes carried over |
| --- | --- | --- | --- |
| `yts.ts` | `yts.mx/.am/.rs /api/v2/list_movies.json`, limit 50, empty q = `sort_by=date_added` | `sources/yts.dart` | Host failover in order; one row per torrent in a movie, name suffixed `[quality type]` |
| `piratebay.ts` | `apibay.org/q.php`, top100 precompiled JSON for browse | `sources/piratebay.dart` | Category filter Movies {201,202,207,209}, TV {205,208}; zero-hash + `id:"0"` sentinel dropped; sentinel triggers one retry on the `cat=0` URL form (apibay cache quirk) |
| `eztv.ts` | `eztvx.to/api/get-torrents` | `sources/eztv.dart` | The API ignores text queries, so: index 10 recent pages (~1000 rows, 5-min cache), match tokens, resolve ≤2 shows to `imdb_id`, fetch their catalogues, dedupe, sort by seeders, cap 100. Page size 100 (above it the API silently returns 30) |
| `nyaa.ts` | `nyaa.si/?page=rss&c=0_0&f=0` | `sources/rss_sources.dart` | RSS + `nyaa:` namespace fields (infoHash, seeders, size string → bytes) |
| `subsplease.ts` | `subsplease.org/api/?f=search/latest&tz=UTC` | `sources/api_sources.dart` | Resolution preference 1080 > 720 > 480; size from the magnet's `xl=` param; `reportsHealth: false` |
| `bittorrented.ts` | `bittorrented.com/api/search/torrents?type=video&sortBy=seeders` | `sources/api_sources.dart` | Min query 3 chars (API rejects shorter; empty browse returns nothing, by design); rows without a valid 40-hex hash dropped; feeds Movies + TV only |
| `fitgirl.ts` + `rss.ts` | `fitgirl-repacks.site` WordPress RSS | `sources/rss_sources.dart` | `?s=<q>&feed=rss2&orderby=relevance`, 3 pages deep, magnet extracted from item HTML, dedupe by hash |
| `feed.ts` + `config/indexers.ts` | user URL template `{query}` → RSS/Atom | `CustomFeedSource` in `rss_sources.dart` | Simplified shape-reader: first magnet in an item, else a 40-hex hash field; seeders/leechers/size by field name. Settings UI replaces hand-editing `config.json` |
| `magnet.ts` | — | `sources/magnet.dart` | Ported 1:1 and unit-tested: 11 default trackers (UDP + HTTP(S) fallbacks), `buildMagnet` (extra trackers win on dupes), base32→hex infohash normalisation, anchored `isInfoHash` (a search query is never a hash), `mergeMagnetTrackers` (appends only missing `tr=` params, preserves the primary magnet byte-for-byte otherwise) |
| `torrentFile.ts` | — | `sources/torrent_file.dart` | Bencode reader: infohash = SHA-1 of the raw `info` dict bytes, name/size/file-count, BEP 27 private flag |
| `ui/dedupe.ts` | — | `services/search_service.dart` | Healthiest duplicate wins; losers donate trackers, `numFiles`, `added`, `link` |
| `ui/sort.ts` | — | `services/search_service.dart` + UI sort menu | Default = seeders desc, then newest. UI adds size/newest sorts |
| `ui/theme.ts` | — | `theme.dart` + `registry.dart` | Palette: accent `#a78bfa`, text `#e9e4f5`, good `#86d6a2`, warn `#f0c560`, bad `#ee7d92`, bright `#d8b4fe`; per-source tags FG/YTS/EZTV/NYAA/SUB/TPB/BT with their colours |
| `download/*` | WebTorrent queue | `services/download_queue.dart` | See §4 |
| `config/config.ts` | `downloadDir`, `trackers`, `corners` | `services/settings_store.dart` | SharedPreferences instead of `config.json`; `corners` has no TUI meaning on mobile and is dropped |

## 4. The download engine — the one real gap, and the chosen answer

Upstream's engine is WebTorrent (DHT + trackers + WebRTC peers) on Node.
In Dart/Flutter there is **no maintained equivalent**: pub.dev torrent packages are
abandoned or download-only experiments, and shipping one would mean fake reliability.
Three options were weighed:

1. **Pretend** — simulate progress in-app. Rejected outright: dishonest UI.
2. **Native libtorrent via FFI / platform channel** — the "real" long-term answer
   (Android: libtorrent4j exists), but a multi-week native project on its own, and
   Play Store policy restricts torrent clients.
3. **Magnet-intent handoff (chosen)** — `url_launcher` fires `magnet:` to the user's
   installed client (Flud, LibreTorrent, BiglyBT…). This is the standard Android
   pattern, keeps transfers real, and the port keeps everything *around* the transfer
   faithfully: queue model (`queued/downloading/paused/completed/failed`, ported from
   `download/types.ts`), persistence + restart resume (re-handing the magnet),
   history/completed → Seeding tab, copy/share magnet everywhere.

The seam is `DownloadQueue.handToClient()` — swap that one method for an FFI engine
and the rest of the app does not change. Known limitation, stated in the app itself:
progress/speed/peers come from the external client, so Torlink Mobile shows status,
not live transfer numbers, and "Mark downloaded" moves an item to Seeding manually.

## 5. UI translation (Ink TUI → Material 3)

Terminal idioms mapped, not copied: tab bar → `NavigationBar` (Search / Downloads /
Seeding / Settings); search box → Material 3 `SearchBar`; category tabs → `FilterChip`s;
`s` sort key → sort popup menu; `d` download key → download buttons + detail sheet;
`?` help overlay → help dialog with the same content structure; per-source failure
notices → status chips under the search bar; splash/logo → wordmark in the app bar.
Dark-only theme, matching the TUI's dark violet look.

Not ported (terminal/server-only): headless `seed` / `watch` / `serve` / `files` /
`attach` daemons, `--interface` VPN binding, `playlist.m3u` generation (the external
client/folder owns files on mobile), self-update checker, custom trackers UI beyond
storage (trackers are already baked into built magnets, as upstream).

## 6. Verification

- Every source file was read from the upstream repo at v1.12.0 and ported from the
  code, not the README; endpoint quirks above are from code comments in upstream.
- `test/magnet_test.dart` ports the key assertions of `magnet.test.ts` / `dedupe.test.ts`
  / `format.test.ts` — run `flutter test`.
- This VM has no Flutter SDK, so the Dart was **not compiled here**; first step on a
  dev machine is `./bootstrap.sh && flutter analyze && flutter test`.
- Live source endpoints change often (mirrors rotate); if a source shows offline in
  the status chips, that's the app reporting it exactly as upstream does.

## 7. v2 additions (MAINALI -ROLL, 1.13.0)

- **Direct Stream** (`ui/stream_screen.dart`, `services/stream_service.dart`): a Stream
  button on every video result. The magnet goes to the client with `stream_cache/<hash>`
  as its folder; the service polls that folder (and `downloads/`) every 2 s and reports
  the *real* buffered bytes. Torrent streaming is playing a growing file — so playback
  unlocks at ~8 MB buffered. Games (FitGirl) get no Stream button: they aren't video.
- **VLC rule** (`services/player_launcher.dart`): VLC (`org.videolan.vlc`) installed →
  playback opens in VLC automatically (setting: Auto-open VLC). Not installed → a dialog
  asks, then the system "Play with…" chooser opens. Detection is a real package check,
  not a guess.
- **Streaming cache settings**: forward (default **256 MB**) and back (default **124 MB**)
  sliders in Settings → Streaming cache, persisted, with Reset defaults and Clear cache.
  `CacheManager.enforceLimit` really enforces forward+back as the cap on `stream_cache/`,
  pruning oldest files first. (With the delegated engine these bound the on-disk stream
  folder; a future native engine reads the same two values as its buffer window.)
- **One data folder**: everything defaults to `mainali_roll/` on shared storage
  (`downloads/`, `stream_cache/`, `cache/`), changeable in Settings → Storage
  (`services/storage_service.dart`).
- **Async / memory**: search uses a generation guard (stale searches are dropped, not
  rendered), one rebuild per source (not per row), a 300-row cap, and lazy
  `ListView.builder` everywhere — off-screen rows are never built.
- **Skeletons**: `ui/skeletons.dart`, one shared animation controller for the whole list.
- **Dark / Light / System** appearance toggle in Settings, Material 3 themes for both.
- **Icon**: Nothing-style dot-matrix — a dot-grid "M" with a single red accent dot,
  generated at 1024² (`assets/icon/`), expanded to all sizes by flutter_launcher_icons
  during bootstrap. Adaptive-icon foreground included for launchers that support it.

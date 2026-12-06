# MAINALI -ROLL

(formerly Torlink Mobile — a Flutter port of torlink)

Curated torrent search, straight from your phone — a **Flutter + Material 3** port of
[torlink](https://github.com/baairon/torlink) (`npx torlnk`), the zero-setup terminal torrent finder by bairon (MIT).

One search checks every curated source at once. Results stream in as each source answers,
tagged with size, seeders and leechers. Pick one and it goes to your torrent client.
No central server — the app talks to the sources and the torrent network only.

## Run it

```sh
./bootstrap.sh     # one-time: generates android/ + ios/ shells, fetches packages
flutter run        # on a connected phone / emulator
# or
flutter build apk --release
```

**v1.13.0:** Direct Stream button (plays in VLC automatically when VLC is installed, otherwise asks you to pick a player), streaming-cache controls (forward 256 MB / back 124 MB by default), all data under a `mainali_roll` folder on local storage (changeable), loading skeletons, lazy/async lists to save memory, a Dark/Light/System toggle, and a Nothing-style dot-matrix app icon.

Requires Flutter ≥ 3.22 / Dart ≥ 3.4. Install a torrent client too (Flud, LibreTorrent, …) —
see "Downloads, honestly" below.

## What you get

| Screen | What it does |
| --- | --- |
| **Search** | SearchBar + category chips (All / Games / Movies / TV / Anime), sort (relevance, seeders, size, newest), per-source status chips (offline sources never sink a search), result cards with source tag, size, ↑seeders / ↓leechers, age. Empty search = browse the curated library. |
| **Detail sheet** | Full name, size, swarm, file count, infohash · Copy magnet · Share · Download |
| **Downloads** | The queue: pause / resume / mark downloaded / copy magnet / remove. Survives restarts. |
| **Seeding** | Finished items, kept seeding in your client — the upstream app's "always your call" tab. |
| **Settings** | Download-folder label, Alive-only filter, custom indexers (`{query}` RSS feeds, like `config.json`), About |

Paste a **magnet link** or a **bare infohash** into the search box and it opens the
download sheet directly — same trick as the terminal app. The file button in the
app bar opens a **.torrent file** (infohash is computed locally, SHA-1 of the info dict).

## Sources — identical to upstream

| Category | Sources |
| --- | --- |
| Games | FitGirl (only — the one category that can run code, so it stays with the trusted repacker) |
| Movies | YTS, The Pirate Bay, BitTorrented |
| TV | EZTV, The Pirate Bay, BitTorrented |
| Anime | Nyaa, SubsPlease |

Plus your own indexers: Settings → Custom indexers, any RSS/Atom search URL with `{query}`.

## Downloads, honestly

Upstream downloads with WebTorrent on Node. **There is no mature WebTorrent equivalent
in Dart**, so this port does what every Android search app does: tapping Download fires
the `magnet:` intent to your installed torrent client, which does the actual transfer,
and Torlink Mobile keeps the queue, state and history. It never fakes progress bars,
speeds or peer counts. The queue/engine seam (`lib/services/download_queue.dart`) is
exactly where a native engine (e.g. libtorrent via FFI) would slot in later — see
`REVERSE_ENGINEERING.md` §4.

## Layout

```
lib/
  main.dart                  Material 3 UI: Search / Downloads / Seeding / Settings
  theme.dart                 upstream's violet palette (#a78bfa …) as a Material 3 theme
  models/                    TorrentResult, DownloadItem
  sources/                   one file per upstream source + magnet, registry, .torrent parser
  services/                  concurrent search fan-out + dedupe, download queue, settings
  util/format.dart           sizes, ages, ETA
test/magnet_test.dart        magnet / dedupe / format unit tests (flutter test)
```

Full source-by-source mapping, endpoint notes and design decisions: **REVERSE_ENGINEERING.md**.

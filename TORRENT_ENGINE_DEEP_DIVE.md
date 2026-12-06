# How torrents work without a tracker, and how Torlink Mobile could download in-app

A plain-language follow-up to the magnet explainer, written for Jeeban.
It answers the two questions the main chat offered next: how DHT works
without any tracker, and how we would build a real in-app engine
(libtorrent via FFI) so no external client is needed.

Status: explanation + plan only. Nothing here is built yet, and the app
today still hands magnets to an installed client (see
REVERSE_ENGINEERING.md section 4). That handoff is the honest current
behaviour; this file is the roadmap for replacing it.

## Part A — DHT: finding peers with no tracker at all

### The one-sentence version

DHT is a phone book that no one owns: every torrent user keeps a small
piece of it, and together they can answer "who has this infohash?" even
when every tracker server is down.

### Why trackers are not enough on their own

A tracker is one server that keeps a list: "infohash X is shared by
these IP addresses." If that server goes offline, is blocked, or was
never in the magnet's `tr=` list, the client gets no peers from it.
Upstream torlink (WebTorrent on Node) and every real client therefore
also use DHT as a second way to find peers. Our magnet builder already
adds 11 trackers, but DHT is the fallback that makes a magnet work
with zero trackers at all.

### How DHT works, step by step

DHT here means the BitTorrent Mainline DHT, built on an idea called
Kademlia. The pieces:

1. **Everyone gets an ID.** When your client starts, it picks a random
   160-bit number as its own node ID. An infohash is also a 160-bit
   number (the SHA-1 fingerprint from the magnet). Same size, so IDs
   and infohashes live in the same "space" and can be compared.
2. **Closeness is just XOR.** Two numbers are "close" if their XOR is
   small. That is the only distance DHT uses. The nodes closest to a
   given infohash are the ones responsible for remembering who shares it.
3. **You only remember your neighbours.** No node holds the whole phone
   book. Each node keeps a routing table of a few hundred other nodes,
   grouped into buckets by how close they are to it. That is small
   enough for a phone.
4. **Joining: bootstrap nodes.** A fresh client knows a few hard-coded
   bootstrap nodes (for example router.bittorrent.com). It asks one,
   "who is near my ID?" and that answer fills its first buckets. After
   that it learns more nodes from every reply it gets.
5. **Finding peers for one torrent.** Your client asks the nodes closest
   to the infohash it knows: "get_peers for this hash." Each node either
   returns a list of peer IPs, or points to nodes even closer to the
   hash. The client asks those, and so on. Each hop gets closer, so it
   usually takes only a handful of steps.
6. **Announcing yourself.** Once you have the torrent (or want it), you
   send "announce_peer" to the closest nodes: "I am at this IP/port and
   I have/want this hash." Those nodes store your address for about
   30 minutes, and hand it to the next person who asks. You re-announce
   regularly so you do not expire.
7. **Metadata still comes from peers.** DHT only finds *people*. The
   file list and piece hashes still come from a peer over BEP 9, exactly
   as in the magnet explainer. DHT never holds file data.

### What DHT cannot do

- It cannot help if nobody is sharing the torrent at all (0 seeders is
  still dead, tracker or no tracker).
- The first lookup on a fresh client is slow (seconds), because the
  routing table starts almost empty.
- Your IP is still visible to the peers DHT introduces you to. A VPN
  on the *client* is what hides it, not DHT.

## Part B — Building a real in-app engine: libtorrent via FFI

### The goal, stated honestly

Today Torlink Mobile fires the magnet to Flud / LibreTorrent and shows
status, not live progress. A real in-app engine would let the app
itself download, show real speed / peers / progress, and keep seeding
— with no external client installed. The cost is real: this is a
multi-week native project on its own, not an afternoon change, and
Play Store policy restricts torrent clients, so it would likely be
distributed as a direct APK (like torlink itself, which is a terminal
tool, not a store app).

### Why libtorrent, and why not Dart

There is no maintained Dart torrent engine (REVERSE_ENGINEERING.md
section 4). The proven engine is libtorrent, the C++ library behind
qBittorrent and many Android clients. On Android the usual route is
libtorrent4j, a Java wrapper around libtorrent. In Flutter there are
two ways to reach it:

- **Platform channel (simpler first step):** a small Kotlin layer in
  `android/` talks to libtorrent4j; Dart sends it "add this magnet"
  and receives progress events back. Less new machinery, more Kotlin.
- **FFI (closer to the metal):** Dart calls the compiled libtorrent
  C++ library directly through `dart:ffi`. More control, but you own
  the native build for every CPU type (arm64-v8a, armeabi-v7a, x86_64)
  and the memory handling yourself.

Recommendation: start with the platform-channel + libtorrent4j route,
because the session/alert model below maps to it directly and the
native build is a published artifact, not a from-scratch compile.

### What would actually change in our code

The seam is already there on purpose. Everything else stays the same.

1. **`lib/services/download_queue.dart` — `handToClient()` is the swap
   point.** Today it fires the magnet intent. With an engine, it
   becomes `startInAppDownload(item)`: hand the magnet to the native
   session and return immediately. `add()`, `pause()`, `resume()`,
   `markCompleted()`, persistence and the queue model do not change.
2. **`lib/models/download_item.dart` — progress becomes real.** The
   fields already exist (`progress`, `downloadedBytes`); today they are
   only set by hand ("Mark downloaded"). With an engine they are fed
   by native alerts, several times a second.
3. **A new native layer.** `android/` gains: a libtorrent session
   (one per app run), an `add_torrent` call per magnet, an alert loop
   that turns libtorrent alerts (state, download rate, peers, piece
   completion) into events for Dart, and a foreground service so
   Android does not kill the download in the background (the permanent
   notification Flud shows today would become ours).
4. **Storage.** Downloads go to the folder the user picked in Settings,
   using scoped-storage access. Resume data is saved per torrent so a
   killed app can pick up where it left off instead of re-fetching
   metadata.
5. **Settings additions.** A toggle for "download inside Torlink" vs
   "hand to external client", plus the existing download-folder setting.
   Keep the external-client path as a fallback — it is already tested
   behaviour.

### The build order (smallest honest steps)

1. Spike: a bare Android app that starts a libtorrent session and
   downloads one well-seeded public torrent (for example a Linux ISO)
   to completion. If the spike fails, stop — do not touch Torlink.
2. Wire the spike into `handToClient()` behind the Settings toggle,
   with the external client still the default.
3. Progress, pause/resume, and restart-resume from saved resume data.
4. Seeding tab driven by real session state instead of manual marking.
5. Only then: think about release packaging (direct APK, not Play).

### What stays true no matter what

- Magnet = identity + introductions; DHT/trackers = finding people;
  pieces + SHA-1 = the safe transfer. An in-app engine changes *who*
  runs that transfer, not how the protocol works.
- No engine can download a torrent with 0 seeders.
- The search side (all 8 sources, dedupe, sorting) does not change at
  all — it already produces finished magnets.

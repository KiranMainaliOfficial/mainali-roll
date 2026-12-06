import 'dart:async';
import 'dart:typed_data';
import 'package:b_encode_decode/b_encode_decode.dart';
import 'package:dtorrent_task_v2/dtorrent_task_v2.dart';
import '../sources/magnet.dart';

/// One engine status update, in OUR terms — the queue maps this onto a
/// DownloadItem. All numbers are measured by the engine or derived from its
/// progress counter; nothing is estimated or faked.
class EngineUpdate {
  final double progress; final int downloadedBytes, totalBytes, peers; final double speedBps; final bool finished; final String? error;
  const EngineUpdate({this.progress=0, this.downloadedBytes=0, this.totalBytes=0, this.peers=0, this.speedBps=0, this.finished=false, this.error});
}

/// In-app torrent engine — dtorrent_task_v2, a pure-Dart BitTorrent client
/// (trackers + DHT + PEX + uTP, BEP 9 metadata exchange).
///
/// History: v1.14 first tried libtorrent_flutter (native libtorrent), but its
/// prebuilt binaries 404 and its source build misses OpenSSL headers, so it
/// cannot build on a fresh machine. This engine needs no native code at all.
/// It is younger than libtorrent — expect honest, somewhat slower transfers —
/// but every number it reports is real.
class TorrentEngine {
  void Function(int engineId, EngineUpdate u)? onUpdate;
  final Map<int, _Session> _sessions = {};
  int _nextId = 1;

  Future<bool> ensureReady() async => true; // pure Dart: nothing to initialise

  Future<int> addMagnet(String magnet, String savePath) async {
    final id = _nextId++;
    final parsed = parseMagnet(magnet);
    final s = _Session(id, savePath, magnetTrackers: trackersOf(magnet) ?? [], magnet: magnet);
    _sessions[id] = s;
    if (parsed == null) { _emit(id, const EngineUpdate(error: 'Invalid magnet link')); return id; }
    s.infoHash = parsed.infoHash;
    _runMetadataPhase(s);
    return id;
  }

  Future<int> addTorrentFile(String filePath, String savePath) async {
    final id = _nextId++;
    final s = _Session(id, savePath);
    _sessions[id] = s;
    try {
      final model = await TorrentModel.parse(filePath);
      s.infoHash = model.infoHash;
      await _startTask(s, model);
    } catch (e) { _emit(id, EngineUpdate(error: 'Could not read .torrent: $e')); }
    return id;
  }

  void pause(int engineId) { final s = _sessions[engineId]; if (s == null) return; s.paused = true; s.task?.pause(); }
  void resume(int engineId) {
    final s = _sessions[engineId]; if (s == null) return; s.paused = false;
    if (s.task != null) { s.task!.resume(); }
    else if (!s.metadataRunning && s.infoHash != null) { _runMetadataPhase(s); } // metadata was stopped by pause/remove cycle
  }
  void remove(int engineId) { final s = _sessions.remove(engineId); s?.dispose(); }

  void _emit(int id, EngineUpdate u) => onUpdate?.call(id, u);

  // ---- magnet: fetch the metadata (BEP 9) before a task can exist ----
  void _runMetadataPhase(_Session s) {
    s.metadataRunning = true;
    // fromMagnet wires the magnet's own trackers INTO the downloader (its
    // internal tracker client + DHT do the peer search). The bare constructor
    // left it with no trackers at all - that was the 0-peers bug.
    final meta = s.magnet != null ? MetadataDownloader.fromMagnet(s.magnet!) : MetadataDownloader(s.infoHash!);
    s.meta = meta;
    final tracker = TorrentAnnounceTracker(meta);
    s.tracker = tracker;
    tracker.createListener().on<AnnouncePeerEventEvent>((event) {
      final pe = event.event; if (pe == null) return;
      for (final addr in pe.peers) { meta.addNewPeerAddress(addr, PeerSource.tracker); }
    });
    final hashBytes = _hexToBytes(s.infoHash!);
    for (final t in s.magnetTrackers) { final u = Uri.tryParse(t); if (u != null) tracker.runTracker(u, hashBytes); }
    findPublicTrackers().listen((urls) { if (!s.disposed) { for (final u in urls) { tracker.runTracker(u, hashBytes); } } });
    meta.createListener()
      ..on<MetaDataDownloadProgress>((e) { if (!s.disposed) _emit(s.id, EngineUpdate(progress: 0, peers: 0)); })
      ..on<MetaDataDownloadComplete>((e) async {
        s.metadataRunning = false;
        tracker.stop(true);
        if (s.disposed) return;
        try {
          final decoded = decode(Uint8List.fromList(e.data));
          final model = TorrentParser.parseFromMap(<String, dynamic>{'info': decoded});
          await _startTask(s, model);
        } catch (err) { _emit(s.id, EngineUpdate(error: 'Metadata error: $err')); }
      });
    meta.startDownload();
    // Dead torrents never answer: fail honestly instead of spinning forever.
    s.metaTimer = Timer(const Duration(seconds: 150), () {
      if (!s.disposed && s.task == null && !s.paused) { s.metadataRunning = false; _emit(s.id, const EngineUpdate(error: 'No peers found — this torrent looks dead')); }
    });
  }

  // ---- shared: run a TorrentTask and poll its real counters ----
  Future<void> _startTask(_Session s, TorrentModel model) async {
    if (s.disposed) return;
    final task = TorrentTask.newTask(model, s.savePath);
    s.task = task; s.totalBytes = model.totalSize;
    task.createListener()
      ..on<TaskCompleted>((e) { _emit(s.id, EngineUpdate(progress: 1, downloadedBytes: s.totalBytes, totalBytes: s.totalBytes, finished: true)); });
    await task.start();
    for (final u in model.announces) { task.startAnnounceUrl(u, model.infoHashBuffer); }
    for (final t in s.magnetTrackers) { final u = Uri.tryParse(t); if (u != null) task.startAnnounceUrl(u, model.infoHashBuffer); }
    for (final n in model.nodes) { task.addDHTNode(n); }
    findPublicTrackers().listen((urls) { if (!s.disposed) { for (final u in urls) { task.startAnnounceUrl(u, model.infoHashBuffer); } } });
    if (s.paused) task.pause();
    var lastBytes = 0; var lastMs = DateTime.now().millisecondsSinceEpoch;
    s.poll = Timer.periodic(const Duration(seconds: 1), (_) {
      if (s.disposed) return;
      final total = s.totalBytes; final done = (task.progress * total).round();
      final now = DateTime.now().millisecondsSinceEpoch;
      final dt = (now - lastMs) / 1000.0;
      final speed = dt > 0 ? (done - lastBytes) / dt : 0.0;
      lastBytes = done; lastMs = now;
      _emit(s.id, EngineUpdate(progress: task.progress, downloadedBytes: done, totalBytes: total, peers: task.connectedPeersNumber, speedBps: speed < 0 ? 0 : speed, finished: task.progress >= 1));
    });
  }

  static Uint8List _hexToBytes(String hex) {
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) { out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16); }
    return out;
  }
}

class _Session {
  final int id; final String savePath; final List<String> magnetTrackers; final String? magnet;
  String? infoHash; TorrentTask? task; MetadataDownloader? meta; TorrentAnnounceTracker? tracker;
  Timer? poll; Timer? metaTimer; bool paused = false; bool disposed = false; bool metadataRunning = false; int totalBytes = 0;
  _Session(this.id, this.savePath, {this.magnetTrackers = const [], this.magnet});
  void dispose() { disposed = true; poll?.cancel(); metaTimer?.cancel(); try { task?.stop(); } catch (_) {} try { meta?.stop(); } catch (_) {} }
}

final torrentEngine = TorrentEngine();

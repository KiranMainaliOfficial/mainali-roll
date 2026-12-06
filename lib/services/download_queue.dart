import 'package:flutter/foundation.dart'; import 'package:shared_preferences/shared_preferences.dart'; import 'package:url_launcher/url_launcher.dart';
import '../models/download_item.dart'; import '../models/torrent_result.dart';
/// Queue + persistence — a port of download/queue.ts + persist.ts + history.ts semantics.
///
/// HONEST ENGINE NOTE (see REVERSE_ENGINEERING.md §4): Dart/Flutter has no mature
/// WebTorrent equivalent. Upstream's engine is WebTorrent on Node. On mobile this
/// queue therefore *delegates the actual transfer* to the user's installed torrent
/// client by firing the magnet intent — the same handoff every Android torrent
/// search app uses — and tracks queue / pause / completed state here, exactly as
/// upstream's queue does. It never fakes progress, speeds or peer counts.
class DownloadQueue extends ChangeNotifier {
  final List<DownloadItem> items=[]; static const _key='torlink.queue.v1';
  Future<void> load() async { final p=await SharedPreferences.getInstance(); items..clear()..addAll(DownloadItem.decodeList(p.getString(_key)??'[]')); notifyListeners(); }
  Future<void> _save() async { final p=await SharedPreferences.getInstance(); await p.setString(_key, DownloadItem.encodeList(items)); }
  bool contains(String infoHash)=>items.any((i)=>i.id==infoHash);
  Future<DownloadItem> add(TorrentResult r, {required String dir, bool openInClient=true}) async {
    final dup=items.where((i)=>i.id==r.infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:r.infoHash,name:r.name,magnet:r.magnet,dir:dir,source:r.source,totalBytes:r.sizeBytes,status:DownloadStatus.downloading);
    items.insert(0,item); await _save(); notifyListeners();
    if(openInClient) await handToClient(item);
    return item;
  }
  Future<DownloadItem> addMagnet(String magnet, String name, String infoHash, {required String dir}) async {
    final item=DownloadItem(id:infoHash,name:name,magnet:magnet,dir:dir,status:DownloadStatus.downloading); items.insert(0,item); await _save(); notifyListeners(); await handToClient(item); return item;
  }
  /// Fire the magnet: intent — Android hands it to Flud / LibreTorrent / etc.
  Future<bool> handToClient(DownloadItem item) async {
    final uri=Uri.parse(item.magnet); if(await canLaunchUrl(uri)){ await launchUrl(uri, mode:LaunchMode.externalApplication); return true; }
    item.status=DownloadStatus.queued; item.error='No torrent client installed — install Flud or LibreTorrent, then tap Resume'; await _save(); notifyListeners(); return false;
  }
  Future<void> pause(DownloadItem i) async { i.status=DownloadStatus.paused; await _save(); notifyListeners(); }
  Future<void> resume(DownloadItem i) async { i.status=DownloadStatus.downloading; i.error=null; await _save(); notifyListeners(); await handToClient(i); }
  Future<void> markCompleted(DownloadItem i) async { i.status=DownloadStatus.completed; i.progress=1; i.downloadedBytes=i.totalBytes; await _save(); notifyListeners(); }
  Future<void> remove(DownloadItem i) async { items.remove(i); await _save(); notifyListeners(); }
  List<DownloadItem> get active => items.where((i)=>i.status==DownloadStatus.downloading||i.status==DownloadStatus.queued||i.status==DownloadStatus.paused||i.status==DownloadStatus.failed).toList();
  List<DownloadItem> get completed => items.where((i)=>i.status==DownloadStatus.completed).toList();
}

import 'dart:async'; import 'dart:io';
import 'package:flutter/foundation.dart'; import 'package:shared_preferences/shared_preferences.dart'; import 'package:url_launcher/url_launcher.dart';
import '../models/download_item.dart'; import '../models/torrent_result.dart';
import 'storage_service.dart';
/// Queue + persistence — a port of download/queue.ts + persist.ts + history.ts semantics.
///
/// HYBRID ENGINE (v1.15, chosen by Jeeban 2026-12-06): a proven external
/// client (LibreTorrent) performs the actual transfer — that path worked on
/// his phone when the pure-Dart engine's peer protocol did not. This queue:
///   1. hands the magnet to the client (Android intent),
///   2. WATCHES mainali_roll/downloads and measures the torrent's real bytes
///      on disk, so the Downloads tab shows a real, filesystem-measured
///      progress bar / speed (delta of bytes over time),
///   3. persists items across restarts.
/// Android does not let one app pause another, so pause/resume live in the
/// client; the tile's button re-opens the torrent there.
class DownloadQueue extends ChangeNotifier {
  final List<DownloadItem> items=[]; static const _key='torlink.queue.v1';
  int _lastSaveMs=0; Timer? _watcher;
  final Map<String,int> _lastBytes={}; final Map<String,int> _lastMs={};
  Future<void> load() async { final p=await SharedPreferences.getInstance(); items..clear()..addAll(DownloadItem.decodeList(p.getString(_key)??'[]')); notifyListeners(); _ensureWatcher(); }
  Future<void> _save() async { final p=await SharedPreferences.getInstance(); await p.setString(_key, DownloadItem.encodeList(items)); }
  Future<void> _saveThrottled() async { final now=DateTime.now().millisecondsSinceEpoch; if(now-_lastSaveMs>4000){ _lastSaveMs=now; await _save(); } }
  bool contains(String infoHash)=>items.any((i)=>i.id==infoHash);
  Future<DownloadItem> add(TorrentResult r, {required String dir, bool openInClient=true}) async {
    final dup=items.where((i)=>i.id==r.infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:r.infoHash,name:r.name,magnet:r.magnet,dir:dir,source:r.source,totalBytes:r.sizeBytes,status:DownloadStatus.downloading);
    items.insert(0,item); await _save(); notifyListeners(); _ensureWatcher();
    if(openInClient) await handToClient(item);
    return item;
  }
  Future<DownloadItem> addMagnet(String magnet, String name, String infoHash, {required String dir}) async {
    final dup=items.where((i)=>i.id==infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:infoHash,name:name,magnet:magnet,dir:dir,status:DownloadStatus.downloading); items.insert(0,item); await _save(); notifyListeners(); _ensureWatcher(); await handToClient(item); return item;
  }
  Future<DownloadItem> addTorrentFile(String filePath, String name, String infoHash, {required String dir}) async {
    // Hand the .torrent itself to the client via a file intent is unreliable
    // across clients; the magnet built from its infohash works everywhere.
    return addMagnet('magnet:?xt=urn:btih:$infoHash&dn=${Uri.encodeComponent(name)}', name, infoHash, dir:dir);
  }
  /// Fire the magnet: intent — Android hands it to LibreTorrent / Flud / etc.
  Future<bool> handToClient(DownloadItem item) async {
    final uri=Uri.parse(item.magnet); if(await canLaunchUrl(uri)){ await launchUrl(uri, mode:LaunchMode.externalApplication); return true; }
    item.status=DownloadStatus.queued; item.error='No torrent client installed — install LibreTorrent, then tap the open button'; await _save(); notifyListeners(); return false;
  }
  Future<void> openInClient(DownloadItem i) async { await handToClient(i); }
  // ---- real progress, measured from the filesystem ----
  void _ensureWatcher(){ _watcher ??= Timer.periodic(const Duration(seconds:2), (_)=>_scanDisk()); }
  static String _norm(String s)=>s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'),'');
  Future<void> _scanDisk() async {
    final act=active; if(act.isEmpty) return;
    try{
      final dl=await storageService.downloads(); if(!await dl.exists()) return;
      final groups=<String,int>{};
      await for(final e in dl.list(recursive:true, followLinks:false)){
        if(e is File){ final rel=e.path.substring(dl.path.length+1); final top=rel.split(Platform.pathSeparator).first; final len=await e.length().catchError((_)=>0); groups[top]=(groups[top]??0)+len; }
      }
      if(groups.isEmpty) return;
      final now=DateTime.now().millisecondsSinceEpoch; var changed=false;
      for(final item in act){
        final ni=_norm(item.name); if(ni.length<6) continue;
        String? best; var bestLen=0;
        for(final k in groups.keys){ final nk=_norm(k); if(nk.length>=6 && (ni.startsWith(nk)||nk.startsWith(ni)||ni.contains(nk)||nk.contains(ni))){ if(nk.length>bestLen){ best=k; bestLen=nk.length; } } }
        if(best==null) continue;
        var bytes=groups[best]!; if(item.totalBytes>0 && bytes>item.totalBytes) bytes=item.totalBytes;
        final lastB=_lastBytes[item.id]; final lastT=_lastMs[item.id];
        if(lastB!=null && lastT!=null){ final dt=(now-lastT)/1000.0; if(dt>0) item.speed=((bytes-lastB)/dt).clamp(0, double.infinity); }
        _lastBytes[item.id]=bytes; _lastMs[item.id]=now;
        if(bytes!=item.downloadedBytes){ item.downloadedBytes=bytes; changed=true; }
        if(item.totalBytes>0){ final pr=(bytes/item.totalBytes).clamp(0,1).toDouble(); if(pr!=item.progress){ item.progress=pr; changed=true; } }
        if(item.totalBytes>0 && bytes>=item.totalBytes && item.status!=DownloadStatus.completed){ item.status=DownloadStatus.completed; item.progress=1; item.speed=0; changed=true; }
      }
      if(changed){ notifyListeners(); _saveThrottled(); }
    }catch(_){}
  }
  Future<void> pause(DownloadItem i) async { i.status=DownloadStatus.paused; i.speed=0; await _save(); notifyListeners(); }
  Future<void> resume(DownloadItem i) async { i.error=null; i.status=DownloadStatus.downloading; await _save(); notifyListeners(); await handToClient(i); }
  Future<void> markCompleted(DownloadItem i) async { i.status=DownloadStatus.completed; i.progress=1; i.downloadedBytes=i.totalBytes; await _save(); notifyListeners(); }
  Future<void> remove(DownloadItem i) async { items.remove(i); _lastBytes.remove(i.id); _lastMs.remove(i.id); await _save(); notifyListeners(); }
  List<DownloadItem> get active => items.where((i)=>i.status==DownloadStatus.downloading||i.status==DownloadStatus.queued||i.status==DownloadStatus.paused||i.status==DownloadStatus.failed).toList();
  List<DownloadItem> get completed => items.where((i)=>i.status==DownloadStatus.completed).toList();
}

import 'package:flutter/foundation.dart'; import 'package:shared_preferences/shared_preferences.dart'; import 'package:url_launcher/url_launcher.dart';
import '../models/download_item.dart'; import '../models/torrent_result.dart';
import 'storage_service.dart'; import 'torrent_engine.dart'; import '../sources/magnet.dart';
/// Queue + persistence — a port of download/queue.ts + persist.ts + history.ts semantics.
///
/// ENGINE (v1.14): downloads now run INSIDE the app via dtorrent_task_v2
/// (see torrent_engine.dart) and save to local storage. Progress / speed /
/// peers on each item are the engine's live numbers. If the engine cannot
/// start on a device, the queue falls back to handing the magnet to the
/// user's torrent client, exactly like v1.13 did.
class DownloadQueue extends ChangeNotifier {
  final List<DownloadItem> items=[]; static const _key='torlink.queue.v1';
  int _lastSaveMs=0;
  DownloadQueue(){ torrentEngine.onUpdate=_onEngineUpdate; }
  Future<void> load() async { final p=await SharedPreferences.getInstance(); items..clear()..addAll(DownloadItem.decodeList(p.getString(_key)??'[]'));
    // The engine session does not survive an app restart: anything that was
    // mid-download comes back paused; Resume re-adds it and libtorrent
    // rechecks the pieces already on disk, so no data is re-downloaded.
    for(final i in items){ if(i.status==DownloadStatus.downloading){ i.status=DownloadStatus.paused; i.speed=0; } i.engineId=-1; }
    notifyListeners(); }
  Future<void> _save() async { final p=await SharedPreferences.getInstance(); await p.setString(_key, DownloadItem.encodeList(items)); }
  Future<void> _saveThrottled() async { final now=DateTime.now().millisecondsSinceEpoch; if(now-_lastSaveMs>4000){ _lastSaveMs=now; await _save(); } }
  bool contains(String infoHash)=>items.any((i)=>i.id==infoHash);
  Future<DownloadItem> add(TorrentResult r, {required String dir, bool openInClient=true}) async {
    final dup=items.where((i)=>i.id==r.infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:r.infoHash,name:r.name,magnet:r.magnet,dir:dir,source:r.source,totalBytes:r.sizeBytes,status:DownloadStatus.downloading);
    items.insert(0,item); await _save(); notifyListeners();
    await _startEngine(item);
    return item;
  }
  Future<DownloadItem> addMagnet(String magnet, String name, String infoHash, {required String dir}) async {
    final dup=items.where((i)=>i.id==infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:infoHash,name:name,magnet:magnet,dir:dir,status:DownloadStatus.downloading); items.insert(0,item); await _save(); notifyListeners(); await _startEngine(item); return item;
  }
  Future<DownloadItem> addTorrentFile(String filePath, String name, String infoHash, {required String dir}) async {
    final dup=items.where((i)=>i.id==infoHash); if(dup.isNotEmpty) return dup.first;
    final item=DownloadItem(id:infoHash,name:name,magnet:buildMagnet(infoHash,name),dir:dir,status:DownloadStatus.downloading); items.insert(0,item); await _save(); notifyListeners(); await _startEngine(item, torrentFile:filePath); return item;
  }
  Future<void> _startEngine(DownloadItem item, {String? torrentFile}) async {
    if(!await torrentEngine.ensureReady()){ await handToClient(item); return; } // fallback: external client
    try{
      final savePath=(await storageService.downloads()).path;
      item.engineId= torrentFile!=null ? await torrentEngine.addTorrentFile(torrentFile, savePath) : await torrentEngine.addMagnet(item.magnet, savePath);
      item.status=DownloadStatus.downloading; item.error=null;
    }catch(e){ item.status=DownloadStatus.failed; item.error='Engine error: $e'; }
    await _save(); notifyListeners();
  }
  void _onEngineUpdate(int engineId, EngineUpdate info){
    final matches=items.where((i)=>i.engineId==engineId); if(matches.isEmpty) return; final item=matches.first;
    final was=item.status;
    item.progress=info.progress.clamp(0,1).toDouble();
    item.downloadedBytes=info.downloadedBytes;
    if(info.totalBytes>0) item.totalBytes=info.totalBytes;
    item.peers=info.peers; item.speed=info.speedBps;
    if(info.error!=null){ item.status=DownloadStatus.failed; item.error=info.error; }
    else if(info.finished){ item.status=DownloadStatus.completed; item.progress=1; item.speed=0; }
    else if(item.status!=DownloadStatus.paused){ item.status=DownloadStatus.downloading; }
    notifyListeners();
    if(item.status!=was||item.status==DownloadStatus.completed){ _save(); } else { _saveThrottled(); }
  }
  /// Fallback only: fire the magnet: intent — Android hands it to Flud / LibreTorrent / etc.
  Future<bool> handToClient(DownloadItem item) async {
    final uri=Uri.parse(item.magnet); if(await canLaunchUrl(uri)){ await launchUrl(uri, mode:LaunchMode.externalApplication); return true; }
    item.status=DownloadStatus.queued; item.error='In-app engine unavailable and no torrent client installed'; await _save(); notifyListeners(); return false;
  }
  Future<void> pause(DownloadItem i) async { torrentEngine.pause(i.engineId); i.status=DownloadStatus.paused; i.speed=0; await _save(); notifyListeners(); }
  Future<void> resume(DownloadItem i) async { i.error=null;
    if(i.engineId>=0 && await torrentEngine.ensureReady()){ torrentEngine.resume(i.engineId); i.status=DownloadStatus.downloading; await _save(); notifyListeners(); }
    else { i.status=DownloadStatus.downloading; await _save(); notifyListeners(); await _startEngine(i); } }
  Future<void> markCompleted(DownloadItem i) async { i.status=DownloadStatus.completed; i.progress=1; i.downloadedBytes=i.totalBytes; await _save(); notifyListeners(); }
  Future<void> remove(DownloadItem i) async { torrentEngine.remove(i.engineId); items.remove(i); await _save(); notifyListeners(); }
  List<DownloadItem> get active => items.where((i)=>i.status==DownloadStatus.downloading||i.status==DownloadStatus.queued||i.status==DownloadStatus.paused||i.status==DownloadStatus.failed).toList();
  List<DownloadItem> get completed => items.where((i)=>i.status==DownloadStatus.completed).toList();
}

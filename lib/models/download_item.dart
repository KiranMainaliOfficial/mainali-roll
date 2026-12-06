import 'dart:convert';
// Port of download/types.ts QueueItem / SeedItem, collapsed into one persisted item.
enum DownloadStatus { queued, downloading, paused, completed, failed }
class DownloadItem {
  final String id, name, magnet, dir; final String? source;
  DownloadStatus status; int engineId; double progress; int totalBytes, downloadedBytes, peers; double speed; String? error; final int addedAt; final bool isPrivate;
  DownloadItem({required this.id, required this.name, required this.magnet, required this.dir, this.source, this.status=DownloadStatus.queued, this.engineId=-1, this.progress=0, this.totalBytes=0, this.downloadedBytes=0, this.peers=0, this.speed=0, this.error, int? addedAt, this.isPrivate=false}) : addedAt = addedAt ?? DateTime.now().millisecondsSinceEpoch;
  Map<String,dynamic> toJson()=>{'id':id,'name':name,'magnet':magnet,'dir':dir,'source':source,'status':status.name,'engineId':engineId,'progress':progress,'totalBytes':totalBytes,'downloadedBytes':downloadedBytes,'peers':peers,'speed':speed,'error':error,'addedAt':addedAt,'private':isPrivate};
  factory DownloadItem.fromJson(Map<String,dynamic> j)=>DownloadItem(id:j['id'],name:j['name'],magnet:j['magnet'],dir:j['dir']??'',source:j['source'],status:DownloadStatus.values.firstWhere((e)=>e.name==j['status'],orElse:()=>DownloadStatus.queued),engineId:j['engineId']??-1,progress:(j['progress'] as num?)?.toDouble()??0,totalBytes:j['totalBytes']??0,downloadedBytes:j['downloadedBytes']??0,peers:j['peers']??0,speed:(j['speed'] as num?)?.toDouble()??0,error:j['error'],addedAt:j['addedAt'],isPrivate:j['private']??false);
  static String encodeList(List<DownloadItem> l)=>jsonEncode(l.map((e)=>e.toJson()).toList());
  static List<DownloadItem> decodeList(String s){ try{ return (jsonDecode(s) as List).map((e)=>DownloadItem.fromJson(e)).toList(); }catch(_){ return []; } }
}

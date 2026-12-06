import 'dart:convert'; import 'source.dart'; import 'magnet.dart'; import '../models/torrent_result.dart'; import '../util/format.dart';
// SubsPlease — port of subsplease.ts. Prefers 1080 > 720 > 480. No swarm data.
class SubsPleaseSource extends Source {
  @override String get id=>'subsplease'; @override String get label=>'SubsPlease'; @override String get homepage=>'https://subsplease.org'; @override bool get reportsHealth=>false; @override Set<SourceGroup> get groups=>{SourceGroup.anime};
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim(); final params={'tz':'UTC'}; if(q.isNotEmpty){ params['f']='search'; params['s']=q; } else { params['f']='latest'; }
    final r=await getResilient(Uri.https('subsplease.org','/api/',params)); if(r.statusCode!=200) throw Exception('SubsPlease ${r.statusCode}');
    final json=jsonDecode(r.body); if(json is! Map) return []; final out=<TorrentResult>[];
    for(final entry in json.values){ final dls=(entry['downloads'] as List?)??[]; Map? pick; for(final res in ['1080','720','480']){ for(final d in dls){ if(d['res']==res && d['magnet']!=null){ pick=d; break; } } if(pick!=null) break; } pick ??= dls.cast<Map?>().firstWhere((d)=>d?['magnet']!=null, orElse:()=>null); if(pick==null) continue;
      final parsed=parseMagnet(pick['magnet'].toString()); if(parsed==null) continue; final xl=RegExp(r'[?&]xl=(\d+)').firstMatch(pick['magnet'].toString());
      out.add(TorrentResult(infoHash:parsed.infoHash,name:'${entry['show']??'Unknown'}${entry['episode']!=null?' - ${entry['episode']}':''} [${pick['res']??'?'}p]',source:id,magnet:parsed.magnet,sizeBytes:xl==null?0:int.parse(xl.group(1)!),added:parseDate(entry['release_date']))); }
    return out;
  }
}
// BitTorrented — port of bittorrented.ts. Video only, min query 3 chars, feeds Movies + TV.
class BitTorrentedSource extends Source {
  @override String get id=>'bittorrented'; @override String get label=>'BitTorrented'; @override String get homepage=>'https://bittorrented.com'; @override bool get reportsHealth=>true; @override Set<SourceGroup> get groups=>{SourceGroup.movies,SourceGroup.tv};
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim(); if(q.length<3) return [];
    final r=await getResilient(Uri.https('bittorrented.com','/api/search/torrents',{'q':q,'type':'video','limit':'50','sortBy':'seeders','sortOrder':'desc'})); if(r.statusCode!=200) throw Exception('BitTorrented ${r.statusCode}');
    final out=<TorrentResult>[];
    for(final row in (jsonDecode(r.body)['results'] as List?)??[]){ final hash=(row['torrent_infohash']??'').toString().toLowerCase(); if(!RegExp(r'^[a-f0-9]{40}$').hasMatch(hash)) continue; final name=(row['torrent_name']??hash).toString();
      out.add(TorrentResult(infoHash:hash,name:name,source:id,magnet:buildMagnet(hash,name),sizeBytes:(row['torrent_total_size'] as num?)?.toInt()??0,seeders:(row['torrent_seeders'] as num?)?.toInt()??0,leechers:(row['torrent_leechers'] as num?)?.toInt()??0,numFiles:(row['torrent_file_count'] as num?)?.toInt(),added:parseDate(row['torrent_created_at']))); }
    return out;
  }
}

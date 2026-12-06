import 'dart:convert'; import 'source.dart'; import 'magnet.dart'; import '../models/torrent_result.dart';
// Port of eztv.ts: API takes no text query, so match the recent feed (10 pages, 5-min cache),
// resolve matched shows to imdb_id, then fetch their full catalogues (max 2 shows, 100 results).
class EztvSource extends Source {
  @override String get id=>'eztv'; @override String get label=>'EZTV'; @override String get homepage=>'https://eztvx.to'; @override bool get reportsHealth=>true; @override Set<SourceGroup> get groups=>{SourceGroup.tv};
  List<dynamic>? _index; DateTime? _indexAt;
  Future<List<dynamic>> _page(Map<String,String> p) async { final r=await getResilient(Uri.https('eztvx.to','/api/get-torrents',{'limit':'100',...p})); if(r.statusCode!=200) throw Exception('EZTV ${r.statusCode}'); return (jsonDecode(r.body)['torrents'] as List?)??[]; }
  TorrentResult? _toResult(dynamic t){ final hash=(t['hash']??'').toString().toLowerCase(); final name=(t['title']??t['filename']??hash).toString(); final magnet=(t['magnet_url']??'').toString().isNotEmpty?t['magnet_url'].toString():(hash.isEmpty?'':buildMagnet(hash,name)); if(magnet.isEmpty||hash.isEmpty) return null;
    return TorrentResult(infoHash:hash,name:name,source:id,magnet:magnet,sizeBytes:int.tryParse('${t['size_bytes']}')??0,seeders:(t['seeds'] as num?)?.toInt()??0,leechers:(t['peers'] as num?)?.toInt()??0,added:(t['date_released_unix'] as num?)?.toInt()); }
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim(); if(q.isEmpty){ final seen=<String>{}; return (await _page({'page':'1'})).map(_toResult).whereType<TorrentResult>().where((r)=>seen.add(r.infoHash)).toList(); }
    if(_index==null || DateTime.now().difference(_indexAt!).inMinutes>=5){
      final pages=await Future.wait(List.generate(10,(i) async { try{ return await _page({'page':'${i+1}'}); }catch(_){ if(i==0) rethrow; return <dynamic>[]; } })); _index=pages.expand((e)=>e).toList(); _indexAt=DateTime.now(); }
    final tokens=q.toLowerCase().split(RegExp(r'\s+')); bool matches(dynamic t)=>tokens.every((tok)=>'${t['title']??''} ${t['filename']??''}'.toLowerCase().contains(tok));
    final hits=_index!.where(matches).toList(); final ids=<String>[]; for(final t in hits){ final id=(t['imdb_id']??'').toString().trim(); if(id.isNotEmpty&&id!='0'&&!ids.contains(id)){ ids.add(id); if(ids.length==2) break; } }
    final catalogues=await Future.wait(ids.map((id) async { try{ return await _page({'page':'1','imdb_id':id}); }catch(_){ return <dynamic>[]; } }));
    final rows=[...hits, ...catalogues.expand((e)=>e).where(matches)]; final seen=<String>{};
    final out=rows.map(_toResult).whereType<TorrentResult>().where((r)=>seen.add(r.infoHash)).toList()..sort((a,b)=>b.seeders.compareTo(a.seeders));
    return out.take(100).toList();
  }
}

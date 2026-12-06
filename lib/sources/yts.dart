import 'dart:convert'; import 'source.dart'; import 'magnet.dart'; import '../models/torrent_result.dart';
class YtsSource extends Source {
  @override String get id=>'yts'; @override String get label=>'YTS'; @override String get homepage=>'https://yts.mx'; @override bool get reportsHealth=>true; @override Set<SourceGroup> get groups=>{SourceGroup.movies};
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim(); Object? last;
    for(final host in ['yts.mx','yts.am','yts.rs']){
      try{
        final params={'limit':'50', if(q.isNotEmpty)'query_term':q else 'sort_by':'date_added'};
        final r=await getResilient(Uri.https(host,'/api/v2/list_movies.json',params)); if(r.statusCode!=200){last=Exception('YTS ${r.statusCode}'); continue;}
        final movies=(jsonDecode(r.body)['data']?['movies'] as List?)??[]; final out=<TorrentResult>[];
        for(final mv in movies){ final base=(mv['title_long']??mv['title']??'Unknown').toString();
          for(final t in (mv['torrents'] as List?)??[]){ final hash=(t['hash']??'').toString().toLowerCase(); if(hash.isEmpty) continue;
            final tag=[t['quality'],t['type']].where((e)=>e!=null&&'$e'.isNotEmpty).join(' '); final name=tag.isEmpty?base:'$base [$tag]';
            out.add(TorrentResult(infoHash:hash,name:name,source:id,magnet:buildMagnet(hash,name),sizeBytes:(t['size_bytes'] as num?)?.toInt()??0,seeders:(t['seeds'] as num?)?.toInt()??0,leechers:(t['peers'] as num?)?.toInt()??0,added:(mv['date_uploaded_unix'] as num?)?.toInt())); } }
        return out;
      }catch(e){ last=e; }
    } throw last??Exception('YTS unreachable');
  }
}

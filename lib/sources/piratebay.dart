import 'dart:convert'; import 'source.dart'; import 'magnet.dart'; import '../models/torrent_result.dart';
// Port of piratebay.ts — apibay.org, category-filtered. Movies: 201,202,207,209 · TV: 205,208
class TpbSource extends Source {
  final bool isTv; TpbSource(this.isTv);
  @override String get id=> isTv?'tpb-tv':'tpb-movies'; @override String get label=>'TPB'; @override String get homepage=>'https://thepiratebay.org'; @override bool get reportsHealth=>true; @override Set<SourceGroup> get groups=>{isTv?SourceGroup.tv:SourceGroup.movies};
  Set<int> get _cats => isTv?{205,208}:{201,202,207,209};
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim();
    final url = q.isEmpty ? Uri.parse('https://apibay.org/precompiled/data_top100_${isTv?208:207}.json') : Uri.https('apibay.org','/q.php',{'q':q});
    var r=await getResilient(url); if(r.statusCode!=200) throw Exception('Pirate Bay ${r.statusCode}');
    var items=jsonDecode(r.body) as List;
    if(q.isNotEmpty && items.length==1 && items[0]['id']=='0'){ // bogus-sentinel retry, as upstream
      r=await getResilient(Uri.https('apibay.org','/q.php',{'q':q,'cat':'0'})); items=jsonDecode(r.body) as List; }
    final out=<TorrentResult>[];
    for(final it in items){ if(q.isNotEmpty && !_cats.contains(int.tryParse('${it['category']}'))) continue;
      final hash=(it['info_hash']??'').toString().toLowerCase(); if(hash.isEmpty||hash=='0000000000000000000000000000000000000000'||it['id']=='0') continue;
      final name=(it['name']??'Unknown').toString();
      out.add(TorrentResult(infoHash:hash,name:name,source:id,magnet:buildMagnet(hash,name),sizeBytes:int.tryParse('${it['size']}')??0,seeders:int.tryParse('${it['seeders']}')??0,leechers:int.tryParse('${it['leechers']}')??0,numFiles:int.tryParse('${it['num_files']}'),added:int.tryParse('${it['added']}'))); }
    return out;
  }
}

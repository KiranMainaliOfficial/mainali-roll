import 'package:xml/xml.dart'; import 'source.dart'; import 'magnet.dart'; import '../models/torrent_result.dart'; import '../util/format.dart';
String _tag(XmlElement item, String name){ for(final e in item.descendants.whereType<XmlElement>()){ if(e.name.local==name) return e.innerText.trim(); } return ''; }
// Nyaa — RSS at nyaa.si/?page=rss (port of nyaa.ts)
class NyaaSource extends Source {
  @override String get id=>'nyaa'; @override String get label=>'Nyaa'; @override String get homepage=>'https://nyaa.si'; @override bool get reportsHealth=>true; @override Set<SourceGroup> get groups=>{SourceGroup.anime};
  @override Future<List<TorrentResult>> search(String query) async {
    final r=await getResilient(Uri.https('nyaa.si','/',{'page':'rss','q':query.trim(),'c':'0_0','f':'0'})); if(r.statusCode!=200) throw Exception('Nyaa ${r.statusCode}');
    final doc=XmlDocument.parse(r.body); final out=<TorrentResult>[];
    for(final item in doc.findAllElements('item')){ final hash=_tag(item,'infoHash').toLowerCase(); final name=_tag(item,'title'); if(hash.isEmpty||name.isEmpty) continue;
      out.add(TorrentResult(infoHash:hash,name:name,source:id,magnet:buildMagnet(hash,name),sizeBytes:parseSize(_tag(item,'size')),seeders:int.tryParse(_tag(item,'seeders'))??0,leechers:int.tryParse(_tag(item,'leechers'))??0,added:parseDate(_tag(item,'pubDate')))); }
    return out;
  }
}
// FitGirl — WordPress RSS, 3 pages deep, orderby=relevance (port of rss.ts / fitgirl.ts). No swarm data.
class FitGirlSource extends Source {
  @override String get id=>'fitgirl'; @override String get label=>'FitGirl'; @override String get homepage=>'https://fitgirl-repacks.site'; @override bool get reportsHealth=>false; @override Set<SourceGroup> get groups=>{SourceGroup.games};
  @override Future<List<TorrentResult>> search(String query) async {
    final q=query.trim(); final out=<TorrentResult>[]; final seen=<String>{};
    for(var page=1; page<=3; page++){
      final Uri url; if(q.isEmpty){ url=Uri.parse('https://fitgirl-repacks.site/feed/${page>1?'?paged=$page':''}'); } else { url=Uri.parse('https://fitgirl-repacks.site/?s=${Uri.encodeComponent(q)}&feed=rss2&orderby=relevance${page>1?'&paged=$page':''}'); }
      final r=await getResilient(url); if(r.statusCode!=200){ if(page==1) throw Exception('FitGirl ${r.statusCode}'); break; }
      final doc=XmlDocument.parse(r.body); final items=doc.findAllElements('item').toList(); if(items.isEmpty) break;
      for(final item in items){ final text=item.toString(); final m=RegExp(r'href="(magnet:\?xt=urn:btih:[^"]+)"',caseSensitive:false).firstMatch(text); if(m==null) continue; final magnet=m.group(1)!.replaceAll('&amp;','&'); final parsed=parseMagnet(magnet); if(parsed==null||!seen.add(parsed.infoHash)) continue;
        out.add(TorrentResult(infoHash:parsed.infoHash,name:_tag(item,'title').isEmpty?'Unknown Title':_tag(item,'title'),source:id,magnet:magnet,added:parseDate(_tag(item,'pubDate')))); }
      if(items.length<10) break;
    } return out;
  }
}
// Generic custom indexer: URL template with {query}, answers RSS/Atom with a magnet, .torrent link, or hash field (simplified port of feed.ts)
class CustomFeedSource extends Source {
  final String name, urlTemplate; CustomFeedSource(this.name,this.urlTemplate);
  @override String get id=>'custom:${name.toLowerCase()}'; @override String get label=>name; @override String get homepage=>Uri.tryParse(urlTemplate)?.origin??''; @override bool get reportsHealth=>false; @override Set<SourceGroup> get groups=>{};
  @override Future<List<TorrentResult>> search(String query) async {
    final url=urlTemplate.replaceAll('{query}',Uri.encodeComponent(query.trim())); final r=await getResilient(Uri.parse(url)); if(r.statusCode!=200) throw Exception('$name ${r.statusCode}');
    final doc=XmlDocument.parse(r.body); final out=<TorrentResult>[];
    for(final item in [...doc.findAllElements('item'),...doc.findAllElements('entry')]){ final text=item.toString(); final title=_tag(item,'title'); if(title.isEmpty) continue;
      final mm=RegExp(r'(magnet:\?xt=urn:btih:[A-Za-z0-9=&%._~+-]+)').firstMatch(text.replaceAll('&amp;','&')); String magnet='', hash='';
      if(mm!=null){ magnet=mm.group(1)!; hash=parseMagnet(magnet)?.infoHash??''; }
      if(hash.isEmpty){ final hm=RegExp(r'([a-f0-9]{40})',caseSensitive:false).firstMatch(text); if(hm!=null){ hash=hm.group(1)!.toLowerCase(); magnet=buildMagnet(hash,title); } }
      if(hash.isEmpty) continue;
      out.add(TorrentResult(infoHash:hash,name:title,source:id,magnet:magnet,seeders:int.tryParse(_tag(item,'seeders'))??0,leechers:int.tryParse(_tag(item,'leechers'))??0,sizeBytes:parseSize(_tag(item,'size')),added:parseDate(_tag(item,'pubDate')))); }
    return out;
  }
}

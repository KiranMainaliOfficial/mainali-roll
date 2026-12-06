// Faithful port of src/sources/magnet.ts
const defaultTrackers = [
 'udp://tracker.opentrackr.org:1337/announce','udp://open.demonii.com:1337/announce',
 'udp://tracker.openbittorrent.com:6969/announce','udp://tracker.torrent.eu.org:451/announce',
 'udp://exodus.desync.com:6969/announce','udp://open.stealth.si:80/announce','udp://tracker.dler.org:6969/announce',
 'http://tracker.opentrackr.org:1337/announce','http://tracker.openbittorrent.com:80/announce',
 'http://tracker.dler.org:6969/announce','https://tracker.tamersunion.org:443/announce',
];
String buildMagnet(String infoHash, String name, [List<String> extraTrackers = const [], List<String> fallback = defaultTrackers]) {
  final seen=<String>{}; final tr=<String>[];
  for (final t in [...extraTrackers, ...fallback]) { final u=t.trim(); if(u.isNotEmpty && seen.add(u)) { tr.add(u); } }
  final sb=StringBuffer('magnet:?xt=urn:btih:$infoHash&dn=${Uri.encodeComponent(name)}');
  for(final t in tr) { sb.write('&tr=${Uri.encodeComponent(t)}'); }
  return sb.toString();
}
String? _base32ToHex(String b32){
  const alpha='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; var bits=0, value=0; final out=StringBuffer();
  for(final c in b32.toUpperCase().split('')){ final idx=alpha.indexOf(c); if(idx<0) return null; value=(value<<5)|idx; bits+=5; if(bits>=8){ bits-=8; out.write(((value>>bits)&0xff).toRadixString(16).padLeft(2,'0')); value&= (1<<bits)-1; } }
  final s=out.toString(); return s.length==40?s:null;
}
String normalizeInfoHash(String raw)=> raw.length==32 ? (_base32ToHex(raw)??raw.toLowerCase()) : raw.toLowerCase();
class ParsedMagnet { final String infoHash, name, magnet; const ParsedMagnet(this.infoHash,this.name,this.magnet); }
ParsedMagnet? parseMagnet(String input){
  final s=input.trim(); if(!RegExp(r'^magnet:\?',caseSensitive:false).hasMatch(s)) return null;
  final m=RegExp(r'xt=urn:btih:([a-f0-9]{40}|[a-z2-7]{32})',caseSensitive:false).firstMatch(s); if(m==null) return null;
  final hash=normalizeInfoHash(m.group(1)!); var name=hash;
  try{ final dn=Uri.parse(s).queryParameters['dn']; if(dn!=null&&dn.isNotEmpty) name=dn; }catch(_){}
  return ParsedMagnet(hash,name,s);
}
bool isInfoHash(String input)=>RegExp(r'^([a-f0-9]{40}|[a-z2-7]{32})$',caseSensitive:false).hasMatch(input.trim());
ParsedMagnet? parseInput(String input){
  final s=input.trim(); final mag=parseMagnet(s); if(mag!=null) return mag; if(!isInfoHash(s)) return null;
  final h=normalizeInfoHash(s); return ParsedMagnet(h,h,buildMagnet(h,h));
}
List<String>? trackersOf(String magnet){ try{ return Uri.parse(magnet.trim()).queryParametersAll['tr']?.map((e)=>e.trim()).where((e)=>e.isNotEmpty).toList(); }catch(_){ return null; } }
String mergeMagnetTrackers(String primary, List<String> others){
  final own=trackersOf(primary); if(own==null) return primary; final seen=own.toSet(); final extra=<String>[];
  for(final o in others){ for(final u in trackersOf(o)??[]){ if(seen.add(u)) extra.add(u); } }
  if(extra.isEmpty) return primary;
  return primary.trim()+extra.map((t)=>'&tr=${Uri.encodeComponent(t)}').join();
}

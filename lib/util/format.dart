String formatBytes(num bytes) {
  if (bytes <= 0) return '—';
  const units = ['B','KB','MB','GB','TB'];
  var v = bytes.toDouble(); var i = 0;
  while (v >= 1024 && i < units.length-1) { v/=1024; i++; }
  return '${v.toStringAsFixed(v>=100?0:1)} ${units[i]}';
}
String formatAge(int? unixSeconds) {
  if (unixSeconds==null||unixSeconds<=0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(unixSeconds*1000));
  if (d.inDays>365) return '${(d.inDays/365).floor()}y ago';
  if (d.inDays>30) return '${(d.inDays/30).floor()}mo ago';
  if (d.inDays>0) return '${d.inDays}d ago';
  if (d.inHours>0) return '${d.inHours}h ago';
  return '${d.inMinutes}m ago';
}
int parseSize(String s) { // "1.4 GiB" / "700 MB" — port of parseSize in util/format.ts
  final m = RegExp(r'([0-9.]+)\s*([KMGT]?i?B)', caseSensitive:false).firstMatch(s.trim());
  if (m==null) return 0;
  final v = double.tryParse(m.group(1)!)??0; final u = m.group(2)!.toUpperCase();
  final mult = u.startsWith('K')?1024:u.startsWith('M')?1024*1024:u.startsWith('G')?1024*1024*1024:u.startsWith('T')?1024*1024*1024*1024:1;
  return (v*mult).round();
}
int? parseDate(dynamic v) {
  if (v==null) return null;
  if (v is num) return v>100000000000? (v/1000).floor(): v.toInt();
  final s=v.toString(); final n=int.tryParse(s); if(n!=null) return n>100000000000?(n/1000).floor():n;
  final d=DateTime.tryParse(s); return d==null?null:(d.millisecondsSinceEpoch/1000).floor();
}
String formatEta(int? seconds){ if(seconds==null||seconds<0) return '—'; if(seconds<60) return '${seconds}s'; if(seconds<3600) return '${(seconds/60).ceil()}m'; return '${(seconds/3600).floor()}h ${((seconds%3600)/60).floor()}m'; }

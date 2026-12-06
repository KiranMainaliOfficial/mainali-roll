import 'dart:typed_data'; import 'package:crypto/crypto.dart';
// Minimal bencode reader: extracts infoHash (SHA-1 of the raw `info` dict, BEP 3),
// display name, total size, file count and the private flag (BEP 27) from a .torrent file.
class TorrentFileInfo { final String infoHash, name; final int sizeBytes, numFiles; final bool isPrivate; const TorrentFileInfo(this.infoHash,this.name,this.sizeBytes,this.numFiles,this.isPrivate); }
class _Reader { final Uint8List b; int pos=0; _Reader(this.b);
  dynamic read(){ final c=b[pos]; if(c==0x69){ pos++; final end=b.indexOf(0x65,pos); final v=int.parse(String.fromCharCodes(b.sublist(pos,end))); pos=end+1; return v; }
    if(c==0x6c){ pos++; final out=[]; while(b[pos]!=0x65){ out.add(read()); } pos++; return out; }
    if(c==0x64){ pos++; final out=<String,dynamic>{}; int infoStart=-1, infoEnd=-1; while(b[pos]!=0x65){ final k=read() as String; final vs=pos; final v=read(); out[k]=v; if(k=='info'){ infoStart=vs; infoEnd=pos; } } pos++; out['__infoRange']=[infoStart,infoEnd]; return out; }
    final colon=b.indexOf(0x3a,pos); final len=int.parse(String.fromCharCodes(b.sublist(pos,colon))); pos=colon+1; final bytes=b.sublist(pos,pos+len); pos+=len;
    try{ return String.fromCharCodes(bytes); }catch(_){ return bytes; } } }
TorrentFileInfo? parseTorrentFile(Uint8List bytes){
  try{ final root=_Reader(bytes).read() as Map<String,dynamic>; final info=root['info'] as Map<String,dynamic>; final range=root['__infoRange'] as List;
    final hash=sha1.convert(bytes.sublist(range[0],range[1])).toString();
    var total=0, count=0; final files=info['files'] as List?; if(files!=null){ count=files.length; for(final f in files){ total+= (f['length'] as int? ?? 0); } } else { total=(info['length'] as int?)??0; count=1; }
    return TorrentFileInfo(hash,(info['name']??hash).toString(),total,count, info['private']==1 || root['private']==1);
  }catch(_){ return null; }
}

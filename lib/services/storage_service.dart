import 'dart:io'; import 'package:path_provider/path_provider.dart';
/// All app data lives under ONE folder, as requested:
///   <shared storage>/mainali_roll/
///     downloads/     finished + in-progress downloads (point your torrent client here)
///     stream_cache/  streamed media + stream buffer, capped at forward+back cache size
///     cache/         misc app cache
/// A custom root can be chosen in Settings; '' means the default above.
class StorageService {
  String _customRoot=''; Directory? _base;
  void setCustomRoot(String root){ _customRoot=root.trim(); _base=null; }
  Future<Directory> base() async {
    if(_base!=null) return _base!;
    Directory dir;
    if(_customRoot.isNotEmpty){ dir=Directory(_customRoot); }
    else {
      // Walk up from the app-specific external dir (/storage/emulated/0/Android/data/<pkg>/files)
      // to the shared-storage root, then mainali_roll/. Fall back to app documents if that fails.
      Directory? root;
      try{ final ext=await getExternalStorageDirectory(); if(ext!=null){ var d=ext; for(var i=0;i<4;i++){ d=d.parent; } root=d; } }catch(_){}
      dir = root!=null ? Directory('${root.path}/mainali_roll') : Directory('${(await getApplicationDocumentsDirectory()).path}/mainali_roll');
    }
    _base=dir;
    try{ await _ensure(); }
    catch(_){ // Scoped storage (Android 11+): creating folders at the shared-storage
      // root can be denied. Never let that block startup - fall back to app documents.
      dir=Directory('${(await getApplicationDocumentsDirectory()).path}/mainali_roll');
      _base=dir; await _ensure(); }
    return dir;
  }
  Future<void> _ensure() async { for(final sub in ['downloads','stream_cache','cache']){ await Directory('${_base!.path}/$sub').create(recursive:true); } }
  Future<Directory> downloads() async => Directory('${(await base()).path}/downloads');
  Future<Directory> streamCache() async => Directory('${(await base()).path}/stream_cache');
  Future<Directory> cache() async => Directory('${(await base()).path}/cache');
  Future<String> basePath() async => (await base()).path;
}
final storageService = StorageService();

/// Enforces the streaming-cache budget on stream_cache/: the folder may hold at most
/// forwardCacheMb + backCacheMb. Oldest files are pruned first — the same rule a native
/// stream buffer applies (keep the playhead window, drop what's far behind it).
class CacheManager {
  static Future<int> folderBytes(Directory dir) async { var total=0; if(!await dir.exists()) return 0;
    await for(final e in dir.list(recursive:true, followLinks:false)){ if(e is File){ total += await e.length().catchError((_)=>0); } } return total; }
  static Future<int> enforceLimit(Directory dir, int limitMb) async {
    if(limitMb<=0) return 0; final limit=limitMb*1024*1024; var total=await folderBytes(dir); if(total<=limit) return 0;
    final files=<File>[]; await for(final e in dir.list(recursive:true, followLinks:false)){ if(e is File) files.add(e); }
    files.sort((a,b)=>a.statSync().modified.compareTo(b.statSync().modified)); var freed=0;
    for(final f in files){ if(total<=limit) break; final len=await f.length().catchError((_)=>0); await f.delete().catchError((_)=>f); total-=len; freed+=len; }
    return freed;
  }
  static Future<int> clear(Directory dir) async { final bytes=await folderBytes(dir); if(await dir.exists()){ await for(final e in dir.list()){ try{ await e.delete(recursive:true); }catch(_){} } } return bytes; }
}

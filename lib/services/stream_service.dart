import 'dart:async'; import 'dart:io';
import '../models/torrent_result.dart'; import 'storage_service.dart';
const videoExtensions={'.mp4','.mkv','.avi','.webm','.mov','.m4v','.ts','.mpg','.mpeg','.wmv','.flv'};
class StreamSession {
  final TorrentResult result; final Directory folder; DateTime startedAt=DateTime.now();
  File? mediaFile; int mediaBytes=0; bool launched=false;
  StreamSession(this.result, this.folder);
  String get infoHash => result.infoHash;
}
/// Direct streaming without "downloading first", in the delegated-engine model:
///  1. The magnet is handed to the torrent client with the stream_cache folder as its
///     save label — a streaming-capable client fetches metadata + first pieces first.
///  2. This service watches stream_cache/<infohash>/ (and downloads/) for the media file
///     to appear and grow. As soon as a playable chunk exists, the file can be played
///     while the rest keeps arriving — that IS torrent streaming (play the growing file).
///  3. The cache budget (forward + back MB from Settings) is enforced on the folder.
/// If the client saves elsewhere, the Stream screen offers "pick the file" as a fallback.
class StreamService {
  StreamSession? current;
  Timer? _timer;
  final _changes=StreamController<StreamSession>.broadcast(); Stream<StreamSession> get changes=>_changes.stream;
  Future<StreamSession> start(TorrentResult result) async {
    stop();
    final cache=await storageService.streamCache();
    final folder=Directory('${cache.path}/${result.infoHash}'); await folder.create(recursive:true);
    current=StreamSession(result, folder); _poll();
    _timer=Timer.periodic(const Duration(seconds:2), (_)=>_poll());
    return current!;
  }
  Future<void> _poll() async {
    final s=current; if(s==null) return;
    final roots=[s.folder, await storageService.downloads()];
    for(final root in roots){
      if(!await root.exists()) continue;
      await for(final e in root.list(recursive:true, followLinks:false)){
        if(e is File && videoExtensions.contains(_ext(e.path))){
          final len=await e.length().catchError((_)=>0);
          if(len>s.mediaBytes){ s.mediaFile=e; s.mediaBytes=len; }
        }
      }
    }
    _changes.add(s);
  }
  static String _ext(String p){ final i=p.lastIndexOf('.'); return i<0?'':p.substring(i).toLowerCase(); }
  void stop(){ _timer?.cancel(); _timer=null; }
}
final streamService = StreamService();

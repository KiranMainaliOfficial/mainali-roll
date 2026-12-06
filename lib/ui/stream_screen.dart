import 'package:flutter/material.dart'; import 'package:file_picker/file_picker.dart';
import '../globals.dart'; import '../models/torrent_result.dart'; import '../util/format.dart';
import '../services/stream_service.dart'; import '../services/player_launcher.dart'; import '../services/storage_service.dart';

/// Direct Stream screen: the magnet is already with the torrent client; this screen
/// watches the stream cache grow, enforces the cache budget, and — the moment a
/// playable file exists — opens it in VLC automatically if VLC is installed.
/// If VLC is missing, it asks the user to pick an external player. No fake buffering bars:
/// the numbers shown are the real bytes of the growing file on disk.
class StreamScreen extends StatefulWidget { final TorrentResult result; const StreamScreen({super.key, required this.result}); @override State<StreamScreen> createState()=>_StreamScreenState(); }
class _StreamScreenState extends State<StreamScreen> {
  StreamSession? _session; bool _vlc=false; bool _checkedVlc=false; String _status='Starting stream…';
  @override void initState(){ super.initState(); _boot(); }
  Future<void> _boot() async {
    final vlc=await PlayerLauncher.isVlcInstalled(); if(mounted) setState((){ _vlc=vlc; _checkedVlc=true; });
    final cacheDir=await storageService.streamCache();
    await CacheManager.enforceLimit(cacheDir, settings.totalCacheMb);
    await queue.add(widget.result, dir:'${cacheDir.path}/${widget.result.infoHash}');
    final s=await streamService.start(widget.result);
    if(mounted) setState((){ _session=s; _status='Magnet sent to your torrent client. Waiting for metadata + first pieces…'; });
    streamService.changes.listen((s) async {
      if(!mounted) return;
      setState((){ _session=s; _status= s.mediaFile==null ? 'Waiting for metadata + first pieces…' : 'Streaming — ${formatBytes(s.mediaBytes)} buffered so far'; });
      // Auto-play: VLC installed -> open automatically as soon as ~8 MB (or the whole
      // file, if smaller) is on disk. VLC plays the growing file; the client keeps filling it.
      final threshold = widget.result.sizeBytes>0 ? (widget.result.sizeBytes<8*1024*1024 ? widget.result.sizeBytes : 8*1024*1024) : 8*1024*1024;
      if(s.mediaFile!=null && !s.launched && s.mediaBytes>=threshold && settings.autoOpenVlc && _vlc){
        s.launched=true; final r=await PlayerLauncher.play(s.mediaFile!.path, autoVlc:true);
        if(mounted) setState(()=>_status = r=='vlc' ? 'Playing in VLC — download continues in the background' : 'Could not open VLC');
      }
    });
  }
  @override void dispose(){ streamService.stop(); super.dispose(); }
  Future<void> _playNow() async {
    final s=_session; String? target=s?.mediaFile?.path;
    if(target==null){ // fallback: let the user point at the partial file their client is writing
      final picked=await FilePicker.pickFiles(type:FileType.video);
      target=picked.isEmpty?null:picked.first.path; if(target==null) return;
    }
    if(await PlayerLauncher.isVlcInstalled()){
      await PlayerLauncher.playInVlc(target);
    } else {
      if(!mounted) return;
      final go=await showDialog<bool>(context:context, builder:(_)=>AlertDialog(
        title:const Text('VLC is not installed'),
        content:const Text('Play this stream in another external player instead?'),
        actions:[TextButton(onPressed:()=>Navigator.pop(context,false), child:const Text('Not now')),
                 FilledButton(onPressed:()=>Navigator.pop(context,true), child:const Text('Choose player'))]));
      if(go==true) await PlayerLauncher.playWithChooser(target);
    }
  }
  Future<void> _pickAndPlay() async { final picked=await FilePicker.pickFiles(type:FileType.video); final path=picked.isEmpty?null:picked.first.path; if(path==null) return;
    if(await PlayerLauncher.isVlcInstalled()){ await PlayerLauncher.playInVlc(path); } else { await PlayerLauncher.playWithChooser(path); } }

  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Direct Stream')), body:ListView(padding:const EdgeInsets.all(16), children:[
    Text(widget.result.name, style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)), const SizedBox(height:8),
    Text('Size ${formatBytes(widget.result.sizeBytes)} · Seeders ${widget.result.seeders} · Source ${widget.result.source}', style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.65))), const SizedBox(height:20),
    Card(child:Padding(padding:const EdgeInsets.all(16), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
      Row(children:[ const Icon(Icons.stream), const SizedBox(width:8), Expanded(child:Text(_status)) ]),
      const SizedBox(height:12),
      LinearProgressIndicator(value: (widget.result.sizeBytes>0 && _session!=null) ? (_session!.mediaBytes/widget.result.sizeBytes).clamp(0,1).toDouble() : null),
      const SizedBox(height:12),
      Text('Stream cache: ${settings.forwardCacheMb} MB forward · ${settings.backCacheMb} MB back · folder: mainali_roll/stream_cache', style:const TextStyle(fontSize:12)),
      if(_checkedVlc) Text(_vlc ? 'VLC detected — playback starts automatically' : 'VLC not installed — you will be asked to choose a player', style:const TextStyle(fontSize:12)),
    ]))),
    const SizedBox(height:16),
    FilledButton.icon(onPressed:_playNow, icon:const Icon(Icons.play_arrow), label:Text(_vlc?'Play in VLC':'Play in external player')),
    const SizedBox(height:8),
    OutlinedButton.icon(onPressed:_pickAndPlay, icon:const Icon(Icons.folder_open), label:const Text('Pick the file my client is downloading')),
    const SizedBox(height:16),
    const Text('How this works: the torrent client fetches pieces in playback order into mainali_roll/stream_cache. VLC plays the file while it is still growing — you are watching a stream, not a finished download. Keep the client running; if playback catches up to the download, VLC pauses until more arrives.', style:TextStyle(height:1.55)),
  ]));
}

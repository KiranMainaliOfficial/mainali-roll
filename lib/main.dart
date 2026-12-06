import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart'; import 'package:flutter/services.dart'; import 'package:share_plus/share_plus.dart'; import 'package:file_picker/file_picker.dart';
import 'globals.dart'; import 'theme.dart'; import 'models/torrent_result.dart'; import 'models/download_item.dart'; import 'util/format.dart';
import 'sources/registry.dart'; import 'sources/rss_sources.dart'; import 'sources/magnet.dart'; import 'sources/torrent_file.dart';
import 'services/search_service.dart'; import 'services/storage_service.dart';
import 'ui/skeletons.dart'; import 'ui/stream_screen.dart';

const appName='MAINALI -ROLL';
Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); try{ await initGlobals(); }catch(_){} runApp(const TorlinkApp()); }

class TorlinkApp extends StatelessWidget { const TorlinkApp({super.key});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:settings, builder:(_,__)=>MaterialApp(
    title:appName, debugShowCheckedModeBanner:false,
    theme:buildTorlinkLightTheme(), darkTheme:buildTorlinkTheme(), themeMode:settings.themeMode,
    home:const HomeShell())); }

class HomeShell extends StatefulWidget { const HomeShell({super.key}); @override State<HomeShell> createState()=>_HomeShellState(); }
class _HomeShellState extends State<HomeShell> { int _tab=0;
  @override Widget build(BuildContext context)=>Scaffold(
    body: SafeArea(child: IndexedStack(index:_tab, children: const [SearchScreen(), DownloadsScreen(), SeedingScreen(), SettingsScreen()])),
    bottomNavigationBar: NavigationBar(selectedIndex:_tab, onDestinationSelected:(i)=>setState(()=>_tab=i), destinations: const [
      NavigationDestination(icon:Icon(Icons.search), label:'Search'),
      NavigationDestination(icon:Icon(Icons.download), label:'Downloads'),
      NavigationDestination(icon:Icon(Icons.upload), label:'Seeding'),
      NavigationDestination(icon:Icon(Icons.settings), label:'Settings'),
    ])); }

// ---------------- Search (async, memory-light) ----------------
enum SortMode { relevance, seedersDesc, sizeDesc, sizeAsc, newest }
class SearchScreen extends StatefulWidget { const SearchScreen({super.key}); @override State<SearchScreen> createState()=>_SearchScreenState(); }
class _SearchScreenState extends State<SearchScreen> {
  final _controller=TextEditingController(); final List<TorrentResult> _results=[]; final Map<String,String?> _sourceStatus={};
  SourceGroup? _group; SortMode _sort=SortMode.relevance; bool _searching=false;
  int _generation=0; // stale-search guard: results from an older query are dropped, never rendered
  static const _maxResults=300; // hard cap so a huge swarm of rows can't grow memory without bound
  SearchService get _service { final sources=builtInSources(); for(final ix in settings.customIndexers){ if((ix['url']??'').isNotEmpty) sources.add(CustomFeedSource(ix['name']!, ix['url']!)); } return SearchService(sources); }

  Future<void> _run(String q) async {
    final direct=parseInput(q); if(direct!=null){ _showDirectAdd(direct); return; }
    final gen=++_generation;
    setState((){ _searching=true; _results.clear(); _sourceStatus.clear(); });
    final all=<TorrentResult>[];
    await for(final outcome in _service.search(q, group:_group)){
      if(!mounted || gen!=_generation) return; // a newer search owns the screen now
      all.addAll(outcome.results);
      // One rebuild per *source*, not per result — and the ListView below is lazy
      // (builder), so off-screen rows are never built. That's the memory saving.
      setState((){ _sourceStatus[outcome.source.label]=outcome.error; _results..clear()..addAll(_applySort(dedupeResults(all)).take(_maxResults)); });
    }
    if(mounted && gen==_generation) setState(()=>_searching=false);
  }
  List<TorrentResult> _applySort(List<TorrentResult> l){
    var out = settings.aliveOnly ? l.where((r)=> r.seeders>0 || !(sourceReportsHealth[r.source]??true)).toList() : l;
    switch(_sort){ case SortMode.relevance: return defaultOrder(out); case SortMode.seedersDesc: out.sort((a,b)=>b.seeders.compareTo(a.seeders)); return out;
      case SortMode.sizeDesc: out.sort((a,b)=>b.sizeBytes.compareTo(a.sizeBytes)); return out; case SortMode.sizeAsc: out.sort((a,b)=>a.sizeBytes.compareTo(b.sizeBytes)); return out;
      case SortMode.newest: out.sort((a,b)=>(b.added??0).compareTo(a.added??0)); return out; }
  }
  void _showDirectAdd(ParsedMagnet p){
    showModalBottomSheet(context:context, builder:(_)=>Padding(padding:const EdgeInsets.all(24), child: Column(mainAxisSize:MainAxisSize.min, crossAxisAlignment:CrossAxisAlignment.start, children:[
      const Text('Magnet / infohash detected', style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)), const SizedBox(height:8), Text(p.name, maxLines:2, overflow:TextOverflow.ellipsis), const SizedBox(height:16),
      FilledButton.icon(onPressed:() async { await queue.addMagnet(p.magnet,p.name,p.infoHash,dir:settings.downloadDir); if(mounted){ Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Download started — see Downloads'))); } }, icon:const Icon(Icons.download), label:const Text('Download')),
    ])));
  }
  Future<void> _pickTorrentFile() async {
    // file_picker 13: pickFiles returns List<PlatformFile> directly, no withData;
    // read the .torrent bytes from the picked file's path instead.
    final picked=await FilePicker.pickFiles(type:FileType.custom, allowedExtensions:['torrent']);
    if(picked.isEmpty) return; final path=picked.first.path; if(path==null) return;
    final bytes=await File(path).readAsBytes(); final info=parseTorrentFile(bytes);
    if(info==null){ if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not read that .torrent file'))); return; }
    await queue.addTorrentFile(path, info.name, info.infoHash, dir:settings.downloadDir);
    if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Added ${info.name}')));
  }
  @override void dispose(){ _generation++; _controller.dispose(); super.dispose(); }

  @override Widget build(BuildContext context){
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4), child: Row(children:[ const Text(appName, style:TextStyle(fontSize:22,fontWeight:FontWeight.w800,letterSpacing:.5)), const Spacer(),
        IconButton(icon:const Icon(Icons.file_open_outlined), tooltip:'Open a .torrent file', onPressed:_pickTorrentFile),
        IconButton(icon:const Icon(Icons.help_outline), tooltip:'Help', onPressed:()=>showDialog(context:context, builder:(_)=>const _HelpDialog())) ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:8), child: SearchBar(controller:_controller, hintText:'Search, paste a magnet, or a bare infohash…', leading:const Icon(Icons.search), trailing:[ if(_searching) const Padding(padding:EdgeInsets.all(10), child:SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2))) ], onSubmitted:_run)),
      SingleChildScrollView(scrollDirection:Axis.horizontal, padding:const EdgeInsets.symmetric(horizontal:16), child: Row(children:[
        FilterChip(label:const Text('All'), selected:_group==null, onSelected:(_)=>setState(()=>_group=null)),
        for(final g in SourceGroup.values) Padding(padding:const EdgeInsets.only(left:8), child: FilterChip(label:Text(g.label), selected:_group==g, onSelected:(_)=>setState(()=>_group=g))),
        const SizedBox(width:8),
        PopupMenuButton<SortMode>(initialValue:_sort, onSelected:(v)=>setState((){ _sort=v; _results..clear()..addAll(_applySort(_results)); }), child: Chip(avatar:const Icon(Icons.sort,size:16), label:Text(_sort.name)), itemBuilder:(_)=>SortMode.values.map((v)=>PopupMenuItem(value:v,child:Text(v.name))).toList()),
      ])),
      if(_sourceStatus.isNotEmpty) Padding(padding:const EdgeInsets.fromLTRB(16,8,16,0), child: Wrap(spacing:6, runSpacing:4, children:_sourceStatus.entries.map((e)=>Chip(visualDensity:VisualDensity.compact, avatar:Icon(e.value==null?Icons.check_circle:Icons.cloud_off, size:14, color:e.value==null?TorlinkColors.good:TorlinkColors.bad), label:Text(e.key, style:const TextStyle(fontSize:11)))).toList())),
      Expanded(child: _searching && _results.isEmpty
        ? const SkeletonList() // skeleton while the first sources are still answering
        : _results.isEmpty
          ? Center(child: Padding(padding:const EdgeInsets.all(32), child: Text('Press Enter on an empty search to browse the curated library.\n\nGames · FitGirl only\nMovies · YTS, TPB, BitTorrented\nTV · EZTV, TPB, BitTorrented\nAnime · Nyaa, SubsPlease', textAlign:TextAlign.center, style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.6), height:1.6))))
          : ListView.builder(padding:const EdgeInsets.all(12), itemCount:_results.length, cacheExtent:300, itemBuilder:(_,i)=>_ResultCard(result:_results[i], dir:settings.downloadDir))),
    ]);
  }
}

class _ResultCard extends StatelessWidget { final TorrentResult result; final String dir; const _ResultCard({required this.result, required this.dir});
  bool get _isVideo => result.source!='fitgirl';
  @override Widget build(BuildContext context){ final tag=sourceTags[result.source]??(result.source.toUpperCase().substring(0, result.source.length>4?4:result.source.length), 0xFFB9A7E6);
    return Card(child: ListTile(
      title: Text(result.name, maxLines:2, overflow:TextOverflow.ellipsis),
      subtitle: Padding(padding:const EdgeInsets.only(top:6), child: Wrap(spacing:10, children:[
        _pill(tag.$1, Color(tag.$2)), Text(formatBytes(result.sizeBytes)), Row(mainAxisSize:MainAxisSize.min, children:[const Icon(Icons.arrow_upward,size:13,color:TorlinkColors.good), Text(' ${result.seeders}')]), Row(mainAxisSize:MainAxisSize.min, children:[const Icon(Icons.arrow_downward,size:13,color:TorlinkColors.warn), Text(' ${result.leechers}')]), if(formatAge(result.added).isNotEmpty) Text(formatAge(result.added)) ])),
      trailing: Wrap(spacing:2, children:[
        if(_isVideo) IconButton(icon:const Icon(Icons.play_circle_fill, color:TorlinkColors.accent), tooltip:'Direct Stream', onPressed:()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>StreamScreen(result:result)))),
        IconButton(icon:Icon(queue.contains(result.infoHash)?Icons.check:Icons.download), tooltip:'Download', onPressed:() async { await queue.add(result, dir:dir); if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Download started — see Downloads'))); }),
      ]),
      onTap:()=>showModalBottomSheet(context:context, isScrollControlled:true, builder:(_)=>_DetailSheet(result:result, dir:dir)),
    )); }
  Widget _pill(String t, Color c)=>Container(padding:const EdgeInsets.symmetric(horizontal:6,vertical:2), decoration:BoxDecoration(color:c.withOpacity(.18), borderRadius:BorderRadius.circular(6)), child:Text(t, style:TextStyle(color:c, fontSize:11, fontWeight:FontWeight.bold)));
}

class _DetailSheet extends StatelessWidget { final TorrentResult result; final String dir; const _DetailSheet({required this.result, required this.dir});
  @override Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.all(24), child: Column(mainAxisSize:MainAxisSize.min, crossAxisAlignment:CrossAxisAlignment.start, children:[
    Text(result.name, style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)), const SizedBox(height:12),
    Text('Size ${formatBytes(result.sizeBytes)}  ·  Seeders ${result.seeders}  ·  Leechers ${result.leechers}${result.numFiles!=null?'  ·  ${result.numFiles} files':''}\nHash ${result.infoHash}', style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.65), height:1.5)),
    const SizedBox(height:20),
    Row(children:[
      FilledButton.icon(onPressed:()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>StreamScreen(result:result))), icon:const Icon(Icons.play_arrow), label:const Text('Direct Stream')),
      const SizedBox(width:8),
      FilledButton.tonalIcon(onPressed:() async { await queue.add(result, dir:dir); if(context.mounted) Navigator.pop(context); }, icon:const Icon(Icons.download), label:const Text('Download')),
    ]),
    const SizedBox(height:8),
    Wrap(spacing:8, children:[
      OutlinedButton.icon(onPressed:(){ Clipboard.setData(ClipboardData(text:result.magnet)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Magnet copied'))); }, icon:const Icon(Icons.copy), label:const Text('Copy magnet')),
      OutlinedButton.icon(onPressed:()=>SharePlus.instance.share(ShareParams(text:result.magnet, subject:result.name)), icon:const Icon(Icons.share), label:const Text('Share')),
    ])]));
}

// ---------------- Downloads / Seeding ----------------
class DownloadsScreen extends StatelessWidget { const DownloadsScreen({super.key});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:queue, builder:(_,__) {
    final items=queue.active;
    return Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ const Padding(padding:EdgeInsets.all(16), child:Text('Downloads', style:TextStyle(fontSize:22,fontWeight:FontWeight.bold))),
      if(items.isEmpty) const Expanded(child:Center(child:Text('Nothing downloading yet.\nYour torrent client downloads into\nmainali_roll/downloads; real progress\nfrom the files on disk shows here.', textAlign:TextAlign.center, style:TextStyle(height:1.6))))
      else Expanded(child:ListView.builder(itemCount:items.length, itemBuilder:(_,i)=>_DownloadTile(item:items[i]))) ]); }); }
class SeedingScreen extends StatelessWidget { const SeedingScreen({super.key});
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:queue, builder:(_,__) {
    final items=queue.completed;
    return Column(crossAxisAlignment:CrossAxisAlignment.start, children:[ const Padding(padding:EdgeInsets.all(16), child:Text('Seeding', style:TextStyle(fontSize:22,fontWeight:FontWeight.bold))),
      const Padding(padding:EdgeInsets.symmetric(horizontal:16), child:Text('Finished downloads seed from your torrent client — that is what keeps the network alive.')),
      if(items.isEmpty) const Expanded(child:Center(child:Text('Nothing finished yet.')))
      else Expanded(child:ListView.builder(itemCount:items.length, itemBuilder:(_,i)=>ListTile(title:Text(items[i].name, maxLines:2, overflow:TextOverflow.ellipsis), subtitle:Text(formatBytes(items[i].totalBytes)), trailing:IconButton(icon:const Icon(Icons.delete_outline), onPressed:()=>queue.remove(items[i]))))) ]); }); }
String _dlStats(DownloadItem i){ final pct=(i.progress*100).toStringAsFixed(1); final base='$pct% · ${formatBytes(i.downloadedBytes)} / ${formatBytes(i.totalBytes)}';
  if(i.status==DownloadStatus.downloading && i.downloadedBytes==0) return 'Waiting for the client — no bytes on disk yet. Is the client saving to mainali_roll/downloads?';
  return switch(i.status){ DownloadStatus.downloading=>'$base · ${formatBytes(i.speed.round())}/s on disk', DownloadStatus.paused=>'$base · paused', DownloadStatus.failed=>'failed', DownloadStatus.completed=>'completed · ${formatBytes(i.totalBytes)}', _=>'$base · ${i.status.name}' }; }
class _DownloadTile extends StatelessWidget { final DownloadItem item; const _DownloadTile({required this.item});
  Future<void> _confirmDelete(BuildContext context) async {
    final go=await showDialog<bool>(context:context, builder:(_)=>AlertDialog(
      title:const Text('Remove download?'),
      content:Text('Remove "${item.name}" from Downloads?\n\nFiles already downloaded stay in mainali_roll/downloads — only the list entry and the transfer are removed.'),
      actions:[ TextButton(onPressed:()=>Navigator.pop(context,false), child:const Text('Cancel')),
                FilledButton(onPressed:()=>Navigator.pop(context,true), style:FilledButton.styleFrom(backgroundColor:Theme.of(context).colorScheme.error), child:const Text('Remove')) ]));
    if(go==true) await queue.remove(item);
  }
  @override Widget build(BuildContext context){ final cs=Theme.of(context).colorScheme; final pct=(item.progress*100).toStringAsFixed(1);
    return Card(margin:const EdgeInsets.symmetric(horizontal:12,vertical:6), child:Padding(padding:const EdgeInsets.fromLTRB(16,12,16,12), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
      Row(crossAxisAlignment:CrossAxisAlignment.start, children:[
        Expanded(child:Text(item.name, maxLines:2, overflow:TextOverflow.ellipsis, style:const TextStyle(fontWeight:FontWeight.w600, fontSize:15))),
        if(item.status==DownloadStatus.downloading||item.status==DownloadStatus.queued) IconButton(icon:const Icon(Icons.open_in_new), tooltip:'Open in torrent client', onPressed:()=>queue.openInClient(item)),
        if(item.status==DownloadStatus.paused||item.status==DownloadStatus.failed) IconButton(icon:const Icon(Icons.play_circle_outline), tooltip:'Resume in client', onPressed:()=>queue.resume(item)),
        IconButton(icon:const Icon(Icons.delete_outline), tooltip:'Remove', onPressed:()=>_confirmDelete(context)),
      ]),
      const SizedBox(height:4),
      Row(children:[ Text('$pct%', style:TextStyle(fontSize:20, fontWeight:FontWeight.w800, color:cs.primary)), const SizedBox(width:10),
        Text(item.status.name, style:TextStyle(color:cs.onSurfaceVariant)) ]),
      const SizedBox(height:8),
      ClipRRect(borderRadius:BorderRadius.circular(4), child:LinearProgressIndicator(value:item.totalBytes>0?item.progress.clamp(0,1):null, minHeight:8, backgroundColor:cs.surfaceContainerHighest, color:cs.primary)),
      const SizedBox(height:8),
      Text(item.error??_dlStats(item), style:TextStyle(color:item.error!=null?cs.error:cs.onSurfaceVariant, fontSize:13)),
    ]))); }
}

// ---------------- Settings ----------------
class SettingsScreen extends StatefulWidget { const SettingsScreen({super.key}); @override State<SettingsScreen> createState()=>_SettingsScreenState(); }
class _SettingsScreenState extends State<SettingsScreen> { late final _dir=TextEditingController(text:settings.downloadDir); late final _name=TextEditingController(); late final _url=TextEditingController();
  String _basePath='…'; int _cacheBytes=0;
  @override void initState(){ super.initState(); _refreshStorage(); }
  Future<void> _refreshStorage() async { final base=await storageService.basePath(); final used=await CacheManager.folderBytes(await storageService.streamCache()); if(mounted) setState((){ _basePath=base; _cacheBytes=used; }); }
  Future<void> _pickStorageRoot() async { final picked=await FilePicker.getDirectoryPath(); if(picked==null) return;
    settings.storageRoot=picked; await settings.save(); storageService.setCustomRoot(picked); await storageService.base(); _refreshStorage(); }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:settings, builder:(_,__)=>ListView(padding:const EdgeInsets.all(16), children:[
    const Text('Settings', style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)), const SizedBox(height:16),

    const Text('Appearance', style:TextStyle(fontWeight:FontWeight.bold, fontSize:16)), const SizedBox(height:8),
    SegmentedButton<String>(segments:const [ButtonSegment(value:'dark',icon:Icon(Icons.dark_mode),label:Text('Dark')), ButtonSegment(value:'light',icon:Icon(Icons.light_mode),label:Text('Light')), ButtonSegment(value:'system',icon:Icon(Icons.brightness_auto),label:Text('System'))],
      selected:{settings.themeChoice}, onSelectionChanged:(s) async { settings.themeChoice=s.first; await settings.save(); }),
    const Divider(height:32),

    const Text('Storage', style:TextStyle(fontWeight:FontWeight.bold, fontSize:16)), const SizedBox(height:4),
    ListTile(contentPadding:EdgeInsets.zero, title:const Text('App data folder'), subtitle:Text('$_basePath\nDownloads, stream cache and app data all live here. Default: mainali_roll on local storage.'), trailing:const Icon(Icons.folder)),
    Wrap(spacing:8, children:[
      OutlinedButton.icon(onPressed:_pickStorageRoot, icon:const Icon(Icons.folder_open), label:const Text('Change location')),
      if(settings.storageRoot.isNotEmpty) OutlinedButton.icon(onPressed:() async { settings.storageRoot=''; await settings.save(); storageService.setCustomRoot(''); await storageService.base(); _refreshStorage(); }, icon:const Icon(Icons.restore), label:const Text('Reset to mainali_roll')),
    ]),
    const SizedBox(height:8),
    TextField(controller:_dir, decoration:const InputDecoration(labelText:'Download folder label (for your client)', border:OutlineInputBorder()), onSubmitted:(v) async { settings.downloadDir=v; await settings.save(); }),
    const Divider(height:32),

    const Text('Streaming cache', style:TextStyle(fontWeight:FontWeight.bold, fontSize:16)), const SizedBox(height:4),
    Text('Forward cache — how much ahead of where you are watching gets buffered. Back cache — how much behind is kept for seeking back. Now using ${formatBytes(_cacheBytes)} of ${settings.totalCacheMb} MB.', style:TextStyle(color:Theme.of(context).colorScheme.onSurface.withOpacity(.65))),
    const SizedBox(height:8),
    Text('Forward: ${settings.forwardCacheMb} MB'),
    Slider(value:settings.forwardCacheMb.toDouble(), min:32, max:1024, divisions:31, label:'${settings.forwardCacheMb} MB', onChanged:(v)=>setState(()=>settings.forwardCacheMb=v.round()), onChangeEnd:(_) async { await settings.save(); await CacheManager.enforceLimit(await storageService.streamCache(), settings.totalCacheMb); _refreshStorage(); }),
    Text('Back: ${settings.backCacheMb} MB'),
    Slider(value:settings.backCacheMb.toDouble(), min:0, max:512, divisions:32, label:'${settings.backCacheMb} MB', onChanged:(v)=>setState(()=>settings.backCacheMb=v.round()), onChangeEnd:(_) async { await settings.save(); await CacheManager.enforceLimit(await storageService.streamCache(), settings.totalCacheMb); _refreshStorage(); }),
    Wrap(spacing:8, children:[
      OutlinedButton.icon(onPressed:() async { settings.forwardCacheMb=256; settings.backCacheMb=124; await settings.save(); setState((){}); }, icon:const Icon(Icons.restore), label:const Text('Reset defaults (256 / 124)')),
      OutlinedButton.icon(onPressed:() async { final freed=await CacheManager.clear(await storageService.streamCache()); _refreshStorage(); if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cleared ${formatBytes(freed)} of stream cache'))); }, icon:const Icon(Icons.delete_sweep), label:const Text('Clear stream cache')),
    ]),
    SwitchListTile(contentPadding:EdgeInsets.zero, title:const Text('Auto-open VLC'), subtitle:const Text('When VLC is installed, streams open in VLC automatically. If VLC is missing, you are asked to choose a player.'), value:settings.autoOpenVlc, onChanged:(v) async { settings.autoOpenVlc=v; await settings.save(); }),
    const Divider(height:32),

    SwitchListTile(contentPadding:EdgeInsets.zero, title:const Text('Alive only'), subtitle:const Text('Hide results with 0 seeders — never hides sources that report no swarm data'), value:settings.aliveOnly, onChanged:(v) async { settings.aliveOnly=v; await settings.save(); }),
    const Divider(height:32),
    const Text('Custom indexers', style:TextStyle(fontWeight:FontWeight.bold, fontSize:16)),
    const Text('Any RSS/Atom search feed. Use {query} in the URL — same idea as config.json in the terminal app.'),
    for(final ix in settings.customIndexers) ListTile(contentPadding:EdgeInsets.zero, title:Text(ix['name']!), subtitle:Text(ix['url']!, maxLines:1, overflow:TextOverflow.ellipsis), trailing:IconButton(icon:const Icon(Icons.delete_outline), onPressed:() async { settings.customIndexers.remove(ix); await settings.save(); })),
    TextField(controller:_name, decoration:const InputDecoration(labelText:'Indexer name')), TextField(controller:_url, decoration:const InputDecoration(labelText:'URL with {query}')),
    const SizedBox(height:8), FilledButton(onPressed:() async { if(_name.text.isNotEmpty&&_url.text.contains('{query}')){ settings.customIndexers.add({'name':_name.text,'url':_url.text}); await settings.save(); _name.clear(); _url.clear(); } }, child:const Text('Add indexer')),
    const Divider(height:32),
    const ListTile(contentPadding:EdgeInsets.zero, title:Text('About'), subtitle:Text('MAINALI -ROLL 1.13.0 — a Flutter port of torlink by bairon (MIT). Your files stay on your device; nothing routes through a central server.')),
  ])); }
class _HelpDialog extends StatelessWidget { const _HelpDialog();
  @override Widget build(BuildContext context)=>AlertDialog(title:const Text('How it works'), content:const SingleChildScrollView(child:Text('SEARCH — results stream in source by source; an offline source never sinks the rest. Lists load lazily and old searches are cancelled, to save memory and battery.\n\nDIRECT STREAM — tap the play button on a video result. The client fetches pieces in playback order into mainali_roll/stream_cache, and the video opens in VLC automatically if VLC is installed — otherwise you pick a player. No waiting for the full download.\n\nDOWNLOADS — a real torrent client (LibreTorrent recommended) does the transfer into mainali_roll/downloads. This app measures the actual bytes on disk, so the Downloads tab shows a real progress bar and speed. Pause/resume live in the client — Android does not let one app control another.\n\nCACHE — Settings → Streaming cache sets how much is buffered forward (default 256 MB) and kept back (default 124 MB), and Clear stream cache frees it.\n\nSEEDING — finished downloads keep seeding from your torrent client until you stop them there. Even a few minutes helps the next person.', style:TextStyle(height:1.6))), actions:[TextButton(onPressed:()=>Navigator.pop(context), child:const Text('Close'))]); }

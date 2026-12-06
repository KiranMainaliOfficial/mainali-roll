import '../models/torrent_result.dart'; import '../sources/source.dart'; import '../sources/magnet.dart';
// Dedupe — port of ui/dedupe.ts: healthiest row wins, trackers / numFiles / added / link fold in from losers.
List<TorrentResult> dedupeResults(List<TorrentResult> list){
  final byHash=<String,TorrentResult>{};
  for(final r in list){ final ex=byHash[r.infoHash]; if(ex==null){ byHash[r.infoHash]=r; continue; }
    final win=r.seeders>ex.seeders?r:ex; final lost=identical(win,r)?ex:r;
    byHash[r.infoHash]=win.copyWith(magnet: win.magnet.isNotEmpty?mergeMagnetTrackers(win.magnet,[lost.magnet]):lost.magnet, numFiles:win.numFiles??lost.numFiles, added:win.added??lost.added, link:win.link??lost.link); }
  return byHash.values.toList();
}
List<TorrentResult> defaultOrder(List<TorrentResult> list){ final a=[...list]; a.sort((x,y){ if(y.seeders!=x.seeders) return y.seeders.compareTo(x.seeders); return (y.added??0).compareTo(x.added??0); }); return a; }

class SourceOutcome { final Source source; final List<TorrentResult> results; final String? error; const SourceOutcome(this.source,this.results,this.error); }
class SearchService {
  final List<Source> sources; SearchService(this.sources);
  // Fan-out like useConcurrentSearch: every source answers (or fails) independently; failures never sink the search.
  Stream<SourceOutcome> search(String query, {SourceGroup? group}) async* {
    final active = group==null ? sources : sources.where((s)=>s.groups.isEmpty||s.groups.contains(group)).toList();
    final futures = active.map((s) async { try{ return SourceOutcome(s, await s.search(query), null); }catch(e){ return SourceOutcome(s, const [], e.toString()); } }).toList();
    // Yield as each completes
    final pending=[...futures];
    while(pending.isNotEmpty){ final done=await Future.any(pending.map((f)=>f.then((v)=>(f,v)))); pending.remove(done.$1); yield done.$2; }
  }
}

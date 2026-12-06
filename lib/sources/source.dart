import 'package:http/http.dart' as http;
import '../models/torrent_result.dart';
const userAgent = 'torlink-mobile/1.12.0 (Flutter; port of torlink)';
abstract class Source {
  String get id; String get label; String get homepage; bool get reportsHealth; Set<SourceGroup> get groups;
  Future<List<TorrentResult>> search(String query);
}
Future<http.Response> getResilient(Uri uri) async {
  // Port of fetchResilient's spirit: browser-like UA, one retry on 5xx/network.
  Object? last;
  for (var attempt=0; attempt<2; attempt++) {
    try { final r=await http.get(uri, headers:{'User-Agent':userAgent,'Accept':'*/*'}).timeout(const Duration(seconds:20)); if(r.statusCode<500||attempt==1) return r; last=Exception('HTTP ${r.statusCode}'); }
    catch(e){ last=e; if(attempt==1) rethrow; }
  } throw last??Exception('unreachable');
}

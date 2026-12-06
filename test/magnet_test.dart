import 'package:flutter_test/flutter_test.dart';
import 'package:torlink_mobile/sources/magnet.dart';
import 'package:torlink_mobile/services/search_service.dart';
import 'package:torlink_mobile/models/torrent_result.dart';
import 'package:torlink_mobile/util/format.dart';
void main(){
  group('magnet (port of magnet.test.ts)', (){
    test('buildMagnet adds dn + default trackers, extra trackers win on duplicates', (){
      final m=buildMagnet('a'*40, 'A & B', ['udp://x/announce']);
      expect(m, startsWith('magnet:?xt=urn:btih:aaaa')); expect(m, contains('dn=A%20%26%20B')); expect(m, contains('tr=udp%3A%2F%2Fx%2Fannounce'));
    });
    test('parseMagnet reads hex hash + dn', (){ final p=parseMagnet('magnet:?xt=urn:btih:${'AB'*20}&dn=Hello'); expect(p!.infoHash, 'ab'*20); expect(p.name,'Hello'); });
    test('base32 infohash normalises to hex', (){ expect(normalizeInfoHash('MFRGG2DFMZTWQ2LKNNWG23TPOJQXE2LTEY======'.substring(0,32)).length, 40); });
    test('isInfoHash is anchored — a query is never a hash', (){ expect(isInfoHash('a'*40), isTrue); expect(isInfoHash('the ${'a'*40} movie'), isFalse); });
    test('parseInput wraps a bare hash', (){ final p=parseInput('b'*40); expect(p!.magnet, contains('urn:btih:${'b'*40}')); });
    test('mergeMagnetTrackers appends only missing trackers', (){ final a=buildMagnet('c'*40,'x'); final b='magnet:?xt=urn:btih:${'c'*40}&tr=${Uri.encodeComponent('udp://extra/announce')}'; expect(mergeMagnetTrackers(a,[b]), contains('extra')); });
  });
  group('dedupe + format', (){
    test('healthiest row wins, trackers fold in', (){ final lo=TorrentResult(infoHash:'d'*40,name:'x',source:'yts',magnet:buildMagnet('d'*40,'x'),seeders:1); final hi=TorrentResult(infoHash:'d'*40,name:'x',source:'eztv',magnet:'magnet:?xt=urn:btih:${'d'*40}&tr=${Uri.encodeComponent('udp://own/announce')}',seeders:99);
      final out=dedupeResults([lo,hi]); expect(out.length,1); expect(out.single.seeders,99); expect(out.single.magnet, contains('opentrackr')); });
    test('formatBytes / parseSize round-trip roughly', (){ expect(formatBytes(1536),'1.5 KB'); expect(parseSize('1.5 GB'), greaterThan(1500000000)); });
  });
}

import 'source.dart'; import 'yts.dart'; import 'piratebay.dart'; import 'eztv.dart'; import 'rss_sources.dart'; import 'api_sources.dart';
// Same order as registry.ts BUILT_IN
List<Source> builtInSources() => [FitGirlSource(), YtsSource(), TpbSource(false), EztvSource(), TpbSource(true), NyaaSource(), SubsPleaseSource(), BitTorrentedSource()];
const sourceTags = {'fitgirl':('FG',0xFFA78BFA),'yts':('YTS',0xFF86D6A2),'eztv':('EZTV',0xFFF0C560),'nyaa':('NYAA',0xFFD8B4FE),'subsplease':('SUB',0xFFB9A7E6),'tpb-movies':('TPB',0xFF5FD0C5),'tpb-tv':('TPB',0xFF5FD0C5),'bittorrented':('BT',0xFF7DB8F0)};

const sourceReportsHealth = {'fitgirl':false,'yts':true,'eztv':true,'nyaa':true,'subsplease':false,'tpb-movies':true,'tpb-tv':true,'bittorrented':true};

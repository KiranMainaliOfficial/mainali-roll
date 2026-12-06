enum SourceGroup { games, movies, tv, anime }
extension GroupLabel on SourceGroup { String get label => switch(this){SourceGroup.games=>'Games',SourceGroup.movies=>'Movies',SourceGroup.tv=>'TV',SourceGroup.anime=>'Anime'}; }

class TorrentResult {
  final String infoHash, name, source, magnet;
  final int sizeBytes, seeders, leechers;
  final int? numFiles, added; // unix seconds
  final String? link;
  final bool? healthKnown;
  const TorrentResult({required this.infoHash, required this.name, required this.source, required this.magnet, this.sizeBytes=0, this.seeders=0, this.leechers=0, this.numFiles, this.added, this.link, this.healthKnown});
  TorrentResult copyWith({String? magnet, int? seeders, int? numFiles, int? added, String? link}) => TorrentResult(infoHash: infoHash, name: name, source: source, magnet: magnet??this.magnet, sizeBytes: sizeBytes, seeders: seeders??this.seeders, leechers: leechers, numFiles: numFiles??this.numFiles, added: added??this.added, link: link??this.link, healthKnown: healthKnown);
}

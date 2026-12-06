import 'package:flutter/material.dart'; import 'package:shared_preferences/shared_preferences.dart';
// Port of config/config.ts + config/indexers.ts, plus MAINALI -ROLL mobile settings (v2)
class SettingsStore extends ChangeNotifier {
  String downloadDir='Downloads'; List<String> extraTrackers=[]; List<Map<String,String>> customIndexers=[]; bool aliveOnly=false;
  // v2 additions
  String themeChoice='dark';            // 'dark' | 'light' | 'system'
  int forwardCacheMb=256;               // streaming cache — ahead of the playhead (default 256 MB, as requested)
  int backCacheMb=124;                  // streaming cache — behind the playhead (default 124 MB, as requested)
  String storageRoot='';                // '' = default <shared storage>/mainali_roll
  bool autoOpenVlc=true;                // open VLC automatically when a stream is ready and VLC is installed
  ThemeMode get themeMode => switch(themeChoice){'light'=>ThemeMode.light,'system'=>ThemeMode.system,_=>ThemeMode.dark};
  int get totalCacheMb => forwardCacheMb + backCacheMb;
  Future<void> load() async { final p=await SharedPreferences.getInstance();
    downloadDir=p.getString('cfg.downloadDir')??'Downloads'; extraTrackers=p.getStringList('cfg.trackers')??[]; aliveOnly=p.getBool('cfg.aliveOnly')??false;
    themeChoice=p.getString('cfg.theme')??'dark'; forwardCacheMb=p.getInt('cfg.cacheForwardMb')??256; backCacheMb=p.getInt('cfg.cacheBackMb')??124;
    storageRoot=p.getString('cfg.storageRoot')??''; autoOpenVlc=p.getBool('cfg.autoOpenVlc')??true;
    customIndexers=(p.getStringList('cfg.indexers')??[]).map((s){ final i=s.indexOf('|'); return i<0?{'name':s,'url':''}:{'name':s.substring(0,i),'url':s.substring(i+1)}; }).toList(); notifyListeners(); }
  Future<void> save() async { final p=await SharedPreferences.getInstance();
    await p.setString('cfg.downloadDir',downloadDir); await p.setStringList('cfg.trackers',extraTrackers); await p.setBool('cfg.aliveOnly',aliveOnly);
    await p.setString('cfg.theme',themeChoice); await p.setInt('cfg.cacheForwardMb',forwardCacheMb); await p.setInt('cfg.cacheBackMb',backCacheMb);
    await p.setString('cfg.storageRoot',storageRoot); await p.setBool('cfg.autoOpenVlc',autoOpenVlc);
    await p.setStringList('cfg.indexers', customIndexers.map((e)=>'${e['name']}|${e['url']}').toList()); notifyListeners(); }
}

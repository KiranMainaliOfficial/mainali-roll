import 'package:android_intent_plus/android_intent.dart'; import 'package:external_app_launcher/external_app_launcher.dart';
/// External-player logic, exactly as requested:
///  - VLC installed  -> the video opens in VLC automatically, no prompt.
///  - VLC missing    -> the user is *prompted* to pick an external player (system chooser).
class PlayerLauncher {
  static const vlcPackage='org.videolan.vlc';
  static Future<bool> isVlcInstalled() async {
    try{ return await LaunchApp.isAppInstalled(androidPackageName: vlcPackage); }catch(_){ return false; }
  }
  /// Play a local file (or http stream URL) in VLC directly.
  static Future<bool> playInVlc(String target) async {
    try{
      final intent=AndroidIntent(action:'action_view', data: target.startsWith('http')||target.startsWith('file://') ? target : 'file://$target',
        type: target.endsWith('.mkv') ? 'video/x-matroska' : 'video/*', package: vlcPackage,
        flags: <int>[0x00000001 /* FLAG_GRANT_READ_URI_PERMISSION */, 0x10000000 /* FLAG_ACTIVITY_NEW_TASK */]);
      await intent.launch(); return true;
    }catch(_){ return false; }
  }
  /// System chooser: "Play with…" — used only when VLC is not installed.
  static Future<bool> playWithChooser(String target, {String title='Play with'}) async {
    try{
      final intent=AndroidIntent(action:'action_view', data: target.startsWith('http')||target.startsWith('file://') ? target : 'file://$target',
        type:'video/*', flags:<int>[0x00000001, 0x10000000]);
      await intent.launchChooser(title); return true;
    }catch(_){ return false; }
  }
  /// The one call the UI makes. Returns 'vlc' | 'chooser' | 'failed'.
  static Future<String> play(String target, {required bool autoVlc}) async {
    if(await isVlcInstalled()){
      if(autoVlc){ return await playInVlc(target) ? 'vlc' : 'failed'; }
      return await playInVlc(target) ? 'vlc' : 'failed';
    }
    return await playWithChooser(target) ? 'chooser' : 'failed';
  }
}

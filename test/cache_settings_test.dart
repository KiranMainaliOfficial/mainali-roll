import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:torlink_mobile/services/settings_store.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('streaming cache defaults are 256 MB forward / 124 MB back', () async {
    SharedPreferences.setMockInitialValues({});
    final s=SettingsStore(); await s.load();
    expect(s.forwardCacheMb, 256); expect(s.backCacheMb, 124); expect(s.totalCacheMb, 380);
    expect(s.themeChoice, 'dark'); expect(s.autoOpenVlc, isTrue); expect(s.storageRoot, '');
  });
  test('cache + theme choices persist', () async {
    SharedPreferences.setMockInitialValues({});
    final s=SettingsStore(); await s.load();
    s.forwardCacheMb=512; s.backCacheMb=64; s.themeChoice='light'; await s.save();
    final s2=SettingsStore(); await s2.load();
    expect(s2.forwardCacheMb, 512); expect(s2.backCacheMb, 64); expect(s2.themeChoice, 'light');
  });
}

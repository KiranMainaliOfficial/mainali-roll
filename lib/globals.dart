import 'services/download_queue.dart'; import 'services/settings_store.dart'; import 'services/storage_service.dart';
final queue = DownloadQueue();
final settings = SettingsStore();
Future<void> initGlobals() async {
  await Future.wait([queue.load(), settings.load()]);
  storageService.setCustomRoot(settings.storageRoot);
  try{ await storageService.base(); }catch(_){} // creates mainali_roll/ + subfolders; failure must not block startup
}

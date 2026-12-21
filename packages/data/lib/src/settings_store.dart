import 'package:shared_preferences/shared_preferences.dart';

/// Small user preferences.
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferencesWithCache _prefs;

  static Future<SettingsStore> open() async => SettingsStore(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {_theme, _activeEnv, _clipboardSeen, _wrapRaw}),
    ),
  );

  static const _theme = 'themeMode';
  static const _activeEnv = 'activeEnvironmentId';
  static const _clipboardSeen = 'lastClipboardCurlHash';
  static const _wrapRaw = 'wrapRaw';

  /// 'system' | 'light' | 'dark'
  String get themeMode => _prefs.getString(_theme) ?? 'system';
  Future<void> setThemeMode(String v) => _prefs.setString(_theme, v);

  String? get activeEnvironmentId => _prefs.getString(_activeEnv);
  Future<void> setActiveEnvironmentId(String? id) =>
      id == null ? _prefs.remove(_activeEnv) : _prefs.setString(_activeEnv, id);

  /// So the clipboard prompt only offers the same command once.
  int? get lastClipboardHash => _prefs.getInt(_clipboardSeen);
  Future<void> setLastClipboardHash(int v) => _prefs.setInt(_clipboardSeen, v);
}

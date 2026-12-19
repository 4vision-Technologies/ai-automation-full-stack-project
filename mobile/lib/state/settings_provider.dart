import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/api_factory.dart';
import '../data/api/studio_api.dart';
import '../data/mock/mock_store.dart';

/// App-wide runtime settings: which [StudioApi] is active and where the live
/// server lives. Persisted in [SharedPreferences].
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(
    this._prefs,
    this._mockStore, {
    String? initialMode,
  }) {
    _baseUrl = (_prefs.getString(baseUrlKey) ?? defaultBaseUrl).trim();
    _mode = ApiMode.parse(initialMode ?? _prefs.getString(modeKey));
    _api = createStudioApi(mode: _mode, baseUrl: _baseUrl, mockStore: _mockStore);
  }

  static const String modeKey = 'origyn.settings.mode';
  static const String baseUrlKey = 'origyn.settings.baseUrl';
  static const String defaultBaseUrl = 'http://localhost:8787';

  final SharedPreferences _prefs;
  final MockStore _mockStore;

  late ApiMode _mode;
  late String _baseUrl;
  late StudioApi _api;

  /// Bumped whenever the active API instance is replaced, so the workspace
  /// knows it has to reload from the new backend.
  final ValueNotifier<int> apiRevision = ValueNotifier<int>(0);

  ApiMode get mode => _mode;
  String get baseUrl => _baseUrl;
  StudioApi get api => _api;
  bool get isMock => _mode == ApiMode.mock;

  Future<void> setMode(ApiMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    _api = createStudioApi(mode: _mode, baseUrl: _baseUrl, mockStore: _mockStore);
    await _prefs.setString(modeKey, mode.key);
    apiRevision.value += 1;
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    final clean = value.trim().isEmpty ? defaultBaseUrl : value.trim();
    if (clean == _baseUrl) return;
    _baseUrl = clean;
    await _prefs.setString(baseUrlKey, clean);
    if (_mode == ApiMode.live) {
      _api = createStudioApi(mode: _mode, baseUrl: _baseUrl, mockStore: _mockStore);
      apiRevision.value += 1;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    apiRevision.dispose();
    super.dispose();
  }
}

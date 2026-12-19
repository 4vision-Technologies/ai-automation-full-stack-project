import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/errors.dart';
import '../data/api/studio_api.dart';
import '../data/models/models.dart';
import 'settings_provider.dart';

/// Loads the studio configuration + project library for the active API and
/// exposes project-level mutations (create, delete, reset demo data).
class WorkspaceProvider extends ChangeNotifier {
  WorkspaceProvider(SettingsProvider settings)
      : _api = settings.api,
        _revision = settings.apiRevision.value;

  StudioApi _api;
  int _revision;
  int _requestSeq = 0;
  bool _disposed = false;

  AppConfig? _config;
  List<ProjectSummary> _projects = const [];
  ProjectStats? _stats;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  AppConfig? get config => _config;
  List<ProjectSummary> get projects => _projects;
  ProjectStats? get stats => _stats;
  bool get loading => _loading;
  bool get refreshing => _refreshing;
  String? get error => _error;
  bool get isMock => _api.isMock;

  /// True once the config + library are loaded and usable.
  bool get isReady => _config != null && !_loading && _error == null;

  HealthStatus? get health => _config?.health;

  Future<void> initialize() => refresh(initial: true);

  /// Called by the provider wiring whenever settings swap the active API.
  void syncWith(SettingsProvider settings) {
    if (settings.apiRevision.value == _revision) return;
    _revision = settings.apiRevision.value;
    _api = settings.api;
    scheduleMicrotask(() => refresh(initial: true));
  }

  Future<void> refresh({bool initial = false, bool quiet = false}) async {
    if (_disposed) return;
    final seq = ++_requestSeq;
    if (!quiet) {
      if (initial) {
        _loading = true;
        _error = null;
      } else {
        _refreshing = true;
      }
      notifyListeners();
    }
    try {
      final api = _api;
      final config = await api.getConfig();
      final listing = await api.listProjects();
      if (seq != _requestSeq || _disposed) return;
      _config = config;
      _projects = listing.projects;
      _stats = listing.stats;
      _loading = false;
      _refreshing = false;
      _error = null;
      notifyListeners();
    } catch (failure) {
      if (seq != _requestSeq || _disposed) return;
      _refreshing = false;
      if (quiet) return;
      _loading = false;
      _error = errorMessage(failure);
      notifyListeners();
    }
  }

  /// Creates a project and returns it. Throws [ApiException] on failure so the
  /// caller can show the message inline.
  Future<Project> createProject(String url, {String title = ''}) async {
    final project = await _api.createProject(url, title: title);
    await refresh(quiet: true);
    return project;
  }

  /// Deletes a project; returns an error message, or null on success.
  Future<String?> deleteProject(String id) async {
    try {
      await _api.deleteProject(id);
      await refresh(quiet: true);
      return null;
    } catch (failure) {
      return errorMessage(failure);
    }
  }

  /// Restores seeded demo data (mock mode only). Returns an error message or
  /// null on success.
  Future<String?> resetWorkspace() async {
    try {
      await _api.resetWorkspace();
      await refresh(initial: true);
      return null;
    } catch (failure) {
      return errorMessage(failure);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

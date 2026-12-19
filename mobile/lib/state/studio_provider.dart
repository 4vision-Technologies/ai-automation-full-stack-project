import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/errors.dart';
import '../data/api/api_exception.dart';
import '../data/api/studio_api.dart';
import '../data/models/models.dart';
import 'settings_provider.dart';
import 'workspace_provider.dart';

/// Drives one project inside the 8-step studio: loading the project, running
/// engine actions, polling render jobs and deciding which step is visible.
class StudioProvider extends ChangeNotifier {
  StudioProvider(this._settings, this._workspace);

  SettingsProvider _settings;
  WorkspaceProvider _workspace;

  StudioApi get _api => _settings.api;

  Project? _project;
  StudioStep _step = StudioStep.reference;
  bool _loading = false;
  String? _loadError;
  String? _actionError;
  String? _busyAction;
  Job? _activeJob;
  int _session = 0;
  bool _disposed = false;
  String? _lastProjectId;

  Project? get project => _project;
  StudioStep get step => _step;
  bool get loading => _loading;
  String? get loadError => _loadError;
  String? get actionError => _actionError;
  String? get busyAction => _busyAction;
  Job? get activeJob => _activeJob;
  bool get busy => _busyAction != null;
  bool isBusy(String action) => _busyAction == action;

  /// Keeps the provider wired to the latest settings/workspace instances.
  void sync({required SettingsProvider settings, required WorkspaceProvider workspace}) {
    _settings = settings;
    _workspace = workspace;
  }

  /// Opens a project. [requestedStep] falls back to the natural next step when
  /// locked. [autoAnalyzeUrl] chains a reference analysis right after loading.
  Future<void> open(String projectId, {StudioStep? requestedStep, String? autoAnalyzeUrl}) async {
    final session = ++_session;
    _lastProjectId = projectId;
    _loading = true;
    _loadError = null;
    _actionError = null;
    _busyAction = null;
    _activeJob = null;
    _project = null;
    notifyListeners();

    try {
      final project = await _api.getProject(projectId);
      if (session != _session || _disposed) return;
      _project = project;
      _step = _resolveStep(project, requestedStep);
      _loading = false;
      notifyListeners();
    } catch (failure) {
      if (session != _session || _disposed) return;
      _loading = false;
      _loadError = errorMessage(failure);
      notifyListeners();
      return;
    }

    final url = autoAnalyzeUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      await analyzeReference(url);
    }
  }

  Future<void> retry() async {
    final id = _lastProjectId;
    if (id != null) await open(id);
  }

  /// Called when the studio screen is popped.
  void leave() {
    if (_disposed) return;
    _session += 1;
    _project = null;
    _step = StudioStep.reference;
    _loading = false;
    _loadError = null;
    _actionError = null;
    _busyAction = null;
    _activeJob = null;
    notifyListeners();
    unawaited(_workspace.refresh(quiet: true));
  }

  void goTo(StudioStep next) {
    final current = _project;
    if (current == null || _busyAction != null || next == _step) return;
    if (!current.isStepUnlocked(next)) return;
    _step = next;
    _actionError = null;
    notifyListeners();
  }

  void clearActionError() {
    if (_actionError == null) return;
    _actionError = null;
    notifyListeners();
  }

  /// Re-fetches the open project without changing the visible step. Used by
  /// the export library's refresh action.
  Future<void> refreshProject() async {
    final current = _project;
    if (current == null || _busyAction != null) return;
    final session = _session;
    try {
      final updated = await _api.getProject(current.id);
      if (session != _session || _disposed) return;
      _applyProject(updated, step: _step);
    } catch (failure) {
      if (session != _session || _disposed) return;
      _actionError = errorMessage(failure);
      notifyListeners();
    }
  }

  Future<bool> analyzeReference(String url) {
    return _runAction(
      'analyze',
      (id) => _api.analyzeProject(id, url),
      nextStep: StudioStep.dna,
    );
  }

  Future<bool> selectIdea({String? ideaId, String? customTopic}) {
    final isCustom = (customTopic ?? '').trim().isNotEmpty;
    return _runAction(
      isCustom ? 'customIdea' : 'selectIdea',
      (id) => _api.selectIdea(id, ideaId: ideaId, customTopic: customTopic),
      nextStep: StudioStep.character,
    );
  }

  Future<bool> uploadPortrait({
    required Uint8List bytes,
    required String mimeType,
    String fileName = 'character.jpg',
  }) {
    return _runAction(
      'upload',
      (id) async {
        final result = await _api.uploadCharacterImage(
          id,
          bytes: bytes,
          mimeType: mimeType,
          fileName: fileName,
        );
        return result.project;
      },
    );
  }

  Future<bool> saveCharacter(Character character) {
    return _runAction(
      'saveCharacter',
      (id) => _api.saveCharacter(id, character),
      nextStep: StudioStep.script,
    );
  }

  Future<bool> generateScript({String instruction = ''}) {
    return _runAction(
      'generateScript',
      (id) => _api.generateScript(id, instruction: instruction),
      nextStep: StudioStep.script,
    );
  }

  Future<bool> updateScript(Script script) {
    return _runAction('updateScript', (id) => _api.updateScript(id, script));
  }

  Future<bool> startProduction() {
    return _runAction(
      'production',
      (id) => _api.startProduction(id),
      nextStep: StudioStep.production,
    );
  }

  /// Renders the edited draft as a polled job and refreshes the project after.
  Future<bool> renderDraft(EditSettings settings) async {
    final current = _project;
    if (current == null || _busyAction != null) return false;
    final session = _session;
    _busyAction = 'renderDraft';
    _actionError = null;
    _activeJob = null;
    notifyListeners();
    try {
      final started = await _api.renderDraft(current.id, settings);
      final finished = await _pollJob(started, session);
      if (finished == null) return false;
      final updated = await _api.getProject(current.id);
      if (session != _session || _disposed) return false;
      _busyAction = null;
      _activeJob = null;
      _applyProject(updated, step: StudioStep.edit);
      unawaited(_workspace.refresh(quiet: true));
      return true;
    } catch (failure) {
      return _failAction(failure, session);
    }
  }

  /// Renders a platform export variant as a polled job.
  Future<bool> createExport({
    required String presetId,
    required String aspect,
    required String resolution,
  }) async {
    final current = _project;
    if (current == null || _busyAction != null) return false;
    final session = _session;
    _busyAction = 'export';
    _actionError = null;
    _activeJob = null;
    notifyListeners();
    try {
      final started = await _api.createExport(
        current.id,
        presetId: presetId,
        aspect: aspect,
        resolution: resolution,
      );
      final finished = await _pollJob(started.job, session);
      if (finished == null) return false;
      final updated = await _api.getProject(current.id);
      if (session != _session || _disposed) return false;
      _busyAction = null;
      _activeJob = null;
      _applyProject(updated, step: StudioStep.export);
      unawaited(_workspace.refresh(quiet: true));
      return true;
    } catch (failure) {
      return _failAction(failure, session);
    }
  }

  /* ------------------------------------------------------------------ */
  /* Internals                                                           */
  /* ------------------------------------------------------------------ */

  StudioStep _resolveStep(Project project, StudioStep? requested) {
    if (requested != null && project.isStepUnlocked(requested)) return requested;
    return project.nextStep;
  }

  void _applyProject(Project updated, {StudioStep? step}) {
    _project = updated;
    if (step != null && updated.isStepUnlocked(step)) {
      _step = step;
    } else if (!updated.isStepUnlocked(_step)) {
      _step = updated.nextStep;
    }
    notifyListeners();
  }

  Future<bool> _runAction(
    String action,
    Future<Project> Function(String projectId) task, {
    StudioStep? nextStep,
  }) async {
    final current = _project;
    if (current == null || _busyAction != null) return false;
    final session = _session;
    _busyAction = action;
    _actionError = null;
    notifyListeners();
    try {
      final updated = await task(current.id);
      if (session != _session || _disposed) return false;
      _busyAction = null;
      _applyProject(updated, step: nextStep);
      unawaited(_workspace.refresh(quiet: true));
      return true;
    } catch (failure) {
      return _failAction(failure, session);
    }
  }

  bool _failAction(Object failure, int session) {
    if (session != _session || _disposed) return false;
    _busyAction = null;
    _activeJob = null;
    _actionError = errorMessage(failure);
    notifyListeners();
    return false;
  }

  Future<Job?> _pollJob(Job initial, int session) async {
    var job = initial;
    _activeJob = job;
    if (!_disposed) notifyListeners();
    final interval = _api.isMock ? 220 : 650;
    for (var attempt = 0; attempt < 900; attempt++) {
      if (session != _session || _disposed) return null;
      if (job.status == JobStatus.done) return job;
      if (job.status == JobStatus.error) {
        throw ApiException(job.error ?? 'Render failed');
      }
      await Future<void>.delayed(Duration(milliseconds: interval));
      if (session != _session || _disposed) return null;
      job = await _api.getJob(job.id);
      if (session != _session || _disposed) return null;
      _activeJob = job;
      notifyListeners();
    }
    throw const ApiException('Render is taking too long. Check the studio again in a moment.');
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

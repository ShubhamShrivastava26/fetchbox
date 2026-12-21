import 'dart:async';
import 'dart:convert';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final class EditorState {
  const EditorState({required this.draft, this.urlError, this.jsonError, this.shake = 0, this.lastSavedAt});

  final RequestDraft draft;
  final String? urlError;
  final String? jsonError;

  /// Bumped to make the URL field shake.
  final int shake;
  final DateTime? lastSavedAt;

  EditorState copyWith({
    RequestDraft? draft,
    String? Function()? urlError,
    String? Function()? jsonError,
    int? shake,
    DateTime? lastSavedAt,
  }) => EditorState(
    draft: draft ?? this.draft,
    urlError: urlError != null ? urlError() : this.urlError,
    jsonError: jsonError != null ? jsonError() : this.jsonError,
    shake: shake ?? this.shake,
    lastSavedAt: lastSavedAt ?? this.lastSavedAt,
  );
}

/// Holds the draft and keeps the URL and params in sync in one place.
/// Edits autosave after 500 ms, so nothing is ever "unsaved".
class RequestEditorCubit extends Cubit<EditorState> {
  RequestEditorCubit(this._repo, RequestDraft initial, {bool persistOnEdit = true})
    : _persist = persistOnEdit,
      _savedSnapshot = initial.saved ? initial : null,
      super(EditorState(draft: initial, jsonError: _jsonErrorOf(initial.body)));

  final FetchboxRepository _repo;
  bool _persist;
  RequestDraft? _savedSnapshot;
  Timer? _saveTimer;
  Timer? _jsonTimer;

  RequestDraft get draft => state.draft;

  void _update(RequestDraft d, {bool clearUrlError = false}) {
    emit(state.copyWith(draft: d, urlError: clearUrlError ? () => null : null));
    _scheduleSave();
  }

  void _scheduleSave() {
    if (!_persist) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), flush);
  }

  /// Writes now if anything changed since the last save.
  Future<void> flush() async {
    _saveTimer?.cancel();
    final d = state.draft;
    if (!_persist) return;
    if (_savedSnapshot != null && d.sameContentAs(_savedSnapshot!)) return;
    if (!d.saved && d.url.trim().isEmpty && d.name.trim().isEmpty) return; // untouched new request
    final toSave = d.copyWith(saved: true);
    await _repo.saveRequest(toSave);
    _savedSnapshot = toSave;
    if (!isClosed) emit(state.copyWith(draft: state.draft.copyWith(saved: true), lastSavedAt: DateTime.now()));
  }

  /// Opening from History: edits start persisting only once the user
  /// changes something.
  void enablePersistence() => _persist = true;

  void setName(String v) => _update(draft.copyWith(name: v));

  void setMethod(HttpMethod m) => _update(draft.copyWith(method: m));

  void setUrl(String url) {
    final fromUrl = parseQueryParams(url);
    _update(draft.copyWith(url: url, params: mergeParams(fromUrl, draft.params)), clearUrlError: true);
  }

  void setParams(List<KeyValue> params) {
    _update(draft.copyWith(params: params, url: urlWithParams(draft.url, params)), clearUrlError: true);
  }

  void setHeaders(List<KeyValue> headers) => _update(draft.copyWith(headers: headers));

  void setBody(RequestBody body) {
    _update(draft.copyWith(body: body));
    _jsonTimer?.cancel();
    if (body is JsonBody) {
      _jsonTimer = Timer(const Duration(milliseconds: 350), () {
        if (!isClosed) emit(state.copyWith(jsonError: () => _jsonErrorOf(state.draft.body)));
      });
    } else if (state.jsonError != null) {
      emit(state.copyWith(jsonError: () => null));
    }
  }

  void setAuth(Auth auth) => _update(draft.copyWith(auth: auth));

  void setSettings(RequestSettings s) => _update(draft.copyWith(settings: s));

  void moveTo({String? collectionId, String? folderId}) =>
      _update(draft.copyWith(collectionId: () => collectionId, folderId: () => folderId));

  void togglePinned() => _update(draft.copyWith(pinned: !draft.pinned));

  /// Formats the JSON body (keeps `{{vars}}` intact by leaving invalid JSON).
  bool formatJson() {
    final body = draft.body;
    if (body is! JsonBody) return false;
    final probe = validateJsonBody(body.text);
    if (probe != null) return false;
    final pretty = prettyJsonPreservingVars(body.text);
    if (pretty == body.text) return false;
    setBody(JsonBody(pretty));
    return true;
  }

  /// Validates before sending. On failure the URL field shakes and the
  /// message slides in under it.
  ResolveResult validate(VariableResolver resolver) {
    final result = resolver.resolve(draft);
    switch (result) {
      case Unresolvable(:final message):
        emit(state.copyWith(urlError: () => message, shake: state.shake + 1));
      case Resolved():
        final jsonErr = _jsonErrorOf(draft.body);
        if (jsonErr != null) {
          emit(state.copyWith(jsonError: () => jsonErr, shake: state.shake + 1));
          return Unresolvable(urlError: 'Body is not valid JSON: $jsonErr');
        }
        if (state.urlError != null) emit(state.copyWith(urlError: () => null));
    }
    return result;
  }

  static String? _jsonErrorOf(RequestBody body) => body is JsonBody ? validateJsonBody(body.text) : null;

  @override
  Future<void> close() async {
    _jsonTimer?.cancel();
    await flush();
    return super.close();
  }
}

/// Pretty-prints JSON that may contain bare `{{vars}}` as values.
String prettyJsonPreservingVars(String text) {
  final placeholders = <String, String>{};
  var i = 0;
  final probe = text.replaceAllMapped(variablePattern, (m) {
    final key = '"__fbvar_${i++}__"';
    placeholders[key] = m.group(0)!;
    return key;
  });
  try {
    final pretty = const JsonEncoder.withIndent('  ').convert(jsonDecode(probe));
    var out = pretty;
    placeholders.forEach((k, v) => out = out.replaceAll(k, v));
    return out;
  } on FormatException {
    return text;
  }
}

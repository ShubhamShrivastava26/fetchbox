import 'package:core_model/src/auth.dart';
import 'package:core_model/src/http_method.dart';
import 'package:core_model/src/key_value.dart';
import 'package:core_model/src/request_body.dart';
import 'package:meta/meta.dart';

/// Per-request network settings.
@immutable
final class RequestSettings {
  const RequestSettings({this.timeoutMs = 30000, this.followRedirects = true, this.trustSelfSigned = false});

  factory RequestSettings.fromJson(Map<String, Object?> json) => RequestSettings(
    timeoutMs: json['timeout'] as int? ?? 30000,
    followRedirects: json['redirects'] as bool? ?? true,
    trustSelfSigned: json['selfSigned'] as bool? ?? false,
  );

  final int timeoutMs;
  final bool followRedirects;

  /// Local development only: accept any TLS certificate.
  final bool trustSelfSigned;

  RequestSettings copyWith({int? timeoutMs, bool? followRedirects, bool? trustSelfSigned}) => RequestSettings(
    timeoutMs: timeoutMs ?? this.timeoutMs,
    followRedirects: followRedirects ?? this.followRedirects,
    trustSelfSigned: trustSelfSigned ?? this.trustSelfSigned,
  );

  Map<String, Object?> toJson() => {'timeout': timeoutMs, 'redirects': followRedirects, 'selfSigned': trustSelfSigned};

  @override
  bool operator ==(Object other) =>
      other is RequestSettings &&
      other.timeoutMs == timeoutMs &&
      other.followRedirects == followRedirects &&
      other.trustSelfSigned == trustSelfSigned;

  @override
  int get hashCode => Object.hash(timeoutMs, followRedirects, trustSelfSigned);
}

/// A request as the user edits it: may hold unresolved `{{variables}}`.
///
/// The URL is the single source of truth for the query string; [params]
/// mirrors it and the editor keeps the two in sync.
@immutable
final class RequestDraft {
  const RequestDraft({
    required this.id,
    this.name = '',
    this.method = HttpMethod.get,
    this.url = '',
    this.params = const [],
    this.headers = const [],
    this.body = const NoBody(),
    this.auth = const NoAuth(),
    this.settings = const RequestSettings(),
    this.collectionId,
    this.folderId,
    this.pinned = false,
    this.saved = false,
    this.sortOrder = 0,
    this.updatedAt,
  });

  factory RequestDraft.fromJson(Map<String, Object?> json) => RequestDraft(
    id: json['id']! as String,
    name: json['name'] as String? ?? '',
    method: HttpMethod.parse(json['method'] as String? ?? 'GET'),
    url: json['url'] as String? ?? '',
    params: _kvList(json['params']),
    headers: _kvList(json['headers']),
    body: RequestBody.fromJson((json['body'] as Map? ?? const {}).cast<String, Object?>()),
    auth: Auth.fromJson((json['auth'] as Map? ?? const {}).cast<String, Object?>()),
    settings: RequestSettings.fromJson((json['settings'] as Map? ?? const {}).cast<String, Object?>()),
    collectionId: json['collectionId'] as String?,
    folderId: json['folderId'] as String?,
    pinned: json['pinned'] as bool? ?? false,
    saved: json['saved'] as bool? ?? false,
  );

  final String id;
  final String name;
  final HttpMethod method;
  final String url;
  final List<KeyValue> params;
  final List<KeyValue> headers;
  final RequestBody body;
  final Auth auth;
  final RequestSettings settings;
  final String? collectionId;
  final String? folderId;
  final bool pinned;

  /// False for scratch requests that only live in history.
  final bool saved;
  final int sortOrder;
  final DateTime? updatedAt;

  /// Name to show in lists: the explicit name, else the URL's path.
  String get displayName {
    if (name.trim().isNotEmpty) return name.trim();
    final u = url.trim();
    if (u.isEmpty) return 'Untitled request';
    final noScheme = u.replaceFirst(RegExp('^[a-zA-Z]+://'), '');
    final slash = noScheme.indexOf('/');
    if (slash < 0) return noScheme;
    final path = noScheme.substring(slash).split('?').first;
    return path.isEmpty || path == '/' ? noScheme.split('/').first : path;
  }

  /// Host for secondary text, or the raw URL if it cannot be parsed.
  String get host {
    final u = url.trim().replaceFirst(RegExp('^[a-zA-Z]+://'), '');
    final end = u.indexOf(RegExp('[/?#]'));
    return end < 0 ? u : u.substring(0, end);
  }

  RequestDraft copyWith({
    String? name,
    HttpMethod? method,
    String? url,
    List<KeyValue>? params,
    List<KeyValue>? headers,
    RequestBody? body,
    Auth? auth,
    RequestSettings? settings,
    String? Function()? collectionId,
    String? Function()? folderId,
    bool? pinned,
    bool? saved,
    int? sortOrder,
    DateTime? updatedAt,
    String? id,
  }) => RequestDraft(
    id: id ?? this.id,
    name: name ?? this.name,
    method: method ?? this.method,
    url: url ?? this.url,
    params: params ?? this.params,
    headers: headers ?? this.headers,
    body: body ?? this.body,
    auth: auth ?? this.auth,
    settings: settings ?? this.settings,
    collectionId: collectionId != null ? collectionId() : this.collectionId,
    folderId: folderId != null ? folderId() : this.folderId,
    pinned: pinned ?? this.pinned,
    saved: saved ?? this.saved,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Everything needed to replay the request; used for history snapshots.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'method': method.label,
    'url': url,
    'params': [for (final p in params) p.toJson()],
    'headers': [for (final h in headers) h.toJson()],
    'body': body.toJson(),
    'auth': auth.toJson(),
    'settings': settings.toJson(),
    'collectionId': collectionId,
    'folderId': folderId,
    'pinned': pinned,
    'saved': saved,
  };

  /// Equality over content only (not timestamps), so autosave can skip no-ops.
  bool sameContentAs(RequestDraft o) =>
      o.id == id &&
      o.name == name &&
      o.method == method &&
      o.url == url &&
      sameList(o.params, params) &&
      sameList(o.headers, headers) &&
      o.body == body &&
      o.auth == auth &&
      o.settings == settings &&
      o.collectionId == collectionId &&
      o.folderId == folderId &&
      o.pinned == pinned &&
      o.saved == saved;

  @override
  bool operator ==(Object other) => other is RequestDraft && sameContentAs(other);

  @override
  int get hashCode => Object.hash(id, name, method, url, body, auth, pinned, saved);

  static List<KeyValue> _kvList(Object? raw) => [
    for (final e in (raw as List? ?? const [])) KeyValue.fromJson((e as Map).cast<String, Object?>()),
  ];
}

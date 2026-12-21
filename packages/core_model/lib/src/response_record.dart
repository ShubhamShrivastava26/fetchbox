import 'package:meta/meta.dart';

/// What came back. The body itself lives in a file at [bodyPath], so a 10 MB
/// response never sits in a Dart string.
@immutable
final class ResponseRecord {
  const ResponseRecord({
    required this.statusCode,
    required this.reasonPhrase,
    required this.headers,
    required this.bodyPath,
    required this.sizeBytes,
    required this.totalMs,
    required this.ttfbMs,
    required this.finalUrl,
    required this.receivedAt,
  });

  factory ResponseRecord.fromJson(Map<String, Object?> json) => ResponseRecord(
    statusCode: json['status'] as int? ?? 0,
    reasonPhrase: json['reason'] as String? ?? '',
    headers: [for (final h in (json['headers'] as List? ?? const [])) ((h as List)[0] as String, h[1] as String)],
    bodyPath: json['bodyPath'] as String? ?? '',
    sizeBytes: json['size'] as int? ?? 0,
    totalMs: json['total'] as int? ?? 0,
    ttfbMs: json['ttfb'] as int? ?? 0,
    finalUrl: json['finalUrl'] as String? ?? '',
    receivedAt: DateTime.fromMillisecondsSinceEpoch(json['at'] as int? ?? 0),
  );

  final int statusCode;
  final String reasonPhrase;

  /// Ordered, duplicates allowed (e.g. several Set-Cookie headers).
  final List<(String, String)> headers;
  final String bodyPath;
  final int sizeBytes;
  final int totalMs;
  final int ttfbMs;
  final String finalUrl;
  final DateTime receivedAt;

  String? header(String name) {
    final lower = name.toLowerCase();
    for (final (k, v) in headers) {
      if (k.toLowerCase() == lower) return v;
    }
    return null;
  }

  String get contentType => header('content-type') ?? '';

  bool get looksLikeJson {
    final ct = contentType.toLowerCase();
    return ct.contains('json') || ct.isEmpty;
  }

  StatusClass get statusClass => switch (statusCode) {
    >= 200 && < 300 => StatusClass.success,
    >= 300 && < 400 => StatusClass.redirect,
    >= 400 && < 500 => StatusClass.clientError,
    >= 500 => StatusClass.serverError,
    _ => StatusClass.info,
  };

  Map<String, Object?> toJson() => {
    'status': statusCode,
    'reason': reasonPhrase,
    'headers': [
      for (final (k, v) in headers) [k, v],
    ],
    'bodyPath': bodyPath,
    'size': sizeBytes,
    'total': totalMs,
    'ttfb': ttfbMs,
    'finalUrl': finalUrl,
    'at': receivedAt.millisecondsSinceEpoch,
  };
}

enum StatusClass { info, success, redirect, clientError, serverError }

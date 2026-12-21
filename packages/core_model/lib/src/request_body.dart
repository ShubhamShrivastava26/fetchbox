import 'package:core_model/src/key_value.dart';
import 'package:meta/meta.dart';

/// The body of a request. Sealed, so every switch over it is exhaustive.
@immutable
sealed class RequestBody {
  const RequestBody();

  factory RequestBody.fromJson(Map<String, Object?> json) {
    final type = json['type'] as String? ?? 'none';
    List<KeyValue> fields() => [
      for (final f in (json['fields'] as List? ?? const [])) KeyValue.fromJson((f as Map).cast<String, Object?>()),
    ];
    return switch (type) {
      'json' => JsonBody(json['text'] as String? ?? ''),
      'raw' => RawBody(json['text'] as String? ?? '', contentType: json['ct'] as String? ?? 'text/plain'),
      'urlencoded' => UrlEncodedBody(fields()),
      'form' => FormDataBody(fields()),
      _ => const NoBody(),
    };
  }

  BodyKind get kind;

  Map<String, Object?> toJson();

  /// The Content-Type this body implies, if any.
  String? get impliedContentType;
}

enum BodyKind {
  none('None'),
  json('JSON'),
  formData('Form data'),
  urlEncoded('URL-encoded'),
  raw('Raw');

  const BodyKind(this.label);
  final String label;
}

final class NoBody extends RequestBody {
  const NoBody();
  @override
  BodyKind get kind => BodyKind.none;
  @override
  String? get impliedContentType => null;
  @override
  Map<String, Object?> toJson() => {'type': 'none'};
  @override
  bool operator ==(Object other) => other is NoBody;
  @override
  int get hashCode => 0;
}

final class JsonBody extends RequestBody {
  const JsonBody(this.text);
  final String text;
  @override
  BodyKind get kind => BodyKind.json;
  @override
  String get impliedContentType => 'application/json';
  @override
  Map<String, Object?> toJson() => {'type': 'json', 'text': text};
  @override
  bool operator ==(Object other) => other is JsonBody && other.text == text;
  @override
  int get hashCode => text.hashCode;
}

final class RawBody extends RequestBody {
  const RawBody(this.text, {this.contentType = 'text/plain'});
  final String text;
  final String contentType;
  @override
  BodyKind get kind => BodyKind.raw;
  @override
  String get impliedContentType => contentType;
  @override
  Map<String, Object?> toJson() => {'type': 'raw', 'text': text, 'ct': contentType};
  @override
  bool operator ==(Object other) => other is RawBody && other.text == text && other.contentType == contentType;
  @override
  int get hashCode => Object.hash(text, contentType);
}

final class UrlEncodedBody extends RequestBody {
  const UrlEncodedBody(this.fields);
  final List<KeyValue> fields;
  @override
  BodyKind get kind => BodyKind.urlEncoded;
  @override
  String get impliedContentType => 'application/x-www-form-urlencoded';
  @override
  Map<String, Object?> toJson() => {
    'type': 'urlencoded',
    'fields': [for (final f in fields) f.toJson()],
  };
  @override
  bool operator ==(Object other) => other is UrlEncodedBody && sameList(other.fields, fields);
  @override
  int get hashCode => Object.hashAll(fields);
}

final class FormDataBody extends RequestBody {
  const FormDataBody(this.fields);
  final List<KeyValue> fields;
  @override
  BodyKind get kind => BodyKind.formData;
  @override
  String? get impliedContentType => null; // boundary is set by the executor
  @override
  Map<String, Object?> toJson() => {
    'type': 'form',
    'fields': [for (final f in fields) f.toJson()],
  };
  @override
  bool operator ==(Object other) => other is FormDataBody && sameList(other.fields, fields);
  @override
  int get hashCode => Object.hashAll(fields);
}

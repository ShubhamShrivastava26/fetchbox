import 'package:meta/meta.dart';

/// One editable row: a query param, header or form field.
@immutable
final class KeyValue {
  const KeyValue({required this.key, required this.value, this.enabled = true, this.isFile = false});

  factory KeyValue.fromJson(Map<String, Object?> json) => KeyValue(
    key: json['k'] as String? ?? '',
    value: json['v'] as String? ?? '',
    enabled: json['e'] as bool? ?? true,
    isFile: json['f'] as bool? ?? false,
  );

  static const empty = KeyValue(key: '', value: '');

  final String key;
  final String value;
  final bool enabled;

  /// For multipart form rows: `value` is a file path.
  final bool isFile;

  bool get isBlank => key.isEmpty && value.isEmpty;

  KeyValue copyWith({String? key, String? value, bool? enabled, bool? isFile}) => KeyValue(
    key: key ?? this.key,
    value: value ?? this.value,
    enabled: enabled ?? this.enabled,
    isFile: isFile ?? this.isFile,
  );

  Map<String, Object?> toJson() => {'k': key, 'v': value, if (!enabled) 'e': false, if (isFile) 'f': true};

  @override
  bool operator ==(Object other) =>
      other is KeyValue &&
      other.key == key &&
      other.value == value &&
      other.enabled == enabled &&
      other.isFile == isFile;

  @override
  int get hashCode => Object.hash(key, value, enabled, isFile);

  @override
  String toString() => 'KeyValue($key: $value${enabled ? '' : ', off'})';
}

bool sameList<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

import 'package:core_model/src/key_value.dart';
import 'package:meta/meta.dart';

/// One `{{name}}` → value binding.
@immutable
final class Variable {
  const Variable({required this.id, required this.key, this.value = '', this.secret = false, this.enabled = true});

  final String id;
  final String key;

  /// For secrets this is loaded from secure storage, never from SQLite.
  final String value;
  final bool secret;
  final bool enabled;

  Variable copyWith({String? key, String? value, bool? secret, bool? enabled}) => Variable(
    id: id,
    key: key ?? this.key,
    value: value ?? this.value,
    secret: secret ?? this.secret,
    enabled: enabled ?? this.enabled,
  );

  @override
  bool operator ==(Object other) =>
      other is Variable &&
      other.id == id &&
      other.key == key &&
      other.value == value &&
      other.secret == secret &&
      other.enabled == enabled;

  @override
  int get hashCode => Object.hash(id, key, value, secret, enabled);
}

/// A named set of variables, e.g. "Staging". The [isGlobal] one is always
/// consulted after the active environment.
@immutable
final class Environment {
  const Environment({
    required this.id,
    required this.name,
    this.variables = const [],
    this.isGlobal = false,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final List<Variable> variables;
  final bool isGlobal;
  final int sortOrder;

  Map<String, String> get asMap => {
    for (final v in variables)
      if (v.enabled && v.key.isNotEmpty) v.key: v.value,
  };

  Set<String> get secretKeys => {
    for (final v in variables)
      if (v.secret && v.key.isNotEmpty) v.key,
  };

  Environment copyWith({String? name, List<Variable>? variables, int? sortOrder}) => Environment(
    id: id,
    name: name ?? this.name,
    variables: variables ?? this.variables,
    isGlobal: isGlobal,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  @override
  bool operator ==(Object other) =>
      other is Environment &&
      other.id == id &&
      other.name == name &&
      other.isGlobal == isGlobal &&
      sameList(other.variables, variables);

  @override
  int get hashCode => Object.hash(id, name, isGlobal, Object.hashAll(variables));
}

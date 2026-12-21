import 'package:meta/meta.dart';

/// Request authentication. Values may contain `{{variables}}`.
@immutable
sealed class Auth {
  const Auth();

  factory Auth.fromJson(Map<String, Object?> json) => switch (json['type']) {
    'bearer' => BearerAuth(json['token'] as String? ?? ''),
    'basic' => BasicAuth(json['user'] as String? ?? '', json['pass'] as String? ?? ''),
    'apikey' => ApiKeyAuth(json['key'] as String? ?? '', json['value'] as String? ?? ''),
    _ => const NoAuth(),
  };

  AuthKind get kind;
  Map<String, Object?> toJson();
}

enum AuthKind {
  none('None'),
  bearer('Bearer'),
  basic('Basic'),
  apiKey('API key');

  const AuthKind(this.label);
  final String label;
}

final class NoAuth extends Auth {
  const NoAuth();
  @override
  AuthKind get kind => AuthKind.none;
  @override
  Map<String, Object?> toJson() => {'type': 'none'};
  @override
  bool operator ==(Object other) => other is NoAuth;
  @override
  int get hashCode => 1;
}

final class BearerAuth extends Auth {
  const BearerAuth(this.token);
  final String token;
  @override
  AuthKind get kind => AuthKind.bearer;
  @override
  Map<String, Object?> toJson() => {'type': 'bearer', 'token': token};
  @override
  bool operator ==(Object other) => other is BearerAuth && other.token == token;
  @override
  int get hashCode => token.hashCode;
}

final class BasicAuth extends Auth {
  const BasicAuth(this.username, this.password);
  final String username;
  final String password;
  @override
  AuthKind get kind => AuthKind.basic;
  @override
  Map<String, Object?> toJson() => {'type': 'basic', 'user': username, 'pass': password};
  @override
  bool operator ==(Object other) => other is BasicAuth && other.username == username && other.password == password;
  @override
  int get hashCode => Object.hash(username, password);
}

/// Sends `key: value` as a header.
final class ApiKeyAuth extends Auth {
  const ApiKeyAuth(this.header, this.value);
  final String header;
  final String value;
  @override
  AuthKind get kind => AuthKind.apiKey;
  @override
  Map<String, Object?> toJson() => {'type': 'apikey', 'key': header, 'value': value};
  @override
  bool operator ==(Object other) => other is ApiKeyAuth && other.header == header && other.value == value;
  @override
  int get hashCode => Object.hash(header, value);
}

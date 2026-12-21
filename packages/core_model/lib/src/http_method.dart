/// HTTP methods Fetchbox can send.
enum HttpMethod {
  get('GET'),
  post('POST'),
  put('PUT'),
  patch('PATCH'),
  delete('DELETE'),
  head('HEAD'),
  options('OPTIONS');

  const HttpMethod(this.label);

  final String label;

  /// Whether a body is conventionally sent with this method.
  bool get allowsBody => switch (this) {
    HttpMethod.post || HttpMethod.put || HttpMethod.patch || HttpMethod.delete => true,
    HttpMethod.get || HttpMethod.head || HttpMethod.options => false,
  };

  static HttpMethod parse(String value) {
    final upper = value.trim().toUpperCase();
    for (final m in values) {
      if (m.label == upper) return m;
    }
    return HttpMethod.get;
  }
}

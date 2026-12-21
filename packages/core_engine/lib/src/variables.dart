/// `{{ name }}` — whitespace inside the braces is allowed.
final RegExp variablePattern = RegExp(r'\{\{\s*([^{}\s]+)\s*\}\}');

/// A `{{var}}` occurrence inside a string.
typedef VariableSpan = ({int start, int end, String name});

/// Every variable occurrence in [text], in order.
List<VariableSpan> findVariables(String text) => [
  for (final m in variablePattern.allMatches(text)) (start: m.start, end: m.end, name: m.group(1)!),
];

/// Replaces each `{{name}}` with its value from [lookup]; unknown names are
/// left as-is and reported through [onMissing].
String substitute(String text, String? Function(String name) lookup, {void Function(String name)? onMissing}) {
  if (!text.contains('{{')) return text;
  return text.replaceAllMapped(variablePattern, (m) {
    final name = m.group(1)!;
    final value = lookup(name);
    if (value == null) {
      onMissing?.call(name);
      return m.group(0)!;
    }
    return value;
  });
}

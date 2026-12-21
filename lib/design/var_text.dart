import 'package:core_engine/core_engine.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:flutter/material.dart';

/// A text controller that paints `{{vars}}` as tinted chips: accent when the
/// active environment defines them, red when it doesn't.
class VarTextController extends TextEditingController {
  VarTextController({super.text, this.isDefined});

  bool Function(String name)? isDefined;
  FbColors? colors;

  @override
  TextSpan buildTextSpan({required BuildContext context, required bool withComposing, TextStyle? style}) {
    final c = colors;
    if (c == null || !text.contains('{{') || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final spans = <InlineSpan>[];
    var i = 0;
    for (final v in findVariables(text)) {
      if (v.start > i) spans.add(TextSpan(text: text.substring(i, v.start)));
      final ok = isDefined?.call(v.name) ?? false;
      final color = ok ? c.accent : c.red;
      spans.add(
        TextSpan(
          text: text.substring(v.start, v.end),
          style: TextStyle(
            color: color,
            background: Paint()..color = color.withValues(alpha: 0.13),
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      i = v.end;
    }
    if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
    return TextSpan(style: style, children: spans);
  }

  /// Inserts [snippet] at the cursor (replacing any selection). If the
  /// snippet contains `|`, the cursor lands there.
  void insert(String snippet) {
    final caret = snippet.indexOf('|');
    final clean = snippet.replaceAll('|', '');
    final sel = selection.isValid ? selection : TextSelection.collapsed(offset: text.length);
    final newText = text.replaceRange(sel.start, sel.end, clean);
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: sel.start + (caret >= 0 ? caret : clean.length)),
    );
  }

  /// The partial variable name being typed right after an unclosed `{{`.
  String? get typingVariable {
    if (!selection.isValid || !selection.isCollapsed) return null;
    final before = text.substring(0, selection.baseOffset);
    final open = before.lastIndexOf('{{');
    if (open < 0) return null;
    final frag = before.substring(open + 2);
    if (frag.contains('}') || frag.contains(' ')) return null;
    return frag;
  }

  /// Completes the variable being typed with [name] and closes the braces.
  void completeVariable(String name) {
    final partial = typingVariable;
    if (partial == null) return;
    final caret = selection.baseOffset;
    final start = caret - partial.length;
    final after = text.substring(caret);
    final closing = after.startsWith('}}') ? '' : '}}';
    final newText = text.replaceRange(start, caret, '$name$closing');
    value = TextEditingValue(text: newText, selection: TextSelection.collapsed(offset: start + name.length + 2));
  }
}

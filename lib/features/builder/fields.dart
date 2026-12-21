import 'package:core_model/core_model.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/design/var_text.dart';
import 'package:fetchbox/features/environments/environment_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Which variable-aware field has focus, so the keyboard accessory row
/// knows where to insert.
class ActiveFieldScope extends InheritedNotifier<ValueNotifier<VarTextController?>> {
  const ActiveFieldScope({required ValueNotifier<VarTextController?> notifier, required super.child, super.key})
    : super(notifier: notifier);

  static ValueNotifier<VarTextController?>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ActiveFieldScope>()?.notifier;

  static ValueNotifier<VarTextController?>? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ActiveFieldScope>()?.notifier;
}

/// A text field that renders `{{vars}}` as chips and registers itself with
/// the accessory row while focused.
class VarField extends StatefulWidget {
  const VarField({
    required this.value,
    required this.onChanged,
    super.key,
    this.hint,
    this.mono = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.obscure = false,
    this.dense = true,
    this.textInputAction,
    this.decoration,
    this.style,
    this.autofocus = false,
    this.focusNode,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool mono;
  final int minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final bool obscure;
  final bool dense;
  final TextInputAction? textInputAction;
  final InputDecoration? decoration;
  final TextStyle? style;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<VarField> createState() => _VarFieldState();
}

class _VarFieldState extends State<VarField> {
  late final VarTextController _c = VarTextController(text: widget.value);
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  ValueNotifier<VarTextController?>? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = ActiveFieldScope.read(context);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    final scope = _scope;
    if (scope == null) return;
    if (_focus.hasFocus) {
      scope.value = _c;
    } else if (scope.value == _c) {
      scope.value = null;
    }
  }

  @override
  void didUpdateWidget(VarField old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text) {
      final sel = _c.selection;
      _c.value = TextEditingValue(
        text: widget.value,
        selection:
            sel.isValid && sel.end <= widget.value.length ? sel : TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    final scope = _scope;
    if (scope != null && scope.value == _c) scope.value = null;
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final env = context.watch<EnvironmentCubit>().state;
    final resolver = env.resolver;
    _c
      ..colors = context.fb
      ..isDefined = resolver.isDefined;
    final c = context.fb;
    return TextField(
      controller: _c,
      focusNode: _focus,
      autofocus: widget.autofocus,
      onChanged: widget.onChanged,
      minLines: widget.obscure ? 1 : widget.minLines,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      obscureText: widget.obscure,
      keyboardType: widget.keyboardType ?? (widget.maxLines == 1 ? TextInputType.text : TextInputType.multiline),
      textInputAction: widget.textInputAction,
      autocorrect: false,
      enableSuggestions: false,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      style:
          widget.style ??
          (widget.mono ? Mono.style(size: 13.5, color: c.text) : TextStyle(fontSize: 15, color: c.text)),
      decoration:
          widget.decoration ??
          InputDecoration(
            hintText: widget.hint,
            contentPadding: EdgeInsets.symmetric(horizontal: Space.m, vertical: widget.dense ? 10 : 12),
          ),
    );
  }
}

/// Editable key/value rows (params, headers, form fields). There is always
/// one empty row at the end; typing into it adds a row.
class KeyValueEditor extends StatefulWidget {
  const KeyValueEditor({
    required this.items,
    required this.onChanged,
    super.key,
    this.keyHint = 'Key',
    this.valueHint = 'Value',
    this.footer,
  });

  final List<KeyValue> items;
  final ValueChanged<List<KeyValue>> onChanged;
  final String keyHint;
  final String valueHint;
  final Widget? footer;

  @override
  State<KeyValueEditor> createState() => _KeyValueEditorState();
}

class _KeyValueEditorState extends State<KeyValueEditor> {
  late List<KeyValue> _rows = _withTrailing(widget.items);
  List<KeyValue> _emitted = const [];
  int _gen = 0;

  List<KeyValue> _withTrailing(List<KeyValue> items) => [...items, KeyValue.empty];

  @override
  void didUpdateWidget(KeyValueEditor old) {
    super.didUpdateWidget(old);
    if (!sameList(widget.items, _emitted) && !sameList(widget.items, _rows.where((r) => !r.isBlank).toList())) {
      _rows = _withTrailing(widget.items);
      _gen++;
    }
  }

  void _set(int i, KeyValue kv) {
    setState(() {
      _rows[i] = kv;
      if (i == _rows.length - 1 && !kv.isBlank) _rows.add(KeyValue.empty);
    });
    _emit();
  }

  void _remove(int i) {
    Haptics.selection();
    setState(() {
      _rows.removeAt(i);
      if (_rows.isEmpty || !_rows.last.isBlank) _rows.add(KeyValue.empty);
      _gen++;
    });
    _emit();
  }

  void _emit() {
    _emitted = [
      for (final r in _rows)
        if (!r.isBlank) r,
    ];
    widget.onChanged(_emitted);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _rows.length; i++)
          Padding(
            key: ValueKey('$_gen-$i'),
            padding: const EdgeInsets.only(bottom: Space.s),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child:
                      _rows[i].isBlank
                          ? Icon(Icons.add_rounded, size: 18, color: c.textTertiary)
                          : Checkbox(
                            value: _rows[i].enabled,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            onChanged: (v) {
                              Haptics.selection();
                              _set(i, _rows[i].copyWith(enabled: v ?? true));
                            },
                          ),
                ),
                Expanded(
                  flex: 4,
                  child: AnimatedOpacity(
                    duration: context.motion(Motion.fast),
                    opacity: _rows[i].enabled ? 1 : 0.45,
                    child: VarField(
                      value: _rows[i].key,
                      hint: widget.keyHint,
                      textInputAction: TextInputAction.next,
                      onChanged: (v) => _set(i, _rows[i].copyWith(key: v)),
                    ),
                  ),
                ),
                const SizedBox(width: Space.s),
                Expanded(
                  flex: 6,
                  child: AnimatedOpacity(
                    duration: context.motion(Motion.fast),
                    opacity: _rows[i].enabled ? 1 : 0.45,
                    child: VarField(
                      value: _rows[i].value,
                      hint: _rows[i].isFile ? 'File (pick on desktop)' : widget.valueHint,
                      textInputAction: TextInputAction.next,
                      onChanged: (v) => _set(i, _rows[i].copyWith(value: v)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child:
                      _rows[i].isBlank
                          ? null
                          : IconButton(
                            tooltip: 'Remove',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _remove(i),
                            icon: Icon(Icons.remove_circle_outline_rounded, size: 19, color: c.textTertiary),
                          ),
                ),
              ],
            ),
          ),
        if (widget.footer != null) widget.footer!,
      ],
    );
  }
}

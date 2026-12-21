import 'package:core_json/core_json.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/response/response_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const double kRowExtent = 30;
const double _indent = 16;

/// The JSON tree: a fixed-extent list over the visible rows, so layout is
/// trivial and jumping to any row is instant. Each row decodes only its
/// own slice of the body.
class JsonTreeView extends StatefulWidget {
  const JsonTreeView({required this.index, required this.scrollController, super.key, this.bottomPadding = 0});
  final JsonIndex index;
  final ScrollController scrollController;
  final double bottomPadding;

  @override
  State<JsonTreeView> createState() => _JsonTreeViewState();
}

class _JsonTreeViewState extends State<JsonTreeView> {
  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<JsonSearchBloc, SearchState>(
          listenWhen: (a, b) => a.currentNode != b.currentNode && b.currentNode >= 0,
          listener: (context, s) => _jumpTo(context, s.currentNode),
        ),
      ],
      child: BlocBuilder<JsonTreeCubit, TreeState>(
        builder: (context, tree) {
          final cubit = context.read<JsonTreeCubit>();
          final search = context.watch<JsonSearchBloc>().state;
          return Scrollbar(
            controller: widget.scrollController,
            interactive: true,
            child: ListView.builder(
              controller: widget.scrollController,
              itemExtent: kRowExtent,
              padding: EdgeInsets.only(top: Space.xs, bottom: widget.bottomPadding + Space.l),
              itemCount: tree.rowCount,
              itemBuilder: (context, row) {
                final node = cubit.model.rows[row];
                final fadeIn =
                    tree.insertAt != null &&
                    row >= tree.insertFrom &&
                    row < tree.insertFrom + tree.insertCount &&
                    DateTime.now().difference(tree.insertAt!).inMilliseconds < 250;
                final child = _JsonRow(
                  key: ValueKey(node),
                  index: widget.index,
                  model: cubit.model,
                  node: node,
                  query: search.query,
                  isMatch: search.isMatch(node),
                  isCurrent: search.currentNode == node,
                  flashAt: tree.flashNode == node ? tree.flashAt : null,
                );
                if (!fadeIn || context.reduceMotion) return child;
                return TweenAnimationBuilder<double>(
                  key: ValueKey('fade-$node-${tree.revision}'),
                  tween: Tween(begin: 0, end: 1),
                  duration: Motion.base,
                  curve: Motion.ease,
                  builder: (context, t, c) => Opacity(opacity: t, child: c),
                  child: child,
                );
              },
            ),
          );
        },
      ),
    );
  }

  void _jumpTo(BuildContext context, int node) {
    final row = context.read<JsonTreeCubit>().reveal(node);
    if (row < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sc = widget.scrollController;
      if (!sc.hasClients) return;
      final viewport = sc.position.viewportDimension;
      final target = (row * kRowExtent - viewport / 3).clamp(0.0, sc.position.maxScrollExtent);
      final distance = (sc.offset - target).abs();
      if (distance > viewport * 3 || context.reduceMotion) {
        sc.jumpTo(target);
      } else {
        sc.animateTo(target, duration: Motion.slow, curve: Motion.ease);
      }
    });
  }
}

class _JsonRow extends StatelessWidget {
  const _JsonRow({
    required this.index,
    required this.model,
    required this.node,
    required this.query,
    required this.isMatch,
    required this.isCurrent,
    required this.flashAt,
    super.key,
  });

  final JsonIndex index;
  final JsonTreeModel model;
  final int node;
  final String query;
  final bool isMatch;
  final bool isCurrent;
  final DateTime? flashAt;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final level = model.levelOf(node);
    final type = index.types[node];
    final container = JsonType.isContainer(type);
    final expanded = container && model.isExpanded(node);
    final parent = index.parents[node];
    final parentIsArray = parent >= 0 && index.types[parent] == JsonType.array;

    final keyStyle = Mono.style(color: c.jsonKey, weight: FontWeight.w500);
    final spans = <InlineSpan>[];

    if (index.hasKey(node)) {
      spans
        ..addAll(_highlight(index.key(node)!, keyStyle, c))
        ..add(TextSpan(text: ': ', style: Mono.style(color: c.textTertiary)));
    } else if (parentIsArray) {
      spans.add(TextSpan(text: '${index.ordinals[node]}  ', style: Mono.style(size: 12, color: c.textTertiary)));
    }

    var truncated = false;
    if (container) {
      final n = index.childCounts[node];
      final isObj = type == JsonType.object;
      final summary =
          isObj
              ? '{ ${formatCount(n)} ${n == 1 ? 'key' : 'keys'} }'
              : '[ ${formatCount(n)} ${n == 1 ? 'item' : 'items'} ]';
      spans.add(
        TextSpan(
          text: expanded && n > 0 ? (isObj ? '{' : '[') : summary,
          style: Mono.style(size: 12.5, color: c.textTertiary),
        ),
      );
    } else {
      final preview = index.scalarPreview(node);
      truncated = preview.truncated;
      final (color, text) = switch (type) {
        JsonType.string => (c.jsonString, '"${preview.text}${truncated ? '…' : ''}"'),
        JsonType.number => (c.jsonNumber, preview.text),
        JsonType.boolTrue || JsonType.boolFalse => (c.jsonBool, preview.text),
        _ => (c.jsonNull, 'null'),
      };
      spans.addAll(_highlight(text, Mono.style(color: color), c));
    }

    Widget row = Row(
      children: [
        SizedBox(
          width: Space.m + level * _indent,
          height: kRowExtent,
          child: CustomPaint(painter: _IndentGuides(level: level, color: c.hairline)),
        ),
        SizedBox(
          width: 18,
          child:
              container
                  ? AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: context.motion(Motion.fast),
                    curve: Motion.ease,
                    child: Icon(Icons.chevron_right_rounded, size: 18, color: c.textSecondary),
                  )
                  : null,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false),
        ),
        if (truncated)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _Pill(label: 'more', onTap: () => showValueSheet(context, index, node)),
          ),
        _CopyTick(flashAt: flashAt),
        const SizedBox(width: Space.s),
      ],
    );

    final baseBg =
        isCurrent
            ? c.accent.withValues(alpha: 0.18)
            : isMatch
            ? c.accent.withValues(alpha: 0.07)
            : Colors.transparent;

    row = _FlashBackground(flashAt: flashAt, base: baseBg, flash: c.accent.withValues(alpha: 0.22), child: row);

    return Semantics(
      button: true,
      label: index.path(node),
      child: InkWell(
        onTap: () {
          if (container) {
            Haptics.selection();
            context.read<JsonTreeCubit>().toggle(node);
          } else {
            showValueSheet(context, index, node);
          }
        },
        onLongPress: () => _showMenu(context),
        child: row,
      ),
    );
  }

  List<InlineSpan> _highlight(String text, TextStyle style, FbColors c) {
    if (query.isEmpty) return [TextSpan(text: text, style: style)];
    final lower = text.toLowerCase();
    final q = query.toLowerCase();
    final out = <InlineSpan>[];
    var i = 0;
    while (true) {
      final hit = lower.indexOf(q, i);
      if (hit < 0) break;
      if (hit > i) out.add(TextSpan(text: text.substring(i, hit), style: style));
      out.add(
        TextSpan(
          text: text.substring(hit, hit + q.length),
          style: style.copyWith(background: Paint()..color = c.amber.withValues(alpha: 0.35)),
        ),
      );
      i = hit + q.length;
    }
    if (i < text.length) out.add(TextSpan(text: text.substring(i), style: style));
    return out;
  }

  Future<void> _showMenu(BuildContext context) async {
    Haptics.light();
    final box = context.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final pos = box.localToGlobal(Offset(box.size.width / 3, box.size.height), ancestor: overlay);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, overlay.size.width - pos.dx, 0),
      items: [
        _menuItem(context, 'value', Icons.content_copy_rounded, 'Copy value'),
        _menuItem(context, 'path', Icons.route_rounded, 'Copy path'),
        _menuItem(context, 'watch', Icons.visibility_outlined, 'Watch', trailing: 'v1.1', enabled: false),
      ],
    );
    if (!context.mounted || choice == null) return;
    await copyNode(context, index, node, path: choice == 'path');
  }
}

PopupMenuItem<String> _menuItem(
  BuildContext context,
  String value,
  IconData icon,
  String label, {
  String? trailing,
  bool enabled = true,
}) {
  final c = context.fb;
  return PopupMenuItem<String>(
    value: value,
    enabled: enabled,
    height: 44,
    child: Row(
      children: [
        Icon(icon, size: 18, color: enabled ? c.text : c.textTertiary),
        const SizedBox(width: Space.m),
        Expanded(child: Text(label, style: TextStyle(color: enabled ? c.text : c.textTertiary))),
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.pill)),
            child: Text(trailing, style: context.text.labelSmall),
          ),
      ],
    ),
  );
}

/// Copies a node's value or path, flashes the row and shows a tick.
Future<void> copyNode(BuildContext context, JsonIndex index, int node, {required bool path}) async {
  final text = path ? index.path(node) : index.valueText(node);
  await Clipboard.setData(ClipboardData(text: text));
  Haptics.light();
  if (!context.mounted) return;
  context.read<JsonTreeCubit>().flash(node);
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(Radii.pill)),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.accent)),
      ),
    );
  }
}

/// Row background that flashes accent once after a copy.
class _FlashBackground extends StatelessWidget {
  const _FlashBackground({required this.flashAt, required this.base, required this.flash, required this.child});
  final DateTime? flashAt;
  final Color base;
  final Color flash;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fresh = flashAt != null && DateTime.now().difference(flashAt!).inMilliseconds < 600;
    if (!fresh || context.reduceMotion) {
      return AnimatedContainer(duration: context.motion(Motion.fast), color: base, child: child);
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(flashAt),
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOut,
      builder: (context, t, c) => ColoredBox(color: Color.lerp(base, flash, t)!, child: c),
      child: child,
    );
  }
}

/// The copy icon becomes a tick for one second.
class _CopyTick extends StatefulWidget {
  const _CopyTick({required this.flashAt});
  final DateTime? flashAt;
  @override
  State<_CopyTick> createState() => _CopyTickState();
}

class _CopyTickState extends State<_CopyTick> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(_CopyTick old) {
    super.didUpdateWidget(old);
    if (old.flashAt != widget.flashAt) _check();
  }

  void _check() {
    final at = widget.flashAt;
    if (at == null) {
      _show = false;
      return;
    }
    final left = 1000 - DateTime.now().difference(at).inMilliseconds;
    _show = left > 0;
    if (_show) {
      Future<void>.delayed(Duration(milliseconds: left), () {
        if (mounted) setState(() => _show = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.fast),
    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: child)),
    child:
        _show
            ? Padding(
              key: const ValueKey('tick'),
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.check_rounded, size: 16, color: context.fb.accent),
            )
            : const SizedBox.shrink(key: ValueKey('none')),
  );
}

class _IndentGuides extends CustomPainter {
  _IndentGuides({required this.level, required this.color});
  final int level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0) return;
    final p =
        Paint()
          ..color = color
          ..strokeWidth = 1;
    for (var i = 0; i < level; i++) {
      final x = Space.m + i * _indent + 9;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_IndentGuides old) => old.level != level || old.color != color;
}

/// Full value, its path, and copy actions.
Future<void> showValueSheet(BuildContext context, JsonIndex index, int node) {
  final tree = context.read<JsonTreeCubit>();
  final path = index.path(node);
  final value = index.valueText(node);
  final type = index.types[node];
  final typeName = switch (type) {
    JsonType.object => 'object',
    JsonType.array => 'array',
    JsonType.string => 'string · ${formatCount(value.length)} chars',
    JsonType.number => 'number',
    JsonType.nil => 'null',
    _ => 'boolean',
  };
  return showFbSheet<void>(
    context,
    builder: (ctx) {
      final c = ctx.fb;
      return BlocProvider.value(
        value: tree,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: SheetFrame(
            title: index.key(node) ?? (index.parents[node] >= 0 ? '[${index.ordinals[node]}]' : 'Value'),
            subtitle: typeName,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.l + 4),
                  child: Text(path, style: Mono.style(size: 12, color: c.textSecondary)),
                ),
                const SizedBox(height: Space.m),
                Flexible(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: Space.l),
                    decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.m)),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(Space.m),
                      child: SelectableText(value, style: Mono.style(color: c.text, height: 1.5)),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.l + MediaQuery.paddingOf(ctx).bottom),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: _sheetButton(ctx, filled: false),
                          onPressed: () {
                            Navigator.pop(ctx);
                            copyNode(context, index, node, path: true);
                          },
                          icon: const Icon(Icons.route_rounded, size: 18),
                          label: const Text('Copy path'),
                        ),
                      ),
                      const SizedBox(width: Space.m),
                      Expanded(
                        child: FilledButton.icon(
                          style: _sheetButton(ctx, filled: true),
                          onPressed: () {
                            Navigator.pop(ctx);
                            copyNode(context, index, node, path: false);
                          },
                          icon: const Icon(Icons.content_copy_rounded, size: 18),
                          label: const Text('Copy value'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

ButtonStyle _sheetButton(BuildContext context, {required bool filled}) {
  final c = context.fb;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m))),
    side: filled ? null : WidgetStatePropertyAll(BorderSide(color: c.hairline)),
    foregroundColor: WidgetStatePropertyAll(filled ? c.onAccent : c.text),
    backgroundColor: filled ? WidgetStatePropertyAll(c.accent) : null,
    textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
  );
}

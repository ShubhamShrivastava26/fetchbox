import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:core_model/core_model.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

// ------------------------------------------------------------------ haptics

/// Haptics that follow platform norms (crisper, rarer on iOS).
abstract final class Haptics {
  static void light() => HapticFeedback.lightImpact();
  static void selection() => HapticFeedback.selectionClick();
  static void success() => Platform.isIOS ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact();
  static void error() => HapticFeedback.heavyImpact();
}

// ------------------------------------------------------------------- format

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(bytes < 10240 ? 1 : 0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(bytes < 10 * 1024 * 1024 ? 2 : 1)} MB';
}

String formatMs(int ms) => ms < 1000 ? '$ms ms' : '${(ms / 1000).toStringAsFixed(ms < 10000 ? 2 : 1)} s';

String formatCount(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String timeOfDay(DateTime t) {
  final h = t.hour.toString().padLeft(2, '0');
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

// ------------------------------------------------------------------- spring

/// A critically-damped-ish spring as a [Curve], for sheets.
class SpringCurve extends Curve {
  const SpringCurve({this.damping = 0.82, this.stiffness = 220});
  final double damping;
  final double stiffness;

  @override
  double transformInternal(double t) {
    final sim = SpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: stiffness, ratio: damping),
      0,
      1,
      0,
    );
    // Normalise so the curve lands exactly at 1 by t = 1.
    return sim.x(t * 0.9) + (1 - sim.x(0.9)) * t;
  }
}

// -------------------------------------------------------------- method badge

/// Method name in its colour. Fixed width so URLs line up in lists.
class MethodBadge extends StatelessWidget {
  const MethodBadge(this.method, {super.key, this.size = MethodBadgeSize.small});
  final HttpMethod method;
  final MethodBadgeSize size;

  @override
  Widget build(BuildContext context) {
    final color = context.fb.method(method);
    final (w, h, fs) = switch (size) {
      MethodBadgeSize.small => (46.0, 20.0, 10.5),
      MethodBadgeSize.large => (64.0, 36.0, 13.0),
    };
    final label = method == HttpMethod.delete && size == MethodBadgeSize.small ? 'DEL' : method.label;
    final opts = method == HttpMethod.options && size == MethodBadgeSize.small ? 'OPT' : label;
    return Container(
      width: w,
      height: h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size == MethodBadgeSize.small ? 6 : Radii.m - 2),
      ),
      child: FittedBox(
        child: Text(
          opts,
          style: Mono.style(size: fs, color: color, weight: FontWeight.w700, height: 1).copyWith(letterSpacing: 0.2),
        ),
      ),
    );
  }
}

enum MethodBadgeSize { small, large }

/// Hero flight that scales the badge instead of re-laying it out.
Widget badgeFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromContext,
  BuildContext toContext,
) {
  final hero = (direction == HeroFlightDirection.push ? toContext.widget : fromContext.widget) as Hero;
  return FittedBox(child: hero.child);
}

// --------------------------------------------------------------- status chip

class StatusChip extends StatelessWidget {
  const StatusChip({required this.code, required this.reason, super.key});
  final int code;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final color = context.fb.status(code);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(
            reason.isEmpty ? '$code' : '$code $reason',
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: -0.1),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- sliding tabs

/// Segmented control with a sliding indicator.
class SlidingSegmented<T> extends StatelessWidget {
  const SlidingSegmented({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    super.key,
    this.height = 36,
    this.compact = false,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final double height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final index = math.max(0, values.indexOf(selected));
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.m - 2)),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedAlign(
                duration: context.motion(Motion.base),
                curve: Motion.ease,
                alignment: Alignment(values.length == 1 ? 0 : -1 + 2 * index / (values.length - 1), 0),
                child: Container(
                  width: w,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark ? c.hairline : c.surface,
                    borderRadius: BorderRadius.circular(Radii.s - 1),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1)),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final v in values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: v == selected,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (v != selected) {
                              Haptics.selection();
                              onChanged(v);
                            }
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: context.motion(Motion.fast),
                              style: TextStyle(
                                fontSize: compact ? 12.5 : 13.5,
                                fontWeight: v == selected ? FontWeight.w600 : FontWeight.w500,
                                color: v == selected ? c.text : c.textSecondary,
                                letterSpacing: -0.1,
                              ),
                              child: Text(label(v), maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

// -------------------------------------------------------------------- shake

/// Shakes its child horizontally whenever [trigger] changes.
class Shake extends StatefulWidget {
  const Shake({required this.trigger, required this.child, super.key});
  final int trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && !context.reduceMotion) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) {
      final t = _c.value;
      final dx = math.sin(t * math.pi * 6) * 7 * (1 - t);
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
    child: widget.child,
  );
}

// --------------------------------------------------------------- empty state

class EmptyState extends StatelessWidget {
  const EmptyState({required this.icon, required this.title, required this.message, super.key, this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.xxl, vertical: Space.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.l)),
              child: Icon(icon, color: c.textSecondary, size: 26),
            ),
            const SizedBox(height: Space.l),
            Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: Space.xs),
            Text(
              message,
              style: context.text.bodyMedium?.copyWith(color: c.textSecondary, height: 1.4),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: Space.l), action!],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sheet kit

/// Standard modal sheet frame: grabber, title row, content.
class SheetFrame extends StatelessWidget {
  const SheetFrame({required this.title, required this.child, super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Grabber(),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l + 4, Space.xs, Space.s, Space.s),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.headlineSmall),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!, style: context.text.bodySmall),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: c.sunken, shape: BoxShape.circle),
                  child: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                ),
              ),
            ],
          ),
        ),
        Flexible(child: child),
      ],
    );
  }
}

class Grabber extends StatelessWidget {
  const Grabber({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s, bottom: Space.xs),
    child: Container(
      width: 36,
      height: 5,
      decoration: BoxDecoration(color: context.fb.hairline, borderRadius: BorderRadius.circular(3)),
    ),
  );
}

Future<T?> showFbSheet<T>(BuildContext context, {required WidgetBuilder builder, bool expand = false}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.fb.surface,
    sheetAnimationStyle: AnimationStyle(
      duration: context.motion(const Duration(milliseconds: 320)),
      reverseDuration: context.motion(Motion.base),
      curve: const SpringCurve(),
    ),
    builder: (ctx) {
      final media = MediaQuery.of(ctx);
      final child = Padding(padding: EdgeInsets.only(bottom: media.viewInsets.bottom), child: builder(ctx));
      return expand ? SizedBox(height: media.size.height * 0.9, child: child) : child;
    },
  );
}

// ------------------------------------------------------------------- misc ui

/// A grouped section label (e.g. "PINNED").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.padding});
  final String text;
  final Widget? trailing;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding ?? const EdgeInsets.fromLTRB(Space.l + 4, Space.l, Space.s, Space.xs),
    child: Row(
      children: [
        Expanded(child: Text(text.toUpperCase(), style: context.text.labelSmall)),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

/// Small round icon button used in toolbars.
class ToolButton extends StatelessWidget {
  const ToolButton({required this.icon, required this.onPressed, super.key, this.tooltip, this.color, this.size = 20});
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: size, color: color ?? context.fb.textSecondary),
  );
}

/// Shows a floating snackbar with an optional action.
void toast(BuildContext context, String message, {String? action, VoidCallback? onAction, IconData? icon}) {
  final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      duration: Duration(milliseconds: action == null ? 1800 : 6000),
      content: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: Colors.white70), const SizedBox(width: 10)],
          Expanded(child: Text(message)),
        ],
      ),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ),
  );
}

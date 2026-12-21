import 'dart:math' as math;

import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/builder/request_run_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Send turns into Cancel: the button changes width and icon, and a
/// progress ring draws around the icon. Driven by [RequestRunBloc] states.
class SendButton extends StatelessWidget {
  const SendButton({required this.onPressed, super.key});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final s = context.watch<RequestRunBloc>().state;
    final sending = s is RunSending;
    final progress = s is RunSending ? s.progress : null;
    final d = context.motion(Motion.base);

    return Semantics(
      button: true,
      label: sending ? 'Cancel request' : 'Send request',
      child: AnimatedContainer(
        duration: d,
        curve: Motion.ease,
        width: sending ? 132 : 148,
        height: 50,
        decoration: BoxDecoration(color: sending ? c.sunken : c.accent, borderRadius: BorderRadius.circular(Radii.l)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.l),
            onTap: onPressed,
            child: AnimatedSwitcher(
              duration: d,
              switchInCurve: Motion.ease,
              transitionBuilder:
                  (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween<double>(begin: 0.85, end: 1).animate(a), child: child),
                  ),
              child:
                  sending
                      ? Row(
                        key: const ValueKey('cancel'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                _ProgressRing(progress: progress, color: c.accent, track: c.hairline),
                                Icon(Icons.stop_rounded, size: 13, color: c.text),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('Cancel', style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 16)),
                        ],
                      )
                      : Row(
                        key: const ValueKey('send'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Send',
                            style: TextStyle(
                              color: c.onAccent,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.arrow_upward_rounded, size: 19, color: c.onAccent),
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressRing extends StatefulWidget {
  const _ProgressRing({required this.progress, required this.color, required this.track});
  final double? progress;
  final Color color;
  final Color track;

  @override
  State<_ProgressRing> createState() => _ProgressRingState();
}

class _ProgressRingState extends State<_ProgressRing> with SingleTickerProviderStateMixin {
  // Spins only while waiting with no known length: it shows that a request
  // is in flight, and stops the moment it isn't.
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progress;
    if (p != null) {
      return TweenAnimationBuilder<double>(
        tween: Tween(end: p),
        duration: context.motion(Motion.fast),
        builder:
            (context, v, _) => CustomPaint(
              size: const Size.square(22),
              painter: _RingPainter(
                start: -math.pi / 2,
                sweep: 2 * math.pi * v,
                color: widget.color,
                track: widget.track,
              ),
            ),
      );
    }
    return AnimatedBuilder(
      animation: _spin,
      builder:
          (context, _) => CustomPaint(
            size: const Size.square(22),
            painter: _RingPainter(
              start: -math.pi / 2 + 2 * math.pi * _spin.value,
              sweep: math.pi * 0.6,
              color: widget.color,
              track: widget.track,
            ),
          ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.start, required this.sweep, required this.color, required this.track});
  final double start;
  final double sweep;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(1.5);
    canvas
      ..drawArc(
        r,
        0,
        2 * math.pi,
        false,
        Paint()
          ..color = track
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      )
      ..drawArc(
        r,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.2,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.start != start || old.sweep != sweep || old.color != color;
}

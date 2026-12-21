import 'dart:math' as math;

import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/builder/request_run_bloc.dart';
import 'package:fetchbox/features/response/response_cubits.dart';
import 'package:fetchbox/features/response/response_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The response, as a sheet that springs up over the builder. Drag the
/// header between peek, half and full. Sealed run states drive it.
class ResponseSheet extends StatefulWidget {
  const ResponseSheet({super.key});

  @override
  State<ResponseSheet> createState() => _ResponseSheetState();
}

class _ResponseSheetState extends State<ResponseSheet> with SingleTickerProviderStateMixin {
  late final AnimationController _h = AnimationController.unbounded(vsync: this);
  final _treeScroll = ScrollController();
  ResponseTab _tab = ResponseTab.tree;
  double _max = 600;

  static const double _peek = 72;
  static const double _failure = 156;
  double get _half => math.min(math.max(_max * 0.56, 320), _max);

  @override
  void dispose() {
    _h.dispose();
    _treeScroll.dispose();
    super.dispose();
  }

  void _springTo(double to, {double velocity = 0}) {
    final target = to.clamp(0.0, _max);
    if (context.reduceMotion) {
      _h.value = target;
      return;
    }
    final sim = SpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: 0.86),
      _h.value,
      target,
      velocity,
    );
    _h.animateWith(sim);
  }

  void _onRunState(BuildContext context, RunState s) {
    switch (s) {
      case RunIdle():
        _springTo(0);
      case RunSending():
        if (_h.value < _peek) _springTo(_peek);
      case RunSuccess(:final fromHistory, :final response):
        if (!fromHistory) Haptics.success();
        if (_tab == ResponseTab.tree && response.sizeBytes == 0) _tab = ResponseTab.headers;
        if (_h.value < _half - 1) _springTo(_half);
      case RunFailure(:final cancelled):
        if (!cancelled) Haptics.error();
        if (cancelled) {
          _springTo(_peek);
        } else if (_h.value < _failure) {
          _springTo(_failure);
        }
    }
  }

  void _onBack(RunState s) {
    final bloc = context.read<RequestRunBloc>();
    if (s is RunSending) {
      bloc.add(const RunCancelRequested());
    } else if (s is RunSuccess && _h.value > _half + 1) {
      _springTo(_half);
    } else {
      bloc.add(const RunDismissed());
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _h.stop();
    _h.value = (_h.value - d.delta.dy).clamp(_peek * 0.4, _max);
  }

  void _onDragEnd(DragEndDetails d, RunState s) {
    final v = -(d.primaryVelocity ?? 0); // + is upward
    final minSnap = s is RunFailure && !s.cancelled ? _failure : _peek;
    final snaps = <double>[minSnap, if (s is RunSuccess) _half, _max];
    if (_h.value < _peek * 0.8 && v <= 0 && s is! RunSending) {
      context.read<RequestRunBloc>().add(const RunDismissed());
      return;
    }
    double target;
    if (v.abs() > 700) {
      target =
          v > 0
              ? snaps.firstWhere((x) => x > _h.value + 1, orElse: () => snaps.last)
              : snaps.lastWhere((x) => x < _h.value - 1, orElse: () => snaps.first);
    } else {
      target = snaps.reduce((a, b) => (a - _h.value).abs() < (b - _h.value).abs() ? a : b);
    }
    _springTo(target, velocity: v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return LayoutBuilder(
      builder: (context, box) {
        _max = box.maxHeight - Space.xs;
        return BlocConsumer<RequestRunBloc, RunState>(
          listener: _onRunState,
          builder:
              (context, s) => PopScope(
                // Android back closes the sheet before leaving the page. iOS
                // keeps its swipe-back, which always pops the page.
                canPop: Theme.of(context).platform != TargetPlatform.android || s is RunIdle,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) _onBack(s);
                },
                child: AnimatedBuilder(
                  animation: _h,
                  builder: (context, child) {
                    final h = _h.value.clamp(0.0, _max);
                    if (h <= 0.5) return const SizedBox.shrink();
                    return Align(
                      alignment: Alignment.bottomCenter,
                      child: SizedBox(height: h, width: double.infinity, child: child),
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: Radii.sheet,
                      border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: Theme.of(context).brightness == Brightness.dark ? 0.5 : 0.12,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: Radii.sheet,
                      // While springing through small heights, lay the content out
                      // at a usable size and clip it instead of squashing it.
                      child: LayoutBuilder(
                        builder: (context, b) {
                          final h = math.max<double>(b.maxHeight, 180);
                          return OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: h,
                            maxHeight: h,
                            child: _content(context, s),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
        );
      },
    );
  }

  Widget _content(BuildContext context, RunState s) {
    final header = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _onDragUpdate,
      onVerticalDragEnd: (d) => _onDragEnd(d, s),
      onTap: () {
        if (s is RunSuccess && _h.value < _half - 1) _springTo(_half);
      },
      child: _Header(
        state: s,
        tab: _tab,
        onTab: (t) => setState(() => _tab = t),
        onClose: () => context.read<RequestRunBloc>().add(const RunDismissed()),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: switch (s) {
            RunSuccess(:final response, :final historyId) => BlocProvider(
              key: ValueKey(historyId),
              create: (_) => BodyCubit(response),
              child: BlocBuilder<BodyCubit, BodyState>(
                buildWhen: (a, b) => a.runtimeType != b.runtimeType,
                builder: (context, body) {
                  final content = ResponseBody(response: response, tab: _tab, treeScroll: _treeScroll);
                  if (body case BodyJson(:final index)) {
                    return MultiBlocProvider(
                      key: ObjectKey(index),
                      providers: [
                        BlocProvider(create: (_) => JsonTreeCubit(index)),
                        BlocProvider(create: (_) => JsonSearchBloc(index)),
                      ],
                      child: content,
                    );
                  }
                  return content;
                },
              ),
            ),
            RunFailure(:final message, :final cancelled) => _FailureBody(message: message, cancelled: cancelled),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state, required this.tab, required this.onTab, required this.onClose});
  final RunState state;
  final ResponseTab tab;
  final ValueChanged<ResponseTab> onTab;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final s = state;
    final summary = switch (s) {
      RunSending(:final received) => Row(
        key: const ValueKey('sending'),
        children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: c.accent)),
          const SizedBox(width: Space.s),
          Text(
            received > 0 ? 'Receiving ${formatBytes(received)}' : 'Waiting for response…',
            style: context.text.labelLarge?.copyWith(color: c.textSecondary),
          ),
        ],
      ),
      RunSuccess(:final response) => Row(
        key: ValueKey('ok-${response.receivedAt.microsecondsSinceEpoch}'),
        children: [
          StatusChip(code: response.statusCode, reason: response.reasonPhrase),
          const SizedBox(width: Space.m),
          Flexible(child: _Metrics(response: response)),
        ],
      ),
      RunFailure(:final cancelled) => Row(
        key: ValueKey('fail-$cancelled'),
        children: [
          Icon(
            cancelled ? Icons.block_rounded : Icons.error_rounded,
            size: 18,
            color: cancelled ? c.textSecondary : c.red,
          ),
          const SizedBox(width: Space.s),
          Text(
            cancelled ? 'Cancelled' : 'Request failed',
            style: context.text.labelLarge?.copyWith(color: cancelled ? c.textSecondary : c.red),
          ),
        ],
      ),
      RunIdle() => const SizedBox.shrink(key: ValueKey('idle')),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Grabber(),
        SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.only(left: Space.l, right: Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: context.motion(Motion.base),
                    switchInCurve: Motion.ease,
                    transitionBuilder:
                        (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
                            child: child,
                          ),
                        ),
                    layoutBuilder:
                        (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, if (current != null) current],
                        ),
                    child: summary,
                  ),
                ),
                if (s is RunSuccess) _CopyBodyButton(path: s.response.bodyPath),
                if (s is! RunSending) ToolButton(icon: Icons.close_rounded, tooltip: 'Close', onPressed: onClose),
              ],
            ),
          ),
        ),
        if (s is RunSending)
          LinearProgressIndicator(value: s.progress, minHeight: 2)
        else if (s is RunSuccess)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.l, Space.xs, Space.l, Space.s),
            child: SlidingSegmented<ResponseTab>(
              values: ResponseTab.values,
              selected: tab,
              height: 34,
              label:
                  (t) => switch (t) {
                    ResponseTab.tree => 'Tree',
                    ResponseTab.raw => 'Raw',
                    ResponseTab.headers => 'Headers · ${s.response.headers.length}',
                  },
              onChanged: onTab,
            ),
          ),
        Container(height: 0.5, color: c.hairline),
      ],
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({required this.response});
  final ResponseRecord response;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final style = TextStyle(
      fontSize: 13,
      color: c.textSecondary,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final download = math.max(0, response.totalMs - response.ttfbMs);
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: 'Time to first byte ${formatMs(response.ttfbMs)}\nDownload ${formatMs(download)}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 14, color: c.textTertiary),
          const SizedBox(width: 4),
          Text(formatMs(response.totalMs), style: style),
          const SizedBox(width: Space.m),
          Icon(Icons.data_object_rounded, size: 14, color: c.textTertiary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(formatBytes(response.sizeBytes), style: style, overflow: TextOverflow.fade, softWrap: false),
          ),
        ],
      ),
    );
  }
}

class _CopyBodyButton extends StatefulWidget {
  const _CopyBodyButton({required this.path});
  final String path;
  @override
  State<_CopyBodyButton> createState() => _CopyBodyButtonState();
}

class _CopyBodyButtonState extends State<_CopyBodyButton> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Copy body',
    visualDensity: VisualDensity.compact,
    onPressed: () async {
      final text = await readBodyText(widget.path, maxBytes: 20 << 20);
      await Clipboard.setData(ClipboardData(text: text));
      Haptics.light();
      if (!mounted) return;
      setState(() => _done = true);
      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted) setState(() => _done = false);
    },
    icon: AnimatedSwitcher(
      duration: context.motion(Motion.fast),
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: Icon(
        _done ? Icons.check_rounded : Icons.content_copy_rounded,
        key: ValueKey(_done),
        size: 19,
        color: _done ? context.fb.accent : context.fb.textSecondary,
      ),
    ),
  );
}

class _FailureBody extends StatelessWidget {
  const _FailureBody({required this.message, required this.cancelled});
  final String message;
  final bool cancelled;

  @override
  Widget build(BuildContext context) {
    if (cancelled) return const SizedBox.shrink();
    final c = context.fb;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.l),
      child: Container(
        padding: const EdgeInsets.all(Space.m),
        decoration: BoxDecoration(color: c.red.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(Radii.m)),
        child: Text(message, style: context.text.bodyMedium?.copyWith(color: c.text, height: 1.4)),
      ),
    );
  }
}

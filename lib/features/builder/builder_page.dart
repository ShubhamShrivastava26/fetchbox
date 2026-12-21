import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/design/var_text.dart';
import 'package:fetchbox/features/builder/builder_tabs.dart';
import 'package:fetchbox/features/builder/fields.dart';
import 'package:fetchbox/features/builder/request_editor_cubit.dart';
import 'package:fetchbox/features/builder/request_run_bloc.dart';
import 'package:fetchbox/features/builder/send_button.dart';
import 'package:fetchbox/features/environments/environment_cubit.dart';
import 'package:fetchbox/features/environments/environments_sheet.dart';
import 'package:fetchbox/features/home/home_blocs.dart';
import 'package:fetchbox/features/response/response_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Opens the builder for [draft]. [heroTag] links the method badge and title
/// to the row they came from.
Future<void> openBuilder(
  BuildContext context, {
  required RequestDraft draft,
  String? heroTag,
  HistoryEntry? history,
  bool sendNow = false,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder:
          (_) => BuilderPage(draft: draft, heroTag: heroTag ?? 'new-${draft.id}', history: history, sendNow: sendNow),
    ),
  );
}

class BuilderPage extends StatelessWidget {
  const BuilderPage({required this.draft, required this.heroTag, super.key, this.history, this.sendNow = false});
  final RequestDraft draft;
  final String heroTag;
  final HistoryEntry? history;
  final bool sendNow;

  @override
  Widget build(BuildContext context) {
    final data = context.read<DataLayer>();
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => RequestEditorCubit(data.repository, draft)),
        BlocProvider(
          create: (_) {
            final bloc = RequestRunBloc(data.repository, data.executor);
            if (history != null) bloc.add(RunShowHistory(history!));
            return bloc;
          },
        ),
      ],
      child: _BuilderView(heroTag: heroTag, sendNow: sendNow),
    );
  }
}

class _BuilderView extends StatefulWidget {
  const _BuilderView({required this.heroTag, required this.sendNow});
  final String heroTag;
  final bool sendNow;

  @override
  State<_BuilderView> createState() => _BuilderViewState();
}

class _BuilderViewState extends State<_BuilderView> with SingleTickerProviderStateMixin {
  final _active = ValueNotifier<VarTextController?>(null);
  late final _tabs = TabController(length: BuilderTab.values.length, vsync: this);

  @override
  void initState() {
    super.initState();
    final d = context.read<RequestEditorCubit>().draft;
    if (d.method.allowsBody && d.body is! NoBody) _tabs.index = BuilderTab.body.index;
    if (widget.sendNow) WidgetsBinding.instance.addPostFrameCallback((_) => _send());
  }

  @override
  void dispose() {
    _active.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _send() {
    final run = context.read<RequestRunBloc>();
    if (run.state is RunSending) {
      run.add(const RunCancelRequested());
      return;
    }
    final editor = context.read<RequestEditorCubit>();
    final resolver = context.read<EnvironmentCubit>().state.resolver;
    switch (editor.validate(resolver)) {
      case Unresolvable():
        Haptics.error();
        return;
      case Resolved():
        FocusScope.of(context).unfocus();
        Haptics.light();
        editor.flush();
        run.add(RunSendRequested(editor.draft, resolver));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ActiveFieldScope(
      notifier: _active,
      child: Scaffold(
        backgroundColor: c.background,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(heroTag: widget.heroTag),
              Expanded(
                child: Stack(
                  children: [
                    Column(
                      children: [
                        _UrlBar(heroTag: widget.heroTag, onSubmit: _send),
                        const _VarStrip(),
                        Align(alignment: Alignment.centerLeft, child: _BuilderTabBar(controller: _tabs)),
                        Container(height: 0.5, color: c.hairline),
                        Expanded(child: BuilderTabViews(controller: _tabs)),
                      ],
                    ),
                    const Positioned.fill(child: ResponseSheet()),
                  ],
                ),
              ),
              if (keyboard) const _AccessoryRow() else _BottomBar(onSend: _send),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- top bar

class _TopBar extends StatelessWidget {
  const _TopBar({required this.heroTag});
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final draft = context.select<RequestEditorCubit, RequestDraft>((e) => e.state.draft);
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          ),
          Expanded(
            child: Semantics(
              button: true,
              hint: 'Rename',
              child: GestureDetector(
                onTap: () => _rename(context, draft),
                child: Hero(
                  tag: '$heroTag-title',
                  flightShuttleBuilder: badgeFlightShuttle,
                  child: Material(
                    type: MaterialType.transparency,
                    child: Text(
                      draft.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium,
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: draft.pinned ? 'Unpin' : 'Pin',
            onPressed: () {
              Haptics.selection();
              context.read<RequestEditorCubit>().togglePinned();
            },
            icon: AnimatedSwitcher(
              duration: context.motion(Motion.fast),
              transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
              child: Icon(
                draft.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                key: ValueKey(draft.pinned),
                size: 21,
                color: draft.pinned ? c.accent : c.textSecondary,
              ),
            ),
          ),
          _OverflowMenu(draft: draft),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, RequestDraft draft) async {
    final name = await promptText(context, title: 'Request name', initial: draft.name, hint: draft.displayName);
    if (name != null && context.mounted) context.read<RequestEditorCubit>().setName(name.trim());
  }
}

class _OverflowMenu extends StatelessWidget {
  const _OverflowMenu({required this.draft});
  final RequestDraft draft;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    PopupMenuItem<String> item(String v, IconData icon, String label, {Color? color}) => PopupMenuItem(
      value: v,
      height: 46,
      child: Row(
        children: [
          Icon(icon, size: 19, color: color ?? c.text),
          const SizedBox(width: Space.m),
          Text(label, style: TextStyle(color: color ?? c.text)),
        ],
      ),
    );
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: Icon(Icons.more_horiz_rounded, color: c.textSecondary),
      onSelected: (v) => _onSelected(context, v),
      itemBuilder:
          (_) => [
            item('curl', Icons.terminal_rounded, 'Copy as cURL'),
            item('move', Icons.folder_outlined, 'Save to collection…'),
            item('settings', Icons.tune_rounded, 'Request settings'),
            item('duplicate', Icons.copy_all_rounded, 'Duplicate'),
            if (draft.saved) item('delete', Icons.delete_outline_rounded, 'Delete', color: c.red),
          ],
    );
  }

  Future<void> _onSelected(BuildContext context, String v) async {
    final editor = context.read<RequestEditorCubit>();
    final repo = context.read<DataLayer>().repository;
    switch (v) {
      case 'curl':
        final env = context.read<EnvironmentCubit>().state;
        final text = toCurl(editor.draft, lookup: env.resolver.lookup, secretKeys: env.secretKeys);
        await Clipboard.setData(ClipboardData(text: text));
        Haptics.light();
        if (context.mounted) {
          toast(
            context,
            env.secretKeys.isEmpty ? 'Copied as cURL' : 'Copied as cURL · secrets left as {{variables}}',
            icon: Icons.check_rounded,
          );
        }
      case 'move':
        await showMoveSheet(context, editor);
      case 'settings':
        await showRequestSettings(context, editor);
      case 'duplicate':
        await editor.flush();
        final copy = await repo.duplicateRequest(editor.draft);
        if (context.mounted) {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => BuilderPage(draft: copy, heroTag: 'dup-${copy.id}')),
          );
        }
      case 'delete':
        final ok = await confirm(context, title: 'Delete request?', message: 'Its history stays.', action: 'Delete');
        if (!ok || !context.mounted) return;
        await repo.deleteRequest(editor.draft.id);
        if (context.mounted) Navigator.of(context).pop();
    }
  }
}

// ---------------------------------------------------------------- URL bar

class _UrlBar extends StatelessWidget {
  const _UrlBar({required this.heroTag, required this.onSubmit});
  final String heroTag;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final editor = context.read<RequestEditorCubit>();
    final method = context.select<RequestEditorCubit, HttpMethod>((e) => e.state.draft.method);
    final url = context.select<RequestEditorCubit, String>((e) => e.state.draft.url);
    final error = context.select<RequestEditorCubit, String?>((e) => e.state.urlError);
    final shake = context.select<RequestEditorCubit, int>((e) => e.state.shake);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.xs, Space.l, Space.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Shake(
            trigger: shake,
            child: AnimatedContainer(
              duration: context.motion(Motion.base),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.l),
                border: Border.all(color: error != null ? c.red : c.hairline, width: error != null ? 1.2 : 0.5),
              ),
              padding: const EdgeInsets.all(Space.xs + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    button: true,
                    hint: 'Change method',
                    child: GestureDetector(
                      onTap: () => _pickMethod(context, method),
                      child: Hero(
                        tag: '$heroTag-method',
                        flightShuttleBuilder: badgeFlightShuttle,
                        child: MethodBadge(method, size: MethodBadgeSize.large),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.xs),
                  Expanded(
                    child: VarField(
                      value: url,
                      hint: 'https://api.example.com/v1/…',
                      maxLines: 4,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      onChanged: editor.setUrl,
                      decoration: const InputDecoration(
                        hintText: 'https://api.example.com/v1/…',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: Space.s, vertical: 9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: context.motion(Motion.base),
            curve: Motion.ease,
            alignment: Alignment.topLeft,
            child:
                error == null
                    ? const SizedBox(width: double.infinity)
                    : TweenAnimationBuilder<double>(
                      key: ValueKey(error),
                      tween: Tween(begin: -6, end: 0),
                      duration: context.motion(Motion.base),
                      curve: Motion.ease,
                      builder: (context, dy, child) => Transform.translate(offset: Offset(0, dy), child: child),
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.s, left: Space.xs),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline_rounded, size: 15, color: c.red),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                error,
                                style: TextStyle(color: c.red, fontSize: 12.5, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickMethod(BuildContext context, HttpMethod current) async {
    Haptics.selection();
    final picked = await showFbSheet<HttpMethod>(
      context,
      builder:
          (ctx) => SheetFrame(
            title: 'Method',
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.l, Space.xs, Space.l, Space.l),
                child: Wrap(
                  spacing: Space.s,
                  runSpacing: Space.s,
                  children: [
                    for (final m in HttpMethod.values)
                      Semantics(
                        button: true,
                        selected: m == current,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Radii.m),
                          onTap: () => Navigator.pop(ctx, m),
                          child: Container(
                            width: (MediaQuery.sizeOf(ctx).width - Space.l * 2 - Space.s * 2) / 3,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: m == current ? ctx.fb.method(m).withValues(alpha: 0.14) : ctx.fb.background,
                              borderRadius: BorderRadius.circular(Radii.m),
                              border: Border.all(
                                color: m == current ? ctx.fb.method(m) : ctx.fb.hairline,
                                width: m == current ? 1.4 : 0.5,
                              ),
                            ),
                            child: Text(
                              m.label,
                              style: Mono.style(size: 14, color: ctx.fb.method(m), weight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
    );
    if (picked != null && context.mounted) context.read<RequestEditorCubit>().setMethod(picked);
  }
}

/// Variables used by the request, as chips whose colour fades from red to
/// accent when they resolve.
class _VarStrip extends StatelessWidget {
  const _VarStrip();

  @override
  Widget build(BuildContext context) {
    final draft = context.select<RequestEditorCubit, RequestDraft>((e) => e.state.draft);
    final env = context.watch<EnvironmentCubit>().state;
    final names = <String>{};
    void scan(String s) => names.addAll(findVariables(s).map((v) => v.name));
    scan(draft.url);
    for (final h in draft.headers.where((h) => h.enabled)) {
      scan(h.key);
      scan(h.value);
    }
    scan(draft.auth.toJson().values.whereType<String>().join(' '));
    switch (draft.body) {
      case JsonBody(:final text) || RawBody(:final text):
        scan(text);
      case UrlEncodedBody(:final fields) || FormDataBody(:final fields):
        for (final f in fields) {
          scan(f.value);
        }
      case NoBody():
        break;
    }

    return AnimatedSize(
      duration: context.motion(Motion.base),
      curve: Motion.ease,
      alignment: Alignment.topCenter,
      child:
          names.isEmpty
              ? const SizedBox(width: double.infinity)
              : SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
                  children: [
                    for (final n in names)
                      Padding(
                        padding: const EdgeInsets.only(right: Space.s),
                        child: _VarChip(name: n, value: env.resolver.lookup(n), secret: env.secretKeys.contains(n)),
                      ),
                  ],
                ),
              ),
    );
  }
}

class _VarChip extends StatelessWidget {
  const _VarChip({required this.name, required this.value, required this.secret});
  final String name;
  final String? value;
  final bool secret;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final ok = value != null;
    final color = ok ? c.accent : c.red;
    final shown =
        !ok
            ? 'undefined'
            : secret
            ? '••••••'
            : value!;
    return GestureDetector(
      onTap: () => showEnvironmentsSheet(context),
      child: AnimatedContainer(
        duration: context.motion(Motion.slow),
        curve: Motion.ease,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedDefaultTextStyle(
              duration: context.motion(Motion.slow),
              style: Mono.style(size: 12, color: color, weight: FontWeight.w600),
              child: Text(name),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                shown,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Mono.style(size: 12, color: ok ? c.textSecondary : c.red.withValues(alpha: 0.8)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- tabs

class _BuilderTabBar extends StatelessWidget {
  const _BuilderTabBar({required this.controller});
  final TabController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final draft = context.select<RequestEditorCubit, RequestDraft>((e) => e.state.draft);
    int count(BuilderTab t) => switch (t) {
      BuilderTab.params => draft.params.where((p) => p.enabled).length,
      BuilderTab.headers => draft.headers.where((p) => p.enabled).length,
      BuilderTab.body => draft.body is NoBody ? 0 : 1,
      BuilderTab.auth => draft.auth is NoAuth ? 0 : 1,
    };
    return TabBar(
      controller: controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: Space.s),
      labelPadding: const EdgeInsets.symmetric(horizontal: Space.m),
      dividerHeight: 0,
      indicatorSize: TabBarIndicatorSize.label,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: c.accent, width: 2.5),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
      ),
      labelColor: c.text,
      unselectedLabelColor: c.textSecondary,
      labelStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
      unselectedLabelStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, letterSpacing: -0.1),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      onTap: (_) => Haptics.selection(),
      tabs: [
        for (final t in BuilderTab.values)
          Tab(
            height: 42,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t.label),
                AnimatedSwitcher(
                  duration: context.motion(Motion.fast),
                  transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                  child:
                      count(t) == 0 || t == BuilderTab.body || t == BuilderTab.auth
                          ? (count(t) == 0
                              ? const SizedBox.shrink()
                              : Padding(
                                key: const ValueKey('dot'),
                                padding: const EdgeInsets.only(left: 5),
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                                ),
                              ))
                          : Padding(
                            key: ValueKey(count(t)),
                            padding: const EdgeInsets.only(left: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: c.sunken,
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: Text(
                                '${count(t)}',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.textSecondary),
                              ),
                            ),
                          ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------- bottom bar

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.onSend});
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Container(
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.hairline, width: 0.5))),
      padding: EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m + MediaQuery.paddingOf(context).bottom),
      child: Row(children: [const EnvChip(compact: true), const Spacer(), SendButton(onPressed: onSend)]),
    );
  }
}

/// Above the keyboard: `{{ }}`, `/`, `?`, `&`, `=`, `:`, plus variable
/// suggestions while typing inside `{{`.
class _AccessoryRow extends StatelessWidget {
  const _AccessoryRow();

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final notifier = ActiveFieldScope.of(context);
    final controller = notifier?.value;
    final names = context.select<EnvironmentCubit, List<String>>((e) => e.state.variableNames);

    return Container(
      height: 46,
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.hairline, width: 0.5))),
      child:
          controller == null
              ? Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => FocusScope.of(context).unfocus(), child: const Text('Done')),
              )
              : ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final typing = controller.typingVariable;
                  final suggestions =
                      typing == null
                          ? const <String>[]
                          : names.where((n) => n.toLowerCase().startsWith(typing.toLowerCase())).toList();
                  return Row(
                    children: [
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: context.motion(Motion.fast),
                          child: ListView(
                            key: ValueKey(typing != null),
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: 7),
                            children:
                                typing != null
                                    ? [
                                      if (suggestions.isEmpty)
                                        Center(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: Space.s),
                                            child: Text('No matching variables', style: context.text.bodySmall),
                                          ),
                                        ),
                                      for (final n in suggestions)
                                        _AccessoryKey(
                                          label: n,
                                          accent: true,
                                          onTap: () => controller.completeVariable(n),
                                        ),
                                    ]
                                    : [
                                      for (final (label, snippet) in const [
                                        ('{{ }}', '{{|}}'),
                                        ('/', '/'),
                                        ('?', '?'),
                                        ('&', '&'),
                                        ('=', '='),
                                        (':', ':'),
                                        ('"', '"'),
                                      ])
                                        _AccessoryKey(label: label, onTap: () => controller.insert(snippet)),
                                    ],
                          ),
                        ),
                      ),
                      Container(width: 0.5, height: 24, color: c.hairline),
                      IconButton(
                        tooltip: 'Hide keyboard',
                        onPressed: () => FocusScope.of(context).unfocus(),
                        icon: Icon(Icons.keyboard_hide_outlined, size: 20, color: c.textSecondary),
                      ),
                    ],
                  );
                },
              ),
    );
  }
}

class _AccessoryKey extends StatelessWidget {
  const _AccessoryKey({required this.label, required this.onTap, this.accent = false});
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: accent ? c.accentSoft : c.sunken,
        borderRadius: BorderRadius.circular(Radii.s),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.s),
          onTap: () {
            Haptics.selection();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: Text(label, style: Mono.style(size: 14, color: accent ? c.accent : c.text, weight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ side sheets

Future<void> showMoveSheet(BuildContext context, RequestEditorCubit editor) {
  final collections = context.read<CollectionsBloc>();
  final repo = context.read<DataLayer>().repository;
  return showFbSheet<void>(
    context,
    builder:
        (ctx) => BlocProvider.value(
          value: collections,
          child: BlocBuilder<CollectionsBloc, CollectionsState>(
            builder: (ctx, s) {
              final c = ctx.fb;
              final d = editor.draft;
              Widget option(
                String label, {
                required String? collectionId,
                String? folderId,
                int depth = 0,
                IconData icon = Icons.folder_outlined,
              }) {
                final selected = d.collectionId == collectionId && d.folderId == folderId;
                return ListTile(
                  contentPadding: EdgeInsets.only(left: Space.l + depth * Space.xl, right: Space.l),
                  leading: Icon(icon, size: 20, color: selected ? c.accent : c.textSecondary),
                  title: Text(
                    label,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? c.accent : c.text,
                    ),
                  ),
                  trailing: selected ? Icon(Icons.check_rounded, color: c.accent) : null,
                  onTap: () {
                    Haptics.selection();
                    editor.moveTo(collectionId: collectionId, folderId: folderId);
                    Navigator.pop(ctx);
                    toast(context, 'Saved to $label', icon: Icons.check_rounded);
                  },
                );
              }

              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
                child: SheetFrame(
                  title: 'Save to',
                  trailing: TextButton.icon(
                    onPressed: () async {
                      final name = await promptText(ctx, title: 'New collection', hint: 'e.g. Payments API');
                      if (name == null || name.trim().isEmpty) return;
                      final col = await repo.createCollection(name.trim());
                      editor.moveTo(collectionId: col.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New'),
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.only(bottom: Space.l + MediaQuery.paddingOf(ctx).bottom),
                    children: [
                      option('Drafts', collectionId: null, icon: Icons.edit_note_rounded),
                      for (final col in s.collections) ...[
                        option(col.name, collectionId: col.id, icon: Icons.inventory_2_outlined),
                        for (final f in s.foldersOf(col.id))
                          option(f.name, collectionId: col.id, folderId: f.id, depth: 1),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
  );
}

Future<void> showRequestSettings(BuildContext context, RequestEditorCubit editor) {
  return showFbSheet<void>(
    context,
    builder:
        (ctx) => BlocProvider.value(
          value: editor,
          child: BlocBuilder<RequestEditorCubit, EditorState>(
            builder: (ctx, s) {
              final c = ctx.fb;
              final st = s.draft.settings;
              const timeouts = [5000, 10000, 30000, 60000, 120000];
              return SheetFrame(
                title: 'Request settings',
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.l + 4, Space.s, Space.l + 4, Space.l),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Timeout', style: ctx.text.titleSmall),
                        const SizedBox(height: Space.s),
                        SlidingSegmented<int>(
                          values: timeouts,
                          selected: timeouts.contains(st.timeoutMs) ? st.timeoutMs : 30000,
                          label: (v) => '${v ~/ 1000}s',
                          onChanged: (v) => editor.setSettings(st.copyWith(timeoutMs: v)),
                        ),
                        const SizedBox(height: Space.l),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Follow redirects'),
                          value: st.followRedirects,
                          onChanged: (v) => editor.setSettings(st.copyWith(followRedirects: v)),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Trust self-signed certificates'),
                          subtitle: Text(
                            'For local development only. Any certificate is accepted.',
                            style: TextStyle(color: st.trustSelfSigned ? c.amber : c.textSecondary, fontSize: 12.5),
                          ),
                          value: st.trustSelfSigned,
                          onChanged: (v) => editor.setSettings(st.copyWith(trustSelfSigned: v)),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
  );
}

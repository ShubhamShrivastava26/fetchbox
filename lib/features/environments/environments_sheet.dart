import 'dart:async';

import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/environments/environment_cubit.dart';
import 'package:fetchbox/features/home/home_blocs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// The active environment, tappable from Home and the builder's bottom bar.
class EnvChip extends StatelessWidget {
  const EnvChip({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final active = context.select<EnvironmentCubit, Environment?>((cubit) => cubit.state.active);
    final name = active?.name ?? 'No environment';
    return Semantics(
      button: true,
      label: 'Environment: $name',
      child: Material(
        color: active == null ? c.sunken : c.accentSoft,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => showEnvironmentsSheet(context),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 7 : 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: context.motion(Motion.base),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: active == null ? c.textTertiary : c.accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 7),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? 110 : 150),
                  child: AnimatedSwitcher(
                    duration: context.motion(Motion.fast),
                    child: Text(
                      name,
                      key: ValueKey(name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: active == null ? c.textSecondary : c.accent,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.expand_more_rounded, size: 16, color: active == null ? c.textSecondary : c.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showEnvironmentsSheet(BuildContext context) {
  final env = context.read<EnvironmentCubit>();
  final collections = context.read<CollectionsBloc>();
  return showFbSheet<void>(
    context,
    expand: true,
    builder:
        (_) => MultiBlocProvider(
          providers: [BlocProvider.value(value: env), BlocProvider.value(value: collections)],
          child: const _EnvironmentsSheet(),
        ),
  );
}

class _EnvironmentsSheet extends StatefulWidget {
  const _EnvironmentsSheet();
  @override
  State<_EnvironmentsSheet> createState() => _EnvironmentsSheetState();
}

class _EnvironmentsSheetState extends State<_EnvironmentsSheet> {
  String? _editing;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<EnvironmentCubit>().state;
    final cubit = context.read<EnvironmentCubit>();
    final c = context.fb;
    final globals = state.globals;

    return SheetFrame(
      title: 'Environments',
      subtitle: 'Variables resolve from the active environment, then Globals',
      child: ListView(
        padding: EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.xxl + MediaQuery.paddingOf(context).bottom),
        children: [
          _EnvTile(
            name: 'No environment',
            subtitle: 'Only Globals',
            active: state.activeId == null,
            onTap: () {
              Haptics.selection();
              cubit.activate(null);
            },
          ),
          for (final e in state.userEnvironments) ...[
            const SizedBox(height: Space.s),
            _EnvTile(
              name: e.name,
              subtitle: _usage(context, e),
              active: state.activeId == e.id,
              expanded: _editing == e.id,
              onTap: () {
                Haptics.selection();
                cubit.activate(e.id);
              },
              onEdit: () => setState(() => _editing = _editing == e.id ? null : e.id),
              onRename: () => _rename(context, e),
              onDelete: () => _delete(context, e),
              child: _VariablesEditor(env: e),
            ),
          ],
          const SizedBox(height: Space.m),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              side: BorderSide(color: c.hairline),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
              foregroundColor: c.text,
            ),
            onPressed: () async {
              final name = await promptText(context, title: 'New environment', hint: 'e.g. Staging');
              if (name == null || name.trim().isEmpty) return;
              final env = await cubit.create(name.trim());
              setState(() => _editing = env.id);
            },
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('New environment', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (globals != null) ...[
            const SectionLabel('Globals · always active', padding: EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.s)),
            Container(
              padding: const EdgeInsets.all(Space.m),
              decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(Radii.l)),
              child: _VariablesEditor(env: globals),
            ),
          ],
        ],
      ),
    );
  }

  String _usage(BuildContext context, Environment e) {
    final names = e.variables.map((v) => v.key).where((k) => k.isNotEmpty);
    final n = context.select<CollectionsBloc, int>((b) => b.state.usageOf(names));
    final vars = e.variables.length;
    return '$vars ${vars == 1 ? 'variable' : 'variables'} · used in $n ${n == 1 ? 'request' : 'requests'}';
  }

  Future<void> _rename(BuildContext context, Environment e) async {
    final name = await promptText(context, title: 'Rename environment', initial: e.name);
    if (name != null && name.trim().isNotEmpty && context.mounted) {
      await context.read<EnvironmentCubit>().rename(e.id, name.trim());
    }
  }

  Future<void> _delete(BuildContext context, Environment e) async {
    final ok = await confirm(
      context,
      title: 'Delete “${e.name}”?',
      message: 'Its ${e.variables.length} variables and any stored secrets are removed.',
      action: 'Delete',
    );
    if (ok && context.mounted) await context.read<EnvironmentCubit>().delete(e.id);
  }
}

class _EnvTile extends StatelessWidget {
  const _EnvTile({
    required this.name,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.expanded = false,
    this.onEdit,
    this.onRename,
    this.onDelete,
    this.child,
  });

  final String name;
  final String subtitle;
  final bool active;
  final bool expanded;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return AnimatedContainer(
      duration: context.motion(Motion.base),
      curve: Motion.ease,
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(Radii.l),
        border: Border.all(color: active ? c.accent : c.hairline, width: active ? 1.5 : 0.5),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(Radii.l),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.xs, Space.m),
              child: Row(
                children: [
                  AnimatedSwitcher(
                    duration: context.motion(Motion.fast),
                    transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                    child: Icon(
                      active ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      key: ValueKey(active),
                      size: 21,
                      color: active ? c.accent : c.textTertiary,
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: context.text.titleMedium),
                        const SizedBox(height: 2),
                        Text(subtitle, style: context.text.bodySmall),
                      ],
                    ),
                  ),
                  if (onEdit != null)
                    IconButton(
                      tooltip: expanded ? 'Done' : 'Edit variables',
                      onPressed: onEdit,
                      icon: AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: context.motion(Motion.base),
                        child: Icon(Icons.expand_more_rounded, color: c.textSecondary),
                      ),
                    ),
                  if (onRename != null)
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_horiz_rounded, color: c.textSecondary),
                      onSelected: (v) => v == 'rename' ? onRename!() : onDelete!(),
                      itemBuilder:
                          (_) => [
                            const PopupMenuItem(value: 'rename', height: 44, child: Text('Rename')),
                            PopupMenuItem(
                              value: 'delete',
                              height: 44,
                              child: Text('Delete', style: TextStyle(color: c.red)),
                            ),
                          ],
                    ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: context.motion(Motion.slow),
            curve: Motion.ease,
            alignment: Alignment.topCenter,
            child:
                expanded && child != null
                    ? Padding(padding: const EdgeInsets.fromLTRB(Space.m, 0, Space.m, Space.m), child: child)
                    : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Inline variable editing with a secret toggle per row.
class _VariablesEditor extends StatefulWidget {
  const _VariablesEditor({required this.env});
  final Environment env;

  @override
  State<_VariablesEditor> createState() => _VariablesEditorState();
}

class _VariablesEditorState extends State<_VariablesEditor> {
  /// The last deleted variable and where it was, offered back for a few seconds.
  /// Shown inline because a snackbar would sit behind this sheet.
  ({Variable variable, int index})? _deleted;
  Timer? _undoTimer;

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  Future<void> _delete(Variable current, int index) async {
    await context.read<EnvironmentCubit>().deleteVariable(current.id);
    if (!mounted || (current.key.isEmpty && current.value.isEmpty)) return;
    _undoTimer?.cancel();
    setState(() => _deleted = (variable: current, index: index));
    _undoTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _deleted = null);
    });
  }

  void _undo() {
    final d = _deleted;
    if (d == null) return;
    Haptics.selection();
    _undoTimer?.cancel();
    context.read<EnvironmentCubit>().upsertVariable(widget.env.id, d.variable, d.index);
    setState(() => _deleted = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final cubit = context.read<EnvironmentCubit>();
    final env = widget.env;
    final deleted = _deleted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, v) in env.variables.indexed)
          _VariableRow(
            key: ValueKey(v.id),
            variable: v,
            onChanged: (nv) => cubit.upsertVariable(env.id, nv, i),
            onDelete: (current) => _delete(current, i),
          ),
        if (deleted != null)
          Row(
            children: [
              Icon(Icons.delete_outline_rounded, size: 16, color: c.textTertiary),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  deleted.variable.key.isEmpty ? 'Variable deleted' : 'Deleted “${deleted.variable.key}”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: c.accent),
                onPressed: _undo,
                child: const Text('Undo', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          )
        else if (env.variables.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s),
            child: Text('No variables yet. Use them anywhere as {{name}}.', style: context.text.bodySmall),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: c.accent,
              padding: const EdgeInsets.symmetric(horizontal: Space.s),
            ),
            onPressed: () {
              Haptics.selection();
              cubit.upsertVariable(env.id, Variable(id: newId(), key: ''), env.variables.length);
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add variable', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}

class _VariableRow extends StatefulWidget {
  const _VariableRow({required this.variable, required this.onChanged, required this.onDelete, super.key});
  final Variable variable;
  final ValueChanged<Variable> onChanged;

  /// Called with the row as it reads on screen, so Undo restores unsaved edits too.
  final ValueChanged<Variable> onDelete;
  @override
  State<_VariableRow> createState() => _VariableRowState();
}

class _VariableRowState extends State<_VariableRow> {
  late final _key = TextEditingController(text: widget.variable.key);
  late final _value = TextEditingController(text: widget.variable.value);
  bool _reveal = false;

  /// Saves once typing pauses: one write per pause instead of one per key,
  /// so writes never race each other and the sheet doesn't reload per key.
  Timer? _save;

  void _schedulePush() {
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 300), _push);
  }

  @override
  void didUpdateWidget(_VariableRow old) {
    super.didUpdateWidget(old);
    // Secret values arrive asynchronously from secure storage.
    if (widget.variable.value != _value.text && old.variable.value != widget.variable.value && _value.text.isEmpty) {
      _value.text = widget.variable.value;
    }
  }

  @override
  void dispose() {
    if (_save?.isActive ?? false) {
      _save!.cancel();
      _push();
    }
    _key.dispose();
    _value.dispose();
    super.dispose();
  }

  void _push({bool? secret}) {
    _save?.cancel();
    widget.onChanged(
      widget.variable.copyWith(key: _key.text.trim(), value: _value.text, secret: secret ?? widget.variable.secret),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final secret = widget.variable.secret;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: TextField(
              controller: _key,
              onChanged: (_) => _schedulePush(),
              autocorrect: false,
              enableSuggestions: false,
              style: Mono.style(size: 13.5, color: c.accent, weight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: 'name',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: Space.s),
          Expanded(
            flex: 6,
            child: TextField(
              controller: _value,
              onChanged: (_) => _schedulePush(),
              obscureText: secret && !_reveal,
              autocorrect: false,
              enableSuggestions: false,
              style: Mono.style(size: 13.5, color: c.text),
              decoration: InputDecoration(
                hintText: 'value',
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                suffixIcon:
                    secret
                        ? GestureDetector(
                          onTap: () => setState(() => _reveal = !_reveal),
                          child: Icon(
                            _reveal ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            size: 17,
                            color: c.textTertiary,
                          ),
                        )
                        : null,
                suffixIconConstraints: const BoxConstraints(minWidth: 34),
              ),
            ),
          ),
          IconButton(
            tooltip: secret ? 'Secret · stored in the Keychain/Keystore' : 'Mark as secret',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              Haptics.selection();
              _push(secret: !secret);
            },
            icon: AnimatedSwitcher(
              duration: context.motion(Motion.fast),
              transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
              child: Icon(
                secret ? Icons.lock_rounded : Icons.lock_open_rounded,
                key: ValueKey(secret),
                size: 18,
                color: secret ? c.amber : c.textTertiary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Delete variable',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              // Drop the pending save, or dispose would write the row straight back.
              _save?.cancel();
              widget.onDelete(widget.variable.copyWith(key: _key.text.trim(), value: _value.text));
            },
            icon: Icon(Icons.remove_circle_outline_rounded, size: 18, color: c.textTertiary),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- dialogs

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? initial,
  String? hint,
  String action = 'Save',
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      final c = ctx.fb;
      return AlertDialog(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l)),
        title: Text(title, style: ctx.text.titleLarge),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(action, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
          ),
        ],
      );
    },
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final c = ctx.fb;
      return AlertDialog(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l)),
        title: Text(title, style: ctx.text.titleLarge),
        content: Text(message, style: ctx.text.bodyMedium?.copyWith(color: c.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: TextStyle(color: c.red, fontWeight: FontWeight.w700)),
          ),
        ],
      );
    },
  );
  return ok ?? false;
}

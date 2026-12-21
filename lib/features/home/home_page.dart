import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/builder/builder_page.dart';
import 'package:fetchbox/features/environments/environment_cubit.dart';
import 'package:fetchbox/features/environments/environments_sheet.dart';
import 'package:fetchbox/features/home/home_blocs.dart';
import 'package:fetchbox/features/import/import_sheet.dart';
import 'package:fetchbox/features/import/incoming.dart';
import 'package:fetchbox/features/settings/settings_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum HomeSegment { saved, history }

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeSegment _segment = HomeSegment.saved;
  var _query = '';
  var _fabExtended = true;
  String? _clipboardCurl;
  final _pendingDelete = <String>{};
  StreamSubscription<String>? _shareSub;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final incoming = context.read<Incoming>();
    _shareSub = incoming.shared.listen(_onShared);
    incoming.initialShare().then((t) {
      if (t != null && mounted) _onShared(t);
    });
    _checkClipboard();
    _lifecycle = AppLifecycleListener(onResume: _checkClipboard);
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _onShared(String text) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    showImportSheet(context, initial: text);
  }

  Future<void> _checkClipboard() async {
    final t = await context.read<Incoming>().clipboardCurl();
    if (mounted && t != _clipboardCurl) setState(() => _clipboardCurl = t);
  }

  void _dismissClipboard() {
    final t = _clipboardCurl;
    if (t != null) context.read<Incoming>().markClipboardSeen(t);
    setState(() => _clipboardCurl = null);
  }

  void _newRequest() {
    Haptics.light();
    final draft = RequestDraft(id: newId());
    openBuilder(context, draft: draft, heroTag: 'new-${draft.id}');
  }

  /// Hides the row now; deletes for real only if Undo isn't tapped.
  void _deleteWithUndo({required String id, required String label, required Future<void> Function() commit}) {
    setState(() => _pendingDelete.add(id));
    Haptics.light();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger
        .showSnackBar(
          SnackBar(
            content: Text(label),
            duration: const Duration(seconds: 6),
            action: SnackBarAction(label: 'Undo', onPressed: () {}),
          ),
        )
        .closed
        .then((reason) async {
          if (reason == SnackBarClosedReason.action) {
            if (mounted) setState(() => _pendingDelete.remove(id));
          } else {
            await commit();
            if (mounted) setState(() => _pendingDelete.remove(id));
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        bottom: false,
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.metrics.axis != Axis.vertical) return false;
            final extended = n.metrics.pixels < 24 || (n.scrollDelta ?? 0) < -4;
            final collapse = (n.scrollDelta ?? 0) > 4;
            if (collapse && _fabExtended) setState(() => _fabExtended = false);
            if (extended && !_fabExtended && !collapse) setState(() => _fabExtended = true);
            return false;
          },
          child: Column(
            children: [
              _Header(
                segment: _segment,
                onSegment: (s) => setState(() => _segment = s),
                onQuery: (q) => setState(() => _query = q.trim().toLowerCase()),
                onImport: () => showImportSheet(context),
              ),
              AnimatedSize(
                duration: context.motion(Motion.base),
                curve: Motion.ease,
                child:
                    _clipboardCurl == null
                        ? const SizedBox(width: double.infinity)
                        : _ClipboardBanner(
                          onImport: () {
                            final t = _clipboardCurl!;
                            _dismissClipboard();
                            showImportSheet(context, initial: t);
                          },
                          onDismiss: _dismissClipboard,
                        ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: context.motion(Motion.base),
                  switchInCurve: Motion.ease,
                  switchOutCurve: Motion.ease,
                  child:
                      _segment == HomeSegment.saved
                          ? _SavedList(
                            key: const ValueKey('saved'),
                            query: _query,
                            hidden: _pendingDelete,
                            onNew: _newRequest,
                            onDelete:
                                (r) => _deleteWithUndo(
                                  id: r.id,
                                  label: 'Deleted “${r.displayName}”',
                                  commit: () => context.read<DataLayer>().repository.deleteRequest(r.id),
                                ),
                          )
                          : _HistoryList(
                            key: const ValueKey('history'),
                            query: _query,
                            hidden: _pendingDelete,
                            onDelete:
                                (e) => _deleteWithUndo(
                                  id: e.id,
                                  label: 'Removed from history',
                                  commit: () => context.read<DataLayer>().repository.deleteHistory(e.id),
                                ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _NewRequestButton(extended: _fabExtended, onPressed: _newRequest),
    );
  }
}

// ------------------------------------------------------------------ header

class _Header extends StatelessWidget {
  const _Header({required this.segment, required this.onSegment, required this.onQuery, required this.onImport});
  final HomeSegment segment;
  final ValueChanged<HomeSegment> onSegment;
  final ValueChanged<String> onQuery;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l + 4, Space.m, Space.s, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const EnvChip(),
              const Spacer(),
              ToolButton(icon: Icons.content_paste_go_rounded, tooltip: 'Import cURL', onPressed: onImport, size: 22),
              ToolButton(
                icon: Icons.tune_rounded,
                tooltip: 'Settings',
                onPressed: () => showSettingsSheet(context),
                size: 22,
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          Text('Fetchbox', style: context.text.displaySmall),
          const SizedBox(height: Space.m),
          Padding(
            padding: const EdgeInsets.only(right: Space.m),
            child: TextField(
              onChanged: onQuery,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              style: const TextStyle(fontSize: 15.5),
              decoration: InputDecoration(
                hintText: 'Search requests',
                prefixIcon: Icon(Icons.search_rounded, size: 20, color: c.textTertiary),
                prefixIconConstraints: const BoxConstraints(minWidth: 40),
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
          const SizedBox(height: Space.m),
          Padding(
            padding: const EdgeInsets.only(right: Space.m),
            child: SlidingSegmented<HomeSegment>(
              values: HomeSegment.values,
              selected: segment,
              label: (s) => s == HomeSegment.saved ? 'Saved' : 'History',
              onChanged: onSegment,
            ),
          ),
          const SizedBox(height: Space.xs),
        ],
      ),
    );
  }
}

class _ClipboardBanner extends StatelessWidget {
  const _ClipboardBanner({required this.onImport, required this.onDismiss});
  final VoidCallback onImport;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, 0),
      child: Material(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(Radii.m),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.m),
          onTap: onImport,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.xs, Space.s),
            child: Row(
              children: [
                Icon(Icons.terminal_rounded, size: 18, color: c.accent),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text(
                    'cURL command on your clipboard',
                    style: TextStyle(color: c.accent, fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
                Text('Import', style: TextStyle(color: c.accent, fontWeight: FontWeight.w700, fontSize: 13.5)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Dismiss',
                  onPressed: onDismiss,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.accent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NewRequestButton extends StatelessWidget {
  const _NewRequestButton({required this.extended, required this.onPressed});
  final bool extended;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Semantics(
      button: true,
      label: 'New request',
      child: Material(
        color: c.accent,
        shadowColor: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.l + 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.l + 2),
          onTap: onPressed,
          child: AnimatedSize(
            duration: context.motion(Motion.base),
            curve: Motion.ease,
            child: Container(
              height: 56,
              constraints: const BoxConstraints(minWidth: 56),
              padding: EdgeInsets.symmetric(horizontal: extended ? 20 : 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: c.onAccent, size: 24),
                  if (extended) ...[
                    const SizedBox(width: 8),
                    Text(
                      'New request',
                      style: TextStyle(color: c.onAccent, fontWeight: FontWeight.w700, fontSize: 15.5),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- saved

class _SavedList extends StatelessWidget {
  const _SavedList({required this.query, required this.hidden, required this.onNew, required this.onDelete, super.key});
  final String query;
  final Set<String> hidden;
  final VoidCallback onNew;
  final ValueChanged<RequestDraft> onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<CollectionsBloc>().state;
    if (!s.loaded) return const SizedBox.shrink();
    final requests = s.requests.where((r) => !hidden.contains(r.id)).toList();

    if (query.isNotEmpty) {
      final hits =
          requests
              .where((r) => r.displayName.toLowerCase().contains(query) || r.url.toLowerCase().contains(query))
              .toList();
      if (hits.isEmpty) {
        return EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matches',
          message: 'Nothing saved matches “$query”.',
        );
      }
      return ListView(
        padding: const EdgeInsets.only(top: Space.s, bottom: 120),
        children: [for (final r in hits) _RequestRow(request: r, onDelete: onDelete)],
      );
    }

    if (requests.isEmpty && s.collections.isEmpty) {
      return EmptyState(
        icon: Icons.bolt_rounded,
        title: 'No saved requests',
        message: 'Create one, or import a cURL command from anywhere.',
        action: FilledButton(onPressed: onNew, child: const Text('New request')),
      );
    }

    final pinned = requests.where((r) => r.pinned).toList();
    final drafts = requests.where((r) => r.collectionId == null).toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        if (pinned.isNotEmpty) ...[
          const SectionLabel('Pinned'),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.l),
              itemCount: pinned.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.s),
              itemBuilder: (context, i) => _PinnedChip(request: pinned[i]),
            ),
          ),
        ],
        for (final col in s.collections)
          _CollectionSection(
            collection: col,
            folders: s.foldersOf(col.id),
            requests: requests.where((r) => r.collectionId == col.id).toList(),
            onDelete: onDelete,
          ),
        if (drafts.isNotEmpty)
          _Section(
            title: 'Drafts',
            count: drafts.length,
            icon: Icons.edit_note_rounded,
            children: [for (final r in drafts) _RequestRow(request: r, onDelete: onDelete)],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: context.fb.textSecondary),
              onPressed: () async {
                final name = await promptText(
                  context,
                  title: 'New collection',
                  hint: 'e.g. Payments API',
                  action: 'Create',
                );
                if (name != null && name.trim().isNotEmpty && context.mounted) {
                  await context.read<DataLayer>().repository.createCollection(name.trim());
                }
              },
              icon: const Icon(Icons.create_new_folder_outlined, size: 19),
              label: const Text('New collection', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
  }
}

class _PinnedChip extends StatelessWidget {
  const _PinnedChip({required this.request});
  final RequestDraft request;
  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Material(
      color: c.surface,
      shape: StadiumBorder(side: BorderSide(color: c.hairline, width: 0.5)),
      child: Semantics(
        button: true,
        onLongPressHint: 'Send now',
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => openBuilder(context, draft: request, heroTag: 'pin-${request.id}'),
          onLongPress: () {
            Haptics.light();
            openBuilder(context, draft: request, heroTag: 'pin-${request.id}', sendNow: true);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Hero(
                  tag: 'pin-${request.id}-method',
                  flightShuttleBuilder: badgeFlightShuttle,
                  child: MethodBadge(request.method),
                ),
                const SizedBox(width: Space.s),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Hero(
                    tag: 'pin-${request.id}-title',
                    flightShuttleBuilder: badgeFlightShuttle,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Text(
                        request.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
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
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.count, required this.icon, required this.children, this.menu});
  final String title;
  final int count;
  final IconData icon;
  final List<Widget> children;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, 0),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.l),
          border: Border.all(color: c.hairline, width: 0.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.m + 2, Space.xs, Space.xs, Space.xs),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: c.textSecondary),
                  const SizedBox(width: Space.s),
                  Expanded(child: Text(title, style: context.text.titleMedium?.copyWith(fontSize: 15))),
                  Text('$count', style: context.text.bodySmall),
                  if (menu != null) menu! else const SizedBox(width: Space.m, height: 40),
                ],
              ),
            ),
            if (children.isNotEmpty) Container(height: 0.5, color: c.hairline),
            ..._separated(children, c),
          ],
        ),
      ),
    );
  }

  static List<Widget> _separated(List<Widget> items, FbColors c) => [
    for (var i = 0; i < items.length; i++) ...[
      if (i > 0) Padding(padding: const EdgeInsets.only(left: 72), child: Container(height: 0.5, color: c.hairline)),
      items[i],
    ],
  ];
}

class _CollectionSection extends StatelessWidget {
  const _CollectionSection({
    required this.collection,
    required this.folders,
    required this.requests,
    required this.onDelete,
  });
  final Collection collection;
  final List<Folder> folders;
  final List<RequestDraft> requests;
  final ValueChanged<RequestDraft> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final repo = context.read<DataLayer>().repository;
    final loose = requests.where((r) => r.folderId == null).toList();
    return _Section(
      title: collection.name,
      count: requests.length,
      icon: Icons.inventory_2_outlined,
      menu: PopupMenuButton<String>(
        icon: Icon(Icons.more_horiz_rounded, size: 20, color: c.textSecondary),
        onSelected: (v) async {
          switch (v) {
            case 'folder':
              final name = await promptText(context, title: 'New folder', action: 'Create');
              if (name != null && name.trim().isNotEmpty) await repo.createFolder(collection.id, name.trim());
            case 'rename':
              final name = await promptText(context, title: 'Rename collection', initial: collection.name);
              if (name != null && name.trim().isNotEmpty) await repo.renameCollection(collection.id, name.trim());
            case 'delete':
              final ok = await confirm(
                context,
                title: 'Delete “${collection.name}”?',
                message: 'Its ${requests.length} requests are deleted too. History stays.',
                action: 'Delete',
              );
              if (ok) await repo.deleteCollection(collection.id);
          }
        },
        itemBuilder:
            (_) => [
              const PopupMenuItem(value: 'folder', height: 44, child: Text('New folder')),
              const PopupMenuItem(value: 'rename', height: 44, child: Text('Rename')),
              PopupMenuItem(value: 'delete', height: 44, child: Text('Delete', style: TextStyle(color: c.red))),
            ],
      ),
      children: [
        for (final r in loose) _RequestRow(request: r, onDelete: onDelete),
        for (final f in folders)
          _FolderGroup(folder: f, requests: requests.where((r) => r.folderId == f.id).toList(), onDelete: onDelete),
      ],
    );
  }
}

class _FolderGroup extends StatefulWidget {
  const _FolderGroup({required this.folder, required this.requests, required this.onDelete});
  final Folder folder;
  final List<RequestDraft> requests;
  final ValueChanged<RequestDraft> onDelete;
  @override
  State<_FolderGroup> createState() => _FolderGroupState();
}

class _FolderGroupState extends State<_FolderGroup> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          onLongPressHint: 'Delete folder',
          child: InkWell(
            onTap: () {
              Haptics.selection();
              setState(() => _open = !_open);
            },
            onLongPress: () async {
              final ok = await confirm(
                context,
                title: 'Delete folder “${widget.folder.name}”?',
                message: 'Its ${widget.requests.length} requests are deleted too.',
                action: 'Delete',
              );
              if (ok && context.mounted) await context.read<DataLayer>().repository.deleteFolder(widget.folder.id);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.m + 2, Space.m, Space.m, Space.m),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: _open ? 0.25 : 0,
                    duration: context.motion(Motion.fast),
                    child: Icon(Icons.chevron_right_rounded, size: 18, color: c.textTertiary),
                  ),
                  const SizedBox(width: Space.xs),
                  Icon(_open ? Icons.folder_open_outlined : Icons.folder_outlined, size: 18, color: c.textSecondary),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(widget.folder.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ),
                  Text('${widget.requests.length}', style: context.text.bodySmall),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: context.motion(Motion.base),
          curve: Motion.ease,
          alignment: Alignment.topCenter,
          child:
              !_open
                  ? const SizedBox(width: double.infinity)
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final r in widget.requests) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 72),
                          child: Container(height: 0.5, color: c.hairline),
                        ),
                        _RequestRow(request: r, onDelete: widget.onDelete, indent: Space.l),
                      ],
                      if (widget.requests.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(56, 0, Space.l, Space.m),
                          child: Text('Empty folder', style: context.text.bodySmall),
                        ),
                    ],
                  ),
        ),
      ],
    );
  }
}

/// A saved request. Swipe right to pin, left to delete; long-press for more.
class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request, required this.onDelete, this.indent = 0});
  final RequestDraft request;
  final ValueChanged<RequestDraft> onDelete;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final tag = 'saved-${request.id}';
    final repo = context.read<DataLayer>().repository;
    return Dismissible(
      key: ValueKey('req-${request.id}'),
      background: _SwipeBg(
        color: c.accent,
        icon: request.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
        label: request.pinned ? 'Unpin' : 'Pin',
        alignLeft: true,
      ),
      secondaryBackground: _SwipeBg(
        color: c.red,
        icon: Icons.delete_outline_rounded,
        label: 'Delete',
        alignLeft: false,
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          Haptics.selection();
          await repo.setPinned(request.id, pinned: !request.pinned);
          return false;
        }
        return true;
      },
      onDismissed: (_) => onDelete(request),
      // Screen readers can't swipe a row, so pin and delete are offered as actions too.
      child: Semantics(
        button: true,
        onLongPressHint: 'Show actions',
        customSemanticsActions: {
          CustomSemanticsAction(label: request.pinned ? 'Unpin' : 'Pin'):
              () => repo.setPinned(request.id, pinned: !request.pinned),
          const CustomSemanticsAction(label: 'Delete'): () => onDelete(request),
        },
        child: InkWell(
          onTap: () => openBuilder(context, draft: request, heroTag: tag),
          onLongPress: () => _menu(context),
          child: Padding(
            padding: EdgeInsets.fromLTRB(Space.m + 2 + indent, Space.m, Space.m, Space.m),
            child: Row(
              children: [
                Hero(tag: '$tag-method', flightShuttleBuilder: badgeFlightShuttle, child: MethodBadge(request.method)),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Hero(
                        tag: '$tag-title',
                        flightShuttleBuilder: badgeFlightShuttle,
                        child: Material(
                          type: MaterialType.transparency,
                          child: Text(
                            request.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.15),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        resolvedHost(context, request),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (request.pinned) Icon(Icons.push_pin_rounded, size: 15, color: c.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    Haptics.light();
    final repo = context.read<DataLayer>().repository;
    final env = context.read<EnvironmentCubit>().state;
    final choice = await showFbSheet<String>(
      context,
      builder: (ctx) {
        Widget item(String v, IconData icon, String label, {Color? color}) => ListTile(
          leading: Icon(icon, color: color ?? ctx.fb.text, size: 21),
          title: Text(label, style: TextStyle(color: color ?? ctx.fb.text, fontWeight: FontWeight.w500)),
          onTap: () => Navigator.pop(ctx, v),
        );
        return SheetFrame(
          title: request.displayName,
          subtitle: request.url,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                item('send', Icons.arrow_upward_rounded, 'Send now'),
                item(
                  'pin',
                  request.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                  request.pinned ? 'Unpin' : 'Pin',
                ),
                item('duplicate', Icons.copy_all_rounded, 'Duplicate'),
                item('curl', Icons.terminal_rounded, 'Copy as cURL'),
                item('delete', Icons.delete_outline_rounded, 'Delete', color: ctx.fb.red),
                const SizedBox(height: Space.s),
              ],
            ),
          ),
        );
      },
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'send':
        await openBuilder(context, draft: request, heroTag: 'saved-${request.id}', sendNow: true);
      case 'pin':
        await repo.setPinned(request.id, pinned: !request.pinned);
      case 'duplicate':
        await repo.duplicateRequest(request);
        if (context.mounted) toast(context, 'Duplicated', icon: Icons.check_rounded);
      case 'curl':
        await Clipboard.setData(
          ClipboardData(text: toCurl(request, lookup: env.resolver.lookup, secretKeys: env.secretKeys)),
        );
        if (context.mounted) toast(context, 'Copied as cURL', icon: Icons.check_rounded);
      case 'delete':
        onDelete(request);
    }
  }
}

/// Host for secondary text, with `{{vars}}` resolved by the active
/// environment where possible.
String resolvedHost(BuildContext context, RequestDraft r) {
  final resolver = context.select<EnvironmentCubit, VariableResolver>((e) => e.state.resolver);
  final host = r.copyWith(url: substitute(r.url, resolver.lookup)).host;
  return host.isEmpty ? 'No URL' : host;
}

class _SwipeBg extends StatelessWidget {
  const _SwipeBg({required this.color, required this.icon, required this.label, required this.alignLeft});
  final Color color;
  final IconData icon;
  final String label;
  final bool alignLeft;
  @override
  Widget build(BuildContext context) => Container(
    color: color,
    alignment: alignLeft ? Alignment.centerLeft : Alignment.centerRight,
    padding: const EdgeInsets.symmetric(horizontal: Space.xl),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: Space.s),
        Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

// ----------------------------------------------------------------- history

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.query, required this.hidden, required this.onDelete, super.key});
  final String query;
  final Set<String> hidden;
  final ValueChanged<HistoryEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<HistoryBloc>().state;
    if (!s.loaded) return const SizedBox.shrink();
    var entries = s.entries.where((e) => !hidden.contains(e.id));
    if (query.isNotEmpty) {
      entries = entries.where(
        (e) => e.request.displayName.toLowerCase().contains(query) || e.request.url.toLowerCase().contains(query),
      );
    }
    final list = entries.toList();
    if (list.isEmpty) {
      return query.isEmpty
          ? const EmptyState(
            icon: Icons.history_rounded,
            title: 'No history yet',
            message: 'Every request you send shows up here, with its response.',
          )
          : EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No matches',
            message: 'Nothing in history matches “$query”.',
          );
    }

    final items = <Widget>[];
    String? lastDay;
    for (final e in list) {
      final day = _dayLabel(e.sentAt);
      if (day != lastDay) {
        items.add(SectionLabel(day));
        lastDay = day;
      }
      items.add(_HistoryRow(entry: e, onDelete: onDelete));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 120), children: items);
  }

  static String _dayLabel(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[t.weekday - 1]} ${t.day} ${months[t.month - 1]}${t.year != now.year ? ' ${t.year}' : ''}';
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.onDelete});
  final HistoryEntry entry;
  final ValueChanged<HistoryEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final r = entry.response;
    final tag = 'hist-${entry.id}';
    return Dismissible(
      key: ValueKey(tag),
      direction: DismissDirection.endToStart,
      background: _SwipeBg(color: c.red, icon: Icons.delete_outline_rounded, label: 'Remove', alignLeft: false),
      onDismissed: (_) => onDelete(entry),
      child: InkWell(
        onTap: () => openBuilder(context, draft: entry.request, heroTag: tag, history: entry),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.l + 4, Space.m - 2, Space.l, Space.m - 2),
          child: Row(
            children: [
              Hero(
                tag: '$tag-method',
                flightShuttleBuilder: badgeFlightShuttle,
                child: MethodBadge(entry.request.method),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Hero(
                      tag: '$tag-title',
                      flightShuttleBuilder: badgeFlightShuttle,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Text(
                          entry.request.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.15),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${timeOfDay(entry.sentAt)} · ${resolvedHost(context, entry.request)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.s),
              if (r != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${r.statusCode}',
                      style: TextStyle(
                        color: c.status(r.statusCode),
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('${formatMs(r.totalMs)} · ${formatBytes(r.sizeBytes)}', style: context.text.bodySmall),
                  ],
                )
              else
                Tooltip(
                  message: entry.error ?? 'Failed',
                  child: Icon(Icons.error_outline_rounded, size: 19, color: c.red),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/builder/builder_page.dart';
import 'package:fetchbox/features/home/home_blocs.dart';
import 'package:fetchbox/features/import/import_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Paste or share a cURL command, preview what was understood, then save.
Future<void> showImportSheet(BuildContext context, {String? initial}) {
  final collections = context.read<CollectionsBloc>();
  return showFbSheet<void>(
    context,
    expand: true,
    builder:
        (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: collections),
            BlocProvider(create: (_) => ImportBloc(initial: initial)),
          ],
          child: _ImportSheet(initial: initial, hostContext: context),
        ),
  );
}

class _ImportSheet extends StatefulWidget {
  const _ImportSheet({required this.initial, required this.hostContext});
  final String? initial;
  final BuildContext hostContext;
  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  late final _text = TextEditingController(text: widget.initial);
  String? _collectionId;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text;
    if (t == null || !mounted) return;
    _text.text = t;
    context.read<ImportBloc>().add(ImportInputChanged(t));
  }

  Future<void> _save(RequestDraft draft) async {
    final repo = context.read<DataLayer>().repository;
    final saved = draft.copyWith(collectionId: () => _collectionId, saved: true);
    await repo.saveRequest(saved);
    Haptics.success();
    if (!mounted) return;
    final host = widget.hostContext;
    Navigator.pop(context);
    if (host.mounted) await openBuilder(host, draft: saved, heroTag: 'import-${saved.id}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final s = context.watch<ImportBloc>().state;
    final collections = context.select<CollectionsBloc, List<Collection>>((b) => b.state.collections);

    return SheetFrame(
      title: 'Import cURL',
      subtitle: 'Paste a command, or share one to Fetchbox',
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.l),
              children: [
                SectionLabel(
                  'Command',
                  padding: const EdgeInsets.only(left: Space.xs),
                  trailing: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: c.accent, visualDensity: VisualDensity.compact),
                    onPressed: _paste,
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: const Text('Paste', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: Space.xs),
                TextField(
                  controller: _text,
                  autofocus: widget.initial == null,
                  minLines: 5,
                  maxLines: 10,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: Mono.style(size: 12.5, color: c.text, height: 1.45),
                  onChanged: (t) => context.read<ImportBloc>().add(ImportInputChanged(t)),
                  decoration: const InputDecoration(
                    hintText: "curl 'https://api.example.com/v1/items' \\\n  -H 'accept: application/json'",
                    contentPadding: EdgeInsets.all(Space.m),
                  ),
                ),
                const SizedBox(height: Space.l),
                AnimatedSwitcher(
                  duration: context.motion(Motion.base),
                  child: switch (s) {
                    ImportEmpty() => Padding(
                      key: const ValueKey('empty'),
                      padding: const EdgeInsets.only(top: Space.xl),
                      child: Text(
                        'Chrome and Firefox: right-click a request in DevTools → Copy → Copy as cURL.',
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall?.copyWith(height: 1.5),
                      ),
                    ),
                    ImportError(:final message) => _Banner(
                      key: const ValueKey('err'),
                      color: c.red,
                      icon: Icons.error_outline_rounded,
                      text: message,
                    ),
                    ImportPreview(:final result) => _Preview(
                      key: const ValueKey('preview'),
                      draft: result.request,
                      warnings: result.warnings,
                    ),
                  },
                ),
                if (s is ImportPreview) ...[
                  const SectionLabel('Save to', padding: EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.s)),
                  Wrap(
                    spacing: Space.s,
                    runSpacing: Space.s,
                    children: [
                      _Choice(
                        label: 'Drafts',
                        selected: _collectionId == null,
                        onTap: () => setState(() => _collectionId = null),
                      ),
                      for (final col in collections)
                        _Choice(
                          label: col.name,
                          selected: _collectionId == col.id,
                          onTap: () => setState(() => _collectionId = col.id),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m + MediaQuery.paddingOf(context).bottom),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.hairline, width: 0.5))),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: c.accent,
                foregroundColor: c.onAccent,
                disabledBackgroundColor: c.sunken,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.l)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              onPressed: s is ImportPreview ? () => _save(s.result.request) : null,
              child: const Text('Import and open'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.draft, required this.warnings, super.key});
  final RequestDraft draft;
  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final body = switch (draft.body) {
      NoBody() => 'None',
      JsonBody() => 'JSON',
      RawBody(:final contentType) => 'Raw · $contentType',
      UrlEncodedBody(:final fields) => 'URL-encoded · ${fields.length} fields',
      FormDataBody(:final fields) => 'Form data · ${fields.length} fields',
    };
    Widget fact(String k, String v) => Padding(
      padding: const EdgeInsets.only(top: Space.s),
      child: Row(
        children: [
          SizedBox(width: 78, child: Text(k, style: context.text.bodySmall)),
          Expanded(child: Text(v, style: context.text.bodyMedium)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(Space.m + 2),
          decoration: BoxDecoration(
            color: c.background,
            borderRadius: BorderRadius.circular(Radii.l),
            border: Border.all(color: c.hairline, width: 0.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  MethodBadge(draft.method),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: Text(
                      draft.url,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Mono.style(size: 12.5, color: c.text),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              fact('Params', '${draft.params.length}'),
              fact('Headers', draft.headers.isEmpty ? 'None' : draft.headers.map((h) => h.key).join(', ')),
              fact('Body', body),
              fact('Auth', draft.auth.kind.label),
            ],
          ),
        ),
        for (final w in warnings) ...[
          const SizedBox(height: Space.s),
          _Banner(color: c.amber, icon: Icons.warning_amber_rounded, text: w),
        ],
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.icon, required this.text, super.key});
  final Color color;
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s + 2),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(Radii.m)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: Space.s),
        Expanded(
          child: Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500, height: 1.35)),
        ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return GestureDetector(
      onTap: () {
        Haptics.selection();
        onTap();
      },
      child: AnimatedContainer(
        duration: context.motion(Motion.fast),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : c.background,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.accent : c.hairline, width: selected ? 1.2 : 0.5),
        ),
        child: Text(
          label,
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: selected ? c.accent : c.text),
        ),
      ),
    );
  }
}

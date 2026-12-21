import 'package:core_json/core_json.dart';
import 'package:core_model/core_model.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/response/json_tree_view.dart';
import 'package:fetchbox/features/response/response_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum ResponseTab { tree, raw, headers }

/// Tab content for a successful response.
class ResponseBody extends StatelessWidget {
  const ResponseBody({required this.response, required this.tab, required this.treeScroll, super.key});
  final ResponseRecord response;
  final ResponseTab tab;
  final ScrollController treeScroll;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BodyCubit, BodyState>(
      builder:
          (context, body) => AnimatedSwitcher(
            duration: context.motion(Motion.base),
            child: KeyedSubtree(
              key: ValueKey('${tab.name}-${body.runtimeType}'),
              child: switch (tab) {
                ResponseTab.headers => HeadersView(headers: response.headers),
                ResponseTab.raw => switch (body) {
                  BodyLoading() => const _Loading(label: 'Reading body…'),
                  BodyEmpty() => const _NoBody(),
                  BodyJson(:final index) => RawView(bytes: index.bytes),
                  BodyText(:final bytes, :final note) => RawView(bytes: bytes, note: note),
                },
                ResponseTab.tree => switch (body) {
                  BodyLoading(:final sizeBytes) => _Loading(
                    label: sizeBytes > 512 * 1024 ? 'Indexing ${formatBytes(sizeBytes)}…' : 'Reading body…',
                  ),
                  BodyEmpty() => const _NoBody(),
                  BodyText(:final bytes, :final note) => RawView(bytes: bytes, note: note),
                  BodyJson(:final index, :final indexMs) => _TreeWithSearch(
                    index: index,
                    indexMs: indexMs,
                    scroll: treeScroll,
                  ),
                },
              },
            ),
          ),
    );
  }
}

class _TreeWithSearch extends StatelessWidget {
  const _TreeWithSearch({required this.index, required this.indexMs, required this.scroll});
  final JsonIndex index;
  final int indexMs;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              JsonTreeView(index: index, scrollController: scroll),
              Positioned(right: Space.s, top: Space.xs, child: _TreeMenu(index: index, indexMs: indexMs)),
            ],
          ),
        ),
        Container(height: 0.5, color: c.hairline),
        const _SearchBar(),
      ],
    );
  }
}

class _TreeMenu extends StatelessWidget {
  const _TreeMenu({required this.index, required this.indexMs});
  final JsonIndex index;
  final int indexMs;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return PopupMenuButton<String>(
      tooltip: 'Tree options',
      icon: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: c.raised,
          shape: BoxShape.circle,
          border: Border.all(color: c.hairline, width: 0.5),
        ),
        child: Icon(Icons.unfold_more_rounded, size: 17, color: c.textSecondary),
      ),
      onSelected: (v) {
        final tree = context.read<JsonTreeCubit>();
        if (v == 'expand') tree.expandAll();
        if (v == 'collapse') tree.collapseAll();
      },
      itemBuilder:
          (context) => [
            const PopupMenuItem(value: 'expand', height: 44, child: Text('Expand all')),
            const PopupMenuItem(value: 'collapse', height: 44, child: Text('Collapse all')),
            PopupMenuItem(
              enabled: false,
              height: 40,
              child: Text('${formatCount(index.count)} nodes · indexed in $indexMs ms', style: context.text.bodySmall),
            ),
          ],
    );
  }
}

/// Search at the bottom of the sheet, within thumb reach.
class _SearchBar extends StatefulWidget {
  const _SearchBar();
  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final s = context.watch<JsonSearchBloc>().state;
    final bloc = context.read<JsonSearchBloc>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.s, Space.s),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                onChanged: (q) => bloc.add(SearchQueryChanged(q)),
                onSubmitted: (_) {
                  bloc.add(const SearchStepped(1));
                  _focus.requestFocus();
                },
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Search keys and values',
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: c.textTertiary),
                  prefixIconConstraints: const BoxConstraints(minWidth: 38),
                  suffixIcon:
                      s.query.isEmpty
                          ? null
                          : Padding(
                            padding: const EdgeInsets.only(right: Space.s),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (s.busy)
                                  SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(strokeWidth: 1.5, color: c.textTertiary),
                                  )
                                else
                                  Text(
                                    s.count == 0 ? 'No matches' : '${s.current + 1} of ${formatCount(s.count)}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: s.count == 0 ? c.red : c.textSecondary,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: () {
                                    _controller.clear();
                                    bloc.add(const SearchQueryChanged(''));
                                  },
                                  child: Icon(Icons.cancel_rounded, size: 17, color: c.textTertiary),
                                ),
                              ],
                            ),
                          ),
                  suffixIconConstraints: const BoxConstraints(),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          ToolButton(
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: 'Previous match',
            size: 24,
            onPressed: s.count == 0 ? null : () => bloc.add(const SearchStepped(-1)),
          ),
          ToolButton(
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: 'Next match',
            size: 24,
            onPressed: s.count == 0 ? null : () => bloc.add(const SearchStepped(1)),
          ),
        ],
      ),
    );
  }
}

/// Raw body: pretty-printed when small, hard-wrapped lines in a
/// fixed-extent list so even a 10 MB minified body scrolls smoothly.
class RawView extends StatefulWidget {
  const RawView({required this.bytes, super.key, this.note});
  final Uint8List bytes;
  final String? note;
  @override
  State<RawView> createState() => _RawViewState();
}

class _RawViewState extends State<RawView> {
  List<String>? _lines;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    bodyToLines(widget.bytes).then((l) {
      if (mounted) setState(() => _lines = l);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final lines = _lines;
    return Column(
      children: [
        if (widget.note != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.m, 0),
            padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s),
            decoration: BoxDecoration(
              color: c.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.s),
            ),
            child: Text(widget.note!, style: TextStyle(color: c.amber, fontSize: 12.5, fontWeight: FontWeight.w500)),
          ),
        Expanded(
          child:
              lines == null
                  ? const _Loading(label: 'Formatting…')
                  : Stack(
                    children: [
                      Scrollbar(
                        controller: _scroll,
                        interactive: true,
                        child: ListView.builder(
                          controller: _scroll,
                          itemExtent: 19,
                          padding: const EdgeInsets.fromLTRB(0, Space.s, Space.m, Space.xl),
                          itemCount: lines.length,
                          itemBuilder:
                              (context, i) => Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 44,
                                    child: Text(
                                      '${i + 1}',
                                      textAlign: TextAlign.right,
                                      style: Mono.style(size: 11, color: c.textTertiary, height: 1.55),
                                    ),
                                  ),
                                  const SizedBox(width: Space.m),
                                  Expanded(
                                    child: Text(
                                      lines[i],
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: Mono.style(size: 12.5, color: c.text, height: 1.45),
                                    ),
                                  ),
                                ],
                              ),
                        ),
                      ),
                      Positioned(right: Space.s, top: Space.xs, child: _CopyAllButton(text: () => lines.join('\n'))),
                    ],
                  ),
        ),
      ],
    );
  }
}

class _CopyAllButton extends StatefulWidget {
  const _CopyAllButton({required this.text});
  final String Function() text;
  @override
  State<_CopyAllButton> createState() => _CopyAllButtonState();
}

class _CopyAllButtonState extends State<_CopyAllButton> {
  bool _done = false;
  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return Material(
      color: c.raised,
      shape: StadiumBorder(side: BorderSide(color: c.hairline, width: 0.5)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: widget.text()));
          Haptics.light();
          setState(() => _done = true);
          await Future<void>.delayed(const Duration(seconds: 1));
          if (mounted) setState(() => _done = false);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: AnimatedSwitcher(
            duration: context.motion(Motion.fast),
            child: Row(
              key: ValueKey(_done),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _done ? Icons.check_rounded : Icons.content_copy_rounded,
                  size: 14,
                  color: _done ? c.accent : c.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  _done ? 'Copied' : 'Copy',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _done ? c.accent : c.textSecondary,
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

class HeadersView extends StatelessWidget {
  const HeadersView({required this.headers, super.key});
  final List<(String, String)> headers;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    if (headers.isEmpty) {
      return const EmptyState(
        icon: Icons.list_alt_rounded,
        title: 'No headers',
        message: 'The server sent no headers.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: Space.xl),
      itemCount: headers.length,
      separatorBuilder:
          (_, _) => Padding(
            padding: const EdgeInsets.only(left: Space.l + 4),
            child: Container(height: 0.5, color: c.hairline),
          ),
      itemBuilder: (context, i) {
        final (k, v) = headers[i];
        return InkWell(
          onLongPress: () async {
            await Clipboard.setData(ClipboardData(text: '$k: $v'));
            Haptics.light();
            if (context.mounted) toast(context, 'Header copied', icon: Icons.check_rounded);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l + 4, vertical: Space.m - 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k, style: Mono.style(size: 12, color: c.textSecondary, weight: FontWeight.w500)),
                const SizedBox(height: 3),
                SelectableText(v, style: Mono.style(color: c.text)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(height: Space.m),
        Text(label, style: context.text.bodySmall),
      ],
    ),
  );
}

class _NoBody extends StatelessWidget {
  const _NoBody();
  @override
  Widget build(BuildContext context) =>
      const EmptyState(icon: Icons.inbox_outlined, title: 'Empty body', message: 'The response has no content.');
}

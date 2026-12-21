import 'dart:typed_data';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:core_json/core_json.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

// -------------------------------------------------------------- body loader

sealed class BodyState {
  const BodyState();
}

final class BodyLoading extends BodyState {
  const BodyLoading(this.sizeBytes);
  final int sizeBytes;
}

final class BodyEmpty extends BodyState {
  const BodyEmpty();
}

final class BodyJson extends BodyState {
  const BodyJson(this.index, this.indexMs);
  final JsonIndex index;
  final int indexMs;
}

final class BodyText extends BodyState {
  const BodyText(this.bytes, {this.note});
  final Uint8List bytes;
  final String? note;
}

/// Loads the body file and, for JSON, builds the index on an isolate.
class BodyCubit extends Cubit<BodyState> {
  BodyCubit(ResponseRecord response) : super(BodyLoading(response.sizeBytes)) {
    _load(response);
  }

  Future<void> _load(ResponseRecord r) async {
    final bytes = await readBody(r.bodyPath);
    if (isClosed) return;
    if (bytes.isEmpty) return emit(const BodyEmpty());

    var first = 0;
    while (first < bytes.length &&
        (bytes[first] <= 0x20 || bytes[first] == 0xEF || bytes[first] == 0xBB || bytes[first] == 0xBF)) {
      first++;
    }
    final startsJson = first < bytes.length && (bytes[first] == 0x7B || bytes[first] == 0x5B);
    final ct = r.contentType.toLowerCase();
    if (!(startsJson || ct.contains('json'))) return emit(BodyText(bytes));

    final sw = Stopwatch()..start();
    try {
      final index = await JsonIndex.buildInBackground(bytes);
      if (!isClosed) emit(BodyJson(index, sw.elapsedMilliseconds));
    } on FormatException catch (e) {
      if (isClosed) return;
      final at = e.offset != null ? ' at byte ${e.offset}' : '';
      emit(BodyText(bytes, note: 'Not valid JSON: ${e.message}$at'));
    }
  }
}

// --------------------------------------------------------------- tree cubit

final class TreeState {
  const TreeState({
    required this.revision,
    required this.rowCount,
    this.flashNode = -1,
    this.flashAt,
    this.insertFrom = -1,
    this.insertCount = 0,
    this.insertAt,
  });

  final int revision;
  final int rowCount;
  final int flashNode;
  final DateTime? flashAt;
  final int insertFrom;
  final int insertCount;
  final DateTime? insertAt;
}

/// Tracks the expanded set and works out the visible rows.
class JsonTreeCubit extends Cubit<TreeState> {
  JsonTreeCubit(JsonIndex index) : model = JsonTreeModel(index), super(const TreeState(revision: 0, rowCount: 0)) {
    emit(TreeState(revision: 1, rowCount: model.rowCount));
  }

  final JsonTreeModel model;

  void toggle(int node) {
    final row = model.rowOf(node);
    final delta = model.toggle(node);
    emit(
      TreeState(
        revision: state.revision + 1,
        rowCount: model.rowCount,
        // Children fade in, unless there are a lot of them.
        insertFrom: delta > 0 && delta <= 200 ? row + 1 : -1,
        insertCount: delta > 0 && delta <= 200 ? delta : 0,
        insertAt: DateTime.now(),
      ),
    );
  }

  int reveal(int node) {
    final row = model.reveal(node);
    emit(TreeState(revision: state.revision + 1, rowCount: model.rowCount));
    return row;
  }

  void expandAll() {
    model.expandAll();
    emit(TreeState(revision: state.revision + 1, rowCount: model.rowCount));
  }

  void collapseAll() {
    model.collapseAll();
    emit(TreeState(revision: state.revision + 1, rowCount: model.rowCount));
  }

  void flash(int node) =>
      emit(TreeState(revision: state.revision, rowCount: state.rowCount, flashNode: node, flashAt: DateTime.now()));
}

// ------------------------------------------------------------- search bloc

sealed class SearchEvent {
  const SearchEvent();
}

final class SearchQueryChanged extends SearchEvent {
  const SearchQueryChanged(this.query);
  final String query;
}

final class SearchStepped extends SearchEvent {
  const SearchStepped(this.delta);
  final int delta;
}

final class SearchState {
  const SearchState({this.query = '', this.matches, this.current = -1, this.busy = false});

  final String query;
  final Int32List? matches;
  final int current;
  final bool busy;

  int get count => matches?.length ?? 0;
  int get currentNode => matches == null || current < 0 || current >= matches!.length ? -1 : matches![current];

  bool isMatch(int node) {
    final m = matches;
    if (m == null || m.isEmpty) return false;
    var lo = 0;
    var hi = m.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final v = m[mid];
      if (v == node) return true;
      if (v < node) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return false;
  }
}

/// Each keystroke restarts the search (and cancels the previous one).
class JsonSearchBloc extends Bloc<SearchEvent, SearchState> {
  JsonSearchBloc(this._index) : super(const SearchState()) {
    on<SearchQueryChanged>(_onQuery, transformer: restartable());
    on<SearchStepped>(_onStep);
  }

  final JsonIndex _index;

  Future<void> _onQuery(SearchQueryChanged e, Emitter<SearchState> emit) async {
    final q = e.query.trim();
    if (q.isEmpty) return emit(const SearchState());
    emit(SearchState(query: q, matches: state.matches, current: state.current, busy: true));
    await Future<void>.delayed(const Duration(milliseconds: 140)); // debounce
    if (emit.isDone) return;
    final matches = _index.sizeBytes > 256 * 1024 ? await searchJsonInBackground(_index, q) : searchJson(_index, q);
    if (emit.isDone) return;
    emit(SearchState(query: q, matches: matches, current: matches.isEmpty ? -1 : 0));
  }

  void _onStep(SearchStepped e, Emitter<SearchState> emit) {
    final n = state.count;
    if (n == 0) return;
    emit(SearchState(query: state.query, matches: state.matches, current: (state.current + e.delta) % n));
  }
}

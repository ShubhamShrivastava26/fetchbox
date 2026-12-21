import 'dart:typed_data';

import 'package:core_json/src/json_index.dart';

/// The visible rows of a [JsonIndex] for a given expanded set.
///
/// Rows are node indices in document order (so the list is sorted, and a
/// node's row is a binary search away). Expanding splices in only the new
/// rows; collapsing removes a contiguous range. Work is proportional to the
/// rows that change, never to the document size.
final class JsonTreeModel {
  JsonTreeModel(this.index, {int? autoExpandDepth}) : _expanded = Uint8List(index.count) {
    final depth = autoExpandDepth ?? defaultExpandDepth(index);
    for (var i = 0; i < index.count; i++) {
      if (index.isContainer(i) && index.depths[i] < depth) _expanded[i] = 1;
    }
    _rebuild();
  }

  /// Over 1 MB: open collapsed below depth 2. Small docs open fully, unless
  /// they have very many nodes.
  static int defaultExpandDepth(JsonIndex index) {
    if (index.sizeBytes > 1024 * 1024) return 2;
    if (index.count > 20000) return 3;
    return 1 << 20;
  }

  final JsonIndex index;
  final Uint8List _expanded;
  List<int> _rows = [];

  /// The root container itself is not shown; its children are the top level.
  bool get hidesRoot => index.count > 0 && index.isContainer(0);

  List<int> get rows => _rows;
  int get rowCount => _rows.length;

  bool isExpanded(int node) => _expanded[node] == 1;

  /// Visual indent level for [node].
  int levelOf(int node) => hidesRoot ? index.depths[node] - 1 : index.depths[node];

  void _rebuild() {
    final out = <int>[];
    if (index.count == 0) {
      _rows = out;
      return;
    }
    var j = hidesRoot ? 1 : 0;
    final end = index.subtreeEnds[0];
    while (j < end) {
      out.add(j);
      j = (index.isContainer(j) && _expanded[j] == 0) ? index.subtreeEnds[j] : j + 1;
    }
    _rows = out;
  }

  /// Lower-bound search: first row whose node is >= [node].
  int _lowerBound(int node) {
    var lo = 0;
    var hi = _rows.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_rows[mid] < node) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Row position of [node], or -1 when it's hidden inside a collapsed parent.
  int rowOf(int node) {
    final r = _lowerBound(node);
    return r < _rows.length && _rows[r] == node ? r : -1;
  }

  /// Toggles [node]. Returns how many rows were inserted (+) or removed (−).
  int toggle(int node) {
    if (!index.isContainer(node)) return 0;
    final r = rowOf(node);
    if (_expanded[node] == 1) {
      _expanded[node] = 0;
      if (r < 0) return 0;
      final endRow = _lowerBound(index.subtreeEnds[node]);
      final removed = endRow - (r + 1);
      _rows.removeRange(r + 1, endRow);
      return -removed;
    }
    _expanded[node] = 1;
    if (r < 0) return 0;
    final insert = <int>[];
    var j = node + 1;
    final end = index.subtreeEnds[node];
    while (j < end) {
      insert.add(j);
      j = (index.isContainer(j) && _expanded[j] == 0) ? index.subtreeEnds[j] : j + 1;
    }
    _rows.insertAll(r + 1, insert);
    return insert.length;
  }

  /// Expands every ancestor of [node] so it becomes visible; returns its row.
  int reveal(int node) {
    var p = index.parents[node];
    var changed = false;
    while (p >= 0) {
      if (_expanded[p] == 0) {
        _expanded[p] = 1;
        changed = true;
      }
      p = index.parents[p];
    }
    if (changed) _rebuild();
    return rowOf(node);
  }

  void expandAll() {
    for (var i = 0; i < index.count; i++) {
      if (index.isContainer(i)) _expanded[i] = 1;
    }
    _rebuild();
  }

  void collapseAll() {
    _expanded.fillRange(0, _expanded.length, 0);
    if (hidesRoot) _expanded[0] = 1;
    _rebuild();
  }
}

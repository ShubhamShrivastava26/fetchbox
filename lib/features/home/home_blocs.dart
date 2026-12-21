import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

// ------------------------------------------------------------- collections

sealed class CollectionsEvent {
  const CollectionsEvent();
}

final class CollectionsSubscribed extends CollectionsEvent {
  const CollectionsSubscribed();
}

final class CollectionsState {
  const CollectionsState({
    this.collections = const [],
    this.folders = const [],
    this.requests = const [],
    this.loaded = false,
  });

  final List<Collection> collections;
  final List<Folder> folders;
  final List<RequestDraft> requests;
  final bool loaded;

  List<RequestDraft> get pinned => requests.where((r) => r.pinned).toList();
  List<RequestDraft> get drafts => requests.where((r) => r.collectionId == null).toList();

  List<Folder> foldersOf(String collectionId) => folders.where((f) => f.collectionId == collectionId).toList();

  List<RequestDraft> requestsIn(String collectionId, {String? folderId}) =>
      requests.where((r) => r.collectionId == collectionId && r.folderId == folderId).toList();

  int countIn(String collectionId) => requests.where((r) => r.collectionId == collectionId).length;

  /// How many saved requests reference any of [names] — shown in the
  /// Environments sheet so renaming is safe.
  int usageOf(Iterable<String> names) {
    if (names.isEmpty) return 0;
    final needles = [for (final n in names) RegExp(r'\{\{\s*' + RegExp.escape(n) + r'\s*\}\}')];
    var count = 0;
    for (final r in requests) {
      final blob = '${r.url} ${r.headers.map((h) => h.value).join(' ')} ${r.body.toJson()} ${r.auth.toJson()}';
      if (needles.any((n) => n.hasMatch(blob))) count++;
    }
    return count;
  }

  CollectionsState copyWith({List<Collection>? collections, List<Folder>? folders, List<RequestDraft>? requests}) =>
      CollectionsState(
        collections: collections ?? this.collections,
        folders: folders ?? this.folders,
        requests: requests ?? this.requests,
        loaded: true,
      );
}

/// Mirrors the saved-request tables; listens to drift streams.
class CollectionsBloc extends Bloc<CollectionsEvent, CollectionsState> {
  CollectionsBloc(this._repo) : super(const CollectionsState()) {
    on<CollectionsSubscribed>((event, emit) async {
      await Future.wait([
        emit.forEach(_repo.watchCollections(), onData: (c) => state.copyWith(collections: c)),
        emit.forEach(_repo.watchFolders(), onData: (f) => state.copyWith(folders: f)),
        emit.forEach(_repo.watchSavedRequests(), onData: (r) => state.copyWith(requests: r)),
      ]);
    });
  }

  final FetchboxRepository _repo;
}

// ----------------------------------------------------------------- history

sealed class HistoryEvent {
  const HistoryEvent();
}

final class HistorySubscribed extends HistoryEvent {
  const HistorySubscribed();
}

final class HistoryState {
  const HistoryState({this.entries = const [], this.loaded = false});
  final List<HistoryEntry> entries;
  final bool loaded;
}

class HistoryBloc extends Bloc<HistoryEvent, HistoryState> {
  HistoryBloc(this._repo) : super(const HistoryState()) {
    on<HistorySubscribed>(
      (event, emit) => emit.forEach(_repo.watchHistory(), onData: (e) => HistoryState(entries: e, loaded: true)),
    );
  }

  final FetchboxRepository _repo;
}

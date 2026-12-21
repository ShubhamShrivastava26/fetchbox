import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

// ------------------------------------------------------------------ events

sealed class RunEvent {
  const RunEvent();
}

final class RunSendRequested extends RunEvent {
  const RunSendRequested(this.draft, this.resolver);
  final RequestDraft draft;
  final VariableResolver resolver;
}

final class RunCancelRequested extends RunEvent {
  const RunCancelRequested();
}

/// Show a past response (from History) without sending.
final class RunShowHistory extends RunEvent {
  const RunShowHistory(this.entry);
  final HistoryEntry entry;
}

final class RunDismissed extends RunEvent {
  const RunDismissed();
}

// ------------------------------------------------------------------ states

/// Sealed, so the Send button and the sheet handle every case.
sealed class RunState {
  const RunState();
}

final class RunIdle extends RunState {
  const RunIdle();
}

final class RunSending extends RunState {
  const RunSending({required this.startedAt, this.received = 0, this.total});
  final DateTime startedAt;
  final int received;
  final int? total;

  /// 0..1 when the server sent Content-Length, else null.
  double? get progress => total == null || total == 0 ? null : (received / total!).clamp(0, 1);
}

final class RunSuccess extends RunState {
  const RunSuccess({required this.request, required this.response, required this.historyId, this.fromHistory = false});
  final RequestDraft request;
  final ResponseRecord response;
  final String historyId;
  final bool fromHistory;
}

final class RunFailure extends RunState {
  const RunFailure(this.message, {this.cancelled = false});
  final String message;
  final bool cancelled;
}

// -------------------------------------------------------------------- bloc

/// Sends and cancels. Send is `droppable()`: a double tap never fires twice.
class RequestRunBloc extends Bloc<RunEvent, RunState> {
  RequestRunBloc(this._repo, this._executor) : super(const RunIdle()) {
    on<RunSendRequested>(_onSend, transformer: droppable());
    on<RunCancelRequested>((e, emit) => _token?.cancel('user'));
    on<RunShowHistory>(_onShowHistory);
    on<RunDismissed>((e, emit) {
      if (state is! RunSending) emit(const RunIdle());
    });
  }

  final FetchboxRepository _repo;
  final Executor _executor;
  CancelToken? _token;

  Future<void> _onSend(RunSendRequested e, Emitter<RunState> emit) async {
    final resolved = e.resolver.resolve(e.draft);
    final ResolvedRequest request;
    switch (resolved) {
      case Unresolvable(:final message):
        emit(RunFailure(message));
        return;
      case Resolved(request: final r):
        request = r;
    }

    final started = DateTime.now();
    final token = _token = CancelToken();
    emit(RunSending(startedAt: started));
    var lastEmit = DateTime.now();

    try {
      final response = await _executor.send(
        request,
        cancelToken: token,
        onProgress: (received, total) {
          final now = DateTime.now();
          if (now.difference(lastEmit).inMilliseconds < 80 || emit.isDone) return;
          lastEmit = now;
          emit(RunSending(startedAt: started, received: received, total: total));
        },
      );
      final entry = HistoryEntry(id: newId(), request: e.draft, sentAt: started, response: response);
      await _repo.addHistory(entry);
      emit(RunSuccess(request: e.draft, response: response, historyId: entry.id));
    } on SendFailure catch (f) {
      if (!f.cancelled) {
        await _repo.addHistory(HistoryEntry(id: newId(), request: e.draft, sentAt: started, error: f.message));
      }
      emit(RunFailure(f.message, cancelled: f.cancelled));
    } on Object catch (err) {
      emit(RunFailure('Something went wrong: $err'));
    } finally {
      if (identical(_token, token)) _token = null;
    }
  }

  void _onShowHistory(RunShowHistory e, Emitter<RunState> emit) {
    final r = e.entry.response;
    emit(
      r == null
          ? RunFailure(e.entry.error ?? 'Request failed')
          : RunSuccess(request: e.entry.request, response: r, historyId: e.entry.id, fromHistory: true),
    );
  }

  @override
  Future<void> close() {
    _token?.cancel('closed');
    return super.close();
  }
}

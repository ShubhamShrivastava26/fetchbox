import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:core_engine/core_engine.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

sealed class ImportEvent {
  const ImportEvent();
}

final class ImportInputChanged extends ImportEvent {
  const ImportInputChanged(this.text);
  final String text;
}

sealed class ImportState {
  const ImportState();
}

final class ImportEmpty extends ImportState {
  const ImportEmpty();
}

final class ImportPreview extends ImportState {
  const ImportPreview(this.result);
  final CurlParseResult result;
}

final class ImportError extends ImportState {
  const ImportError(this.message);
  final String message;
}

/// Parses cURL input and previews the request before it's saved.
class ImportBloc extends Bloc<ImportEvent, ImportState> {
  ImportBloc({String? initial}) : super(const ImportEmpty()) {
    on<ImportInputChanged>(_onInput, transformer: restartable());
    if (initial != null && initial.trim().isNotEmpty) add(ImportInputChanged(initial));
  }

  final String _id = newId();

  Future<void> _onInput(ImportInputChanged e, Emitter<ImportState> emit) async {
    final text = e.text.trim();
    if (text.isEmpty) return emit(const ImportEmpty());
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (emit.isDone) return;
    try {
      emit(ImportPreview(const CurlParser().parse(text, id: _id)));
    } on CurlParseException catch (err) {
      emit(ImportError(err.message));
    }
  }
}

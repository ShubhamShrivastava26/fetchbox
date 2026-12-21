import 'package:core_model/src/request_draft.dart';
import 'package:core_model/src/response_record.dart';
import 'package:meta/meta.dart';

/// One send: a snapshot of the request as sent, plus the response metadata
/// (or the error). The body is a file referenced by the response.
@immutable
final class HistoryEntry {
  const HistoryEntry({required this.id, required this.request, required this.sentAt, this.response, this.error});

  final String id;
  final RequestDraft request;
  final DateTime sentAt;
  final ResponseRecord? response;
  final String? error;

  bool get failed => response == null;
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:path/path.dart' as p;

/// A failed send, with a message written for people rather than stack traces.
final class SendFailure implements Exception {
  const SendFailure(this.message, {this.cancelled = false});
  final String message;
  final bool cancelled;
  @override
  String toString() => message;
}

/// Progress while the body streams in.
typedef ReceiveProgress = void Function(int received, int? total);

/// Sends a [ResolvedRequest] with dio and streams the body straight to a
/// file named by its content hash, so memory stays flat and size is exact.
class Executor {
  Executor({required this.bodiesDir});

  /// Where response bodies are written (app support folder).
  final Directory bodiesDir;

  Future<ResponseRecord> send(ResolvedRequest r, {CancelToken? cancelToken, ReceiveProgress? onProgress}) async {
    final timeout = Duration(milliseconds: r.settings.timeoutMs);
    final dio = Dio(
      BaseOptions(
        connectTimeout: timeout,
        receiveTimeout: timeout,
        sendTimeout: timeout,
        responseType: ResponseType.stream,
        followRedirects: r.settings.followRedirects,
        maxRedirects: 10,
        validateStatus: (_) => true,
        // Keep header names as sent by the server is not possible with
        // dart:io (it lowercases); we show them as received.
      ),
    );
    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client =
            HttpClient()
              ..autoUncompress = true
              ..userAgent = 'Fetchbox/1.0';
        if (r.settings.trustSelfSigned) {
          client.badCertificateCallback = (_, _, _) => true;
        }
        return client;
      },
    );

    final headers = <String, Object>{};
    for (final (k, v) in r.headers) {
      final existing = headers[k];
      headers[k] = existing == null ? v : '$existing, $v';
    }

    final data = switch (r.body) {
      NoBody() => null,
      JsonBody(:final text) => text.isEmpty ? null : text,
      RawBody(:final text) => text,
      UrlEncodedBody(:final fields) => [
        for (final f in fields) '${Uri.encodeQueryComponent(f.key)}=${Uri.encodeQueryComponent(f.value)}',
      ].join('&'),
      FormDataBody(:final fields) => await _formData(fields),
    };

    final sw = Stopwatch()..start();
    final Response<ResponseBody> res;
    try {
      res = await dio.requestUri<ResponseBody>(
        r.uri,
        data: data,
        cancelToken: cancelToken,
        options: Options(method: r.method.label, headers: headers),
      );
    } on DioException catch (e) {
      throw _friendly(e, r.uri);
    } finally {
      dio.close();
    }
    final ttfb = sw.elapsedMilliseconds;

    await bodiesDir.create(recursive: true);
    final tmp = File(p.join(bodiesDir.path, '.incoming-${DateTime.now().microsecondsSinceEpoch}'));
    final sink = tmp.openWrite();
    final hashOut = _DigestSink();
    final hasher = sha1.startChunkedConversion(hashOut);
    var received = 0;
    final total = int.tryParse(res.headers.value('content-length') ?? '');

    try {
      await for (final Uint8List chunk in res.data!.stream) {
        if (cancelToken?.isCancelled ?? false) throw const SendFailure('Cancelled', cancelled: true);
        sink.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } on DioException catch (e) {
      await sink.close();
      await _silentDelete(tmp);
      throw _friendly(e, r.uri);
    } on SendFailure {
      await sink.close();
      await _silentDelete(tmp);
      rethrow;
    } on Object catch (e) {
      await sink.close();
      await _silentDelete(tmp);
      throw SendFailure('Connection dropped while reading the response ($e)');
    }
    await sink.close();
    hasher.close();
    final totalMs = sw.elapsedMilliseconds;

    final hash = hashOut.value.toString();
    final dest = File(p.join(bodiesDir.path, '$hash.body'));
    if (dest.existsSync()) {
      await _silentDelete(tmp);
    } else {
      await tmp.rename(dest.path);
    }

    final responseHeaders = <(String, String)>[];
    res.headers.forEach((name, values) {
      for (final v in values) {
        responseHeaders.add((name, v));
      }
    });

    return ResponseRecord(
      statusCode: res.statusCode ?? 0,
      reasonPhrase: res.statusMessage ?? '',
      headers: responseHeaders,
      bodyPath: dest.path,
      sizeBytes: received,
      totalMs: totalMs,
      ttfbMs: ttfb,
      finalUrl: res.realUri.toString(),
      receivedAt: DateTime.now(),
    );
  }

  Future<FormData> _formData(List<KeyValue> fields) async {
    final form = FormData();
    for (final f in fields) {
      if (f.isFile) {
        if (File(f.value).existsSync()) {
          form.files.add(MapEntry(f.key, await MultipartFile.fromFile(f.value, filename: p.basename(f.value))));
        } else {
          throw SendFailure('File for "${f.key}" not found: ${p.basename(f.value)}');
        }
      } else {
        form.fields.add(MapEntry(f.key, f.value));
      }
    }
    return form;
  }

  static SendFailure _friendly(DioException e, Uri uri) {
    final host = uri.host;
    return switch (e.type) {
      DioExceptionType.cancel => const SendFailure('Cancelled', cancelled: true),
      DioExceptionType.connectionTimeout => SendFailure('Timed out connecting to $host'),
      DioExceptionType.receiveTimeout => SendFailure('$host took too long to respond'),
      DioExceptionType.sendTimeout => const SendFailure('Timed out sending the request body'),
      DioExceptionType.transformTimeout => SendFailure('$host took too long to respond'),
      DioExceptionType.badCertificate => SendFailure(
        'The certificate for $host is not trusted. For local servers, turn on “Trust self-signed”.',
      ),
      DioExceptionType.connectionError => SendFailure(_connectionMessage(e.error, host)),
      DioExceptionType.badResponse || DioExceptionType.unknown => SendFailure(
        e.error is HandshakeException
            ? 'TLS handshake with $host failed. For local servers, turn on “Trust self-signed”.'
            : _connectionMessage(e.error, host),
      ),
    };
  }

  static String _connectionMessage(Object? error, String host) {
    if (error is SocketException) {
      final os = error.osError?.message.toLowerCase() ?? '';
      if (os.contains('host lookup') || os.contains('nodename') || os.contains('not known')) {
        return 'Couldn’t find $host. Check the URL or your connection.';
      }
      if (os.contains('refused')) return '$host refused the connection. Is the server running?';
      if (os.contains('network is unreachable')) return 'No network connection';
      return 'Couldn’t connect to $host (${error.osError?.message ?? error.message})';
    }
    if (error is HandshakeException) {
      return 'TLS handshake with $host failed. For local servers, turn on “Trust self-signed”.';
    }
    return 'Couldn’t connect to $host${error == null ? '' : ' ($error)'}';
  }

  static Future<void> _silentDelete(File f) async {
    try {
      await f.delete();
    } on FileSystemException {
      // ignore
    }
  }
}

final class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

/// Reads a stored body. File IO is async, so the UI thread never blocks.
Future<Uint8List> readBody(String path) async {
  final f = File(path);
  if (!f.existsSync()) return Uint8List(0);
  return f.readAsBytes();
}

/// Decodes a small body as text for previews.
Future<String> readBodyText(String path, {int maxBytes = 1 << 20}) async {
  final f = File(path);
  if (!f.existsSync()) return '';
  final raf = await f.open();
  try {
    final bytes = await raf.read(maxBytes);
    return utf8.decode(bytes, allowMalformed: true);
  } finally {
    await raf.close();
  }
}

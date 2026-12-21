import 'dart:async';
import 'dart:io' show Platform;

import 'package:core_engine/core_engine.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';

/// Text shared into the app (Android share intent) and cURL found on the
/// clipboard.
class Incoming {
  Incoming(this._settings) {
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'shared' && call.arguments is String) _shared.add(call.arguments as String);
      });
    }
  }

  static const _channel = MethodChannel('fetchbox/share');
  final SettingsStore _settings;
  final _shared = StreamController<String>.broadcast();

  /// Shares that arrive while the app is running.
  Stream<String> get shared => _shared.stream;

  /// The share that launched the app, if any.
  Future<String?> initialShare() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('initial');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// A cURL command on the clipboard that hasn't been offered yet.
  ///
  /// Android only: on iOS any clipboard read shows the system paste prompt,
  /// so there the Import sheet has an explicit Paste button instead.
  Future<String?> clipboardCurl() async {
    if (!Platform.isAndroid) return null;
    if (!await Clipboard.hasStrings()) return null;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!looksLikeCurl(text)) return null;
    final hash = text.hashCode;
    if (_settings.lastClipboardHash == hash) return null;
    return text;
  }

  Future<void> markClipboardSeen(String text) => _settings.setLastClipboardHash(text.hashCode);
}

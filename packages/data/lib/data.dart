/// The only platform-facing package: network, database, files, secrets.
library;

import 'dart:io';

import 'package:data/src/database.dart';
import 'package:data/src/executor.dart';
import 'package:data/src/repository.dart';
import 'package:data/src/secret_store.dart';
import 'package:data/src/settings_store.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

export 'package:dio/dio.dart' show CancelToken;

export 'src/database.dart' show FetchboxDatabase;
export 'src/executor.dart';
export 'src/repository.dart';
export 'src/secret_store.dart';
export 'src/settings_store.dart';

/// Everything the app needs from the data layer, opened once at startup.
final class DataLayer {
  DataLayer._(this.repository, this.executor, this.settings);

  final FetchboxRepository repository;
  final Executor executor;
  final SettingsStore settings;

  static Future<DataLayer> open() async {
    final support = await getApplicationSupportDirectory();
    final dbFile = File(p.join(support.path, 'fetchbox.sqlite'));
    final db = FetchboxDatabase(NativeDatabase.createInBackground(dbFile));
    final repo = FetchboxRepository(db, SecureSecretStore());
    await repo.seedIfEmpty();
    final executor = Executor(bodiesDir: Directory(p.join(support.path, 'bodies')));
    final settings = await SettingsStore.open();
    return DataLayer._(repo, executor, settings);
  }
}

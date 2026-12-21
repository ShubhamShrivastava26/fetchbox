import 'package:drift/drift.dart';

part 'database.g.dart';

@DataClassName('CollectionRow')
class Collections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FolderRow')
class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get collectionId => text().references(Collections, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Saved requests. Searchable columns are denormalised; the full draft is
/// stored as JSON in [payload].
@DataClassName('RequestRow')
class Requests extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get method => text()();
  TextColumn get url => text()();
  TextColumn get payload => text()();
  TextColumn get collectionId => text().nullable()();
  TextColumn get folderId => text().nullable()();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EnvironmentRow')
class Environments extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isGlobal => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Secret values are never written here: they live in secure storage.
@DataClassName('VariableRow')
class Variables extends Table {
  TextColumn get id => text()();
  TextColumn get environmentId => text().references(Environments, #id, onDelete: KeyAction.cascade)();
  TextColumn get key => text()();
  TextColumn get value => text()();
  BoolColumn get secret => boolean().withDefault(const Constant(false))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('HistoryRow')
class HistoryEntries extends Table {
  TextColumn get id => text()();
  TextColumn get requestId => text().nullable()();
  DateTimeColumn get sentAt => dateTime()();
  TextColumn get method => text()();
  TextColumn get url => text()();
  TextColumn get requestJson => text()();
  IntColumn get status => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();
  IntColumn get sizeBytes => integer().nullable()();
  TextColumn get bodyPath => text().nullable()();
  TextColumn get responseJson => text().nullable()();
  TextColumn get error => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Collections, Folders, Requests, Environments, Variables, HistoryEntries])
class FetchboxDatabase extends _$FetchboxDatabase {
  FetchboxDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('CREATE INDEX history_sent_at ON history_entries (sent_at DESC)');
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

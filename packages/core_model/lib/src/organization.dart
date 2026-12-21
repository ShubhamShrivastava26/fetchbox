import 'package:meta/meta.dart';

/// A top-level group of saved requests.
@immutable
final class Collection {
  const Collection({required this.id, required this.name, this.sortOrder = 0});
  final String id;
  final String name;
  final int sortOrder;

  @override
  bool operator ==(Object other) => other is Collection && other.id == id && other.name == name;
  @override
  int get hashCode => Object.hash(id, name);
}

/// A folder inside a collection.
@immutable
final class Folder {
  const Folder({required this.id, required this.collectionId, required this.name, this.sortOrder = 0});
  final String id;
  final String collectionId;
  final String name;
  final int sortOrder;

  @override
  bool operator ==(Object other) =>
      other is Folder && other.id == id && other.name == name && other.collectionId == collectionId;
  @override
  int get hashCode => Object.hash(id, name, collectionId);
}

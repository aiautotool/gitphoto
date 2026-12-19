import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import '../catalog.dart';
import '../kcv.dart';

class MemoryDb extends GeneratedDatabase {
  final String key;
  MemoryDb(this.key, QueryExecutor executor) : super(executor);
  factory MemoryDb.open(Directory dir, String key) => MemoryDb(
    key,
    NativeDatabase.createInBackground(
      File('${dir.path}/${fingerprint(key, "memories/database")}.sqlite'),
    ),
  );
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement('CREATE TABLE vault(id TEXT PRIMARY KEY)');
      await customStatement(
        'CREATE TABLE entries(scope TEXT NOT NULL REFERENCES vault(id), id TEXT NOT NULL, data BLOB NOT NULL, PRIMARY KEY(scope,id))',
      );
      await customStatement('CREATE INDEX by_id ON entries(id)');
      await customStatement('INSERT INTO vault VALUES (?)', [scope]);
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys=ON');
    },
  );
  late final scope = fingerprint(key, 'memory/v1');
  String ref(String id) => fingerprint(key, 'memory/v1/$id');
  Future<Map?> getRecord(String name) async {
    final id = ref(name);
    final row = await customSelect(
      'SELECT data FROM entries WHERE scope=? AND id=?',
      variables: [Variable.withString(scope), Variable.withString(id)],
    ).getSingleOrNull();
    if (row == null) return null;
    final value = await Kcv(id, key).open(row.read<Uint8List>('data'));
    return jsonDecode(utf8.decode(value)) as Map;
  }

  Future<void> save(String name, Map data) async {
    final id = ref(name);
    final encrypted = await Kcv(id, key).seal(bytes(jsonEncode(data)));
    await customStatement('INSERT OR REPLACE INTO entries VALUES (?,?,?)', [
      scope,
      id,
      encrypted,
    ]);
  }

  Future<void> checkpoint(Map<String, Map> records) => transaction(() async {
    for (final r in records.entries) {
      await save(r.key, r.value);
    }
  });
}

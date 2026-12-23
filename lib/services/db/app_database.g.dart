// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $SavedKeysTable extends SavedKeys
    with TableInfo<$SavedKeysTable, SavedKey> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
      'kind', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [name, kind];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_keys';
  @override
  VerificationContext validateIntegrity(Insertable<SavedKey> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
          _kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name};
  @override
  SavedKey map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedKey(
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      kind: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
    );
  }

  @override
  $SavedKeysTable createAlias(String alias) {
    return $SavedKeysTable(attachedDatabase, alias);
  }
}

class SavedKey extends DataClass implements Insertable<SavedKey> {
  final String name;

  /// 'l' lista de textos · 'a' arreglo JSON partido en elementos ·
  /// 's' un solo texto.
  final String kind;
  const SavedKey({required this.name, required this.kind});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    return map;
  }

  SavedKeysCompanion toCompanion(bool nullToAbsent) {
    return SavedKeysCompanion(
      name: Value(name),
      kind: Value(kind),
    );
  }

  factory SavedKey.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedKey(
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
    };
  }

  SavedKey copyWith({String? name, String? kind}) => SavedKey(
        name: name ?? this.name,
        kind: kind ?? this.kind,
      );
  SavedKey copyWithCompanion(SavedKeysCompanion data) {
    return SavedKey(
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedKey(')
          ..write('name: $name, ')
          ..write('kind: $kind')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, kind);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedKey && other.name == this.name && other.kind == this.kind);
}

class SavedKeysCompanion extends UpdateCompanion<SavedKey> {
  final Value<String> name;
  final Value<String> kind;
  final Value<int> rowid;
  const SavedKeysCompanion({
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedKeysCompanion.insert({
    required String name,
    required String kind,
    this.rowid = const Value.absent(),
  })  : name = Value(name),
        kind = Value(kind);
  static Insertable<SavedKey> custom({
    Expression<String>? name,
    Expression<String>? kind,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedKeysCompanion copyWith(
      {Value<String>? name, Value<String>? kind, Value<int>? rowid}) {
    return SavedKeysCompanion(
      name: name ?? this.name,
      kind: kind ?? this.kind,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedKeysCompanion(')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SavedItemsTable extends SavedItems
    with TableInfo<$SavedItemsTable, SavedItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SavedItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
      'ord', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
      'body', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [name, ord, body];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'saved_items';
  @override
  VerificationContext validateIntegrity(Insertable<SavedItem> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('ord')) {
      context.handle(
          _ordMeta, ord.isAcceptableOrUnknown(data['ord']!, _ordMeta));
    } else if (isInserting) {
      context.missing(_ordMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
          _bodyMeta, body.isAcceptableOrUnknown(data['body']!, _bodyMeta));
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {name, ord};
  @override
  SavedItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SavedItem(
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      ord: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}ord'])!,
      body: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}body'])!,
    );
  }

  @override
  $SavedItemsTable createAlias(String alias) {
    return $SavedItemsTable(attachedDatabase, alias);
  }
}

class SavedItem extends DataClass implements Insertable<SavedItem> {
  final String name;

  /// Orden dentro de la clave. Deja huecos para insertar en medio.
  final int ord;
  final String body;
  const SavedItem({required this.name, required this.ord, required this.body});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['name'] = Variable<String>(name);
    map['ord'] = Variable<int>(ord);
    map['body'] = Variable<String>(body);
    return map;
  }

  SavedItemsCompanion toCompanion(bool nullToAbsent) {
    return SavedItemsCompanion(
      name: Value(name),
      ord: Value(ord),
      body: Value(body),
    );
  }

  factory SavedItem.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SavedItem(
      name: serializer.fromJson<String>(json['name']),
      ord: serializer.fromJson<int>(json['ord']),
      body: serializer.fromJson<String>(json['body']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'ord': serializer.toJson<int>(ord),
      'body': serializer.toJson<String>(body),
    };
  }

  SavedItem copyWith({String? name, int? ord, String? body}) => SavedItem(
        name: name ?? this.name,
        ord: ord ?? this.ord,
        body: body ?? this.body,
      );
  SavedItem copyWithCompanion(SavedItemsCompanion data) {
    return SavedItem(
      name: data.name.present ? data.name.value : this.name,
      ord: data.ord.present ? data.ord.value : this.ord,
      body: data.body.present ? data.body.value : this.body,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SavedItem(')
          ..write('name: $name, ')
          ..write('ord: $ord, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, ord, body);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SavedItem &&
          other.name == this.name &&
          other.ord == this.ord &&
          other.body == this.body);
}

class SavedItemsCompanion extends UpdateCompanion<SavedItem> {
  final Value<String> name;
  final Value<int> ord;
  final Value<String> body;
  final Value<int> rowid;
  const SavedItemsCompanion({
    this.name = const Value.absent(),
    this.ord = const Value.absent(),
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SavedItemsCompanion.insert({
    required String name,
    required int ord,
    required String body,
    this.rowid = const Value.absent(),
  })  : name = Value(name),
        ord = Value(ord),
        body = Value(body);
  static Insertable<SavedItem> custom({
    Expression<String>? name,
    Expression<int>? ord,
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (name != null) 'name': name,
      if (ord != null) 'ord': ord,
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SavedItemsCompanion copyWith(
      {Value<String>? name,
      Value<int>? ord,
      Value<String>? body,
      Value<int>? rowid}) {
    return SavedItemsCompanion(
      name: name ?? this.name,
      ord: ord ?? this.ord,
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SavedItemsCompanion(')
          ..write('name: $name, ')
          ..write('ord: $ord, ')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $SavedKeysTable savedKeys = $SavedKeysTable(this);
  late final $SavedItemsTable savedItems = $SavedItemsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [savedKeys, savedItems];
}

typedef $$SavedKeysTableCreateCompanionBuilder = SavedKeysCompanion Function({
  required String name,
  required String kind,
  Value<int> rowid,
});
typedef $$SavedKeysTableUpdateCompanionBuilder = SavedKeysCompanion Function({
  Value<String> name,
  Value<String> kind,
  Value<int> rowid,
});

class $$SavedKeysTableFilterComposer
    extends Composer<_$AppDatabase, $SavedKeysTable> {
  $$SavedKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind => $composableBuilder(
      column: $table.kind, builder: (column) => ColumnFilters(column));
}

class $$SavedKeysTableOrderingComposer
    extends Composer<_$AppDatabase, $SavedKeysTable> {
  $$SavedKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind => $composableBuilder(
      column: $table.kind, builder: (column) => ColumnOrderings(column));
}

class $$SavedKeysTableAnnotationComposer
    extends Composer<_$AppDatabase, $SavedKeysTable> {
  $$SavedKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);
}

class $$SavedKeysTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SavedKeysTable,
    SavedKey,
    $$SavedKeysTableFilterComposer,
    $$SavedKeysTableOrderingComposer,
    $$SavedKeysTableAnnotationComposer,
    $$SavedKeysTableCreateCompanionBuilder,
    $$SavedKeysTableUpdateCompanionBuilder,
    (SavedKey, BaseReferences<_$AppDatabase, $SavedKeysTable, SavedKey>),
    SavedKey,
    PrefetchHooks Function()> {
  $$SavedKeysTableTableManager(_$AppDatabase db, $SavedKeysTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedKeysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedKeysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> name = const Value.absent(),
            Value<String> kind = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedKeysCompanion(
            name: name,
            kind: kind,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String name,
            required String kind,
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedKeysCompanion.insert(
            name: name,
            kind: kind,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$SavedKeysTable, SavedKey>(table),
                    BaseReferences<_$AppDatabase, $SavedKeysTable, SavedKey>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SavedKeysTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SavedKeysTable,
    SavedKey,
    $$SavedKeysTableFilterComposer,
    $$SavedKeysTableOrderingComposer,
    $$SavedKeysTableAnnotationComposer,
    $$SavedKeysTableCreateCompanionBuilder,
    $$SavedKeysTableUpdateCompanionBuilder,
    (SavedKey, BaseReferences<_$AppDatabase, $SavedKeysTable, SavedKey>),
    SavedKey,
    PrefetchHooks Function()>;
typedef $$SavedItemsTableCreateCompanionBuilder = SavedItemsCompanion Function({
  required String name,
  required int ord,
  required String body,
  Value<int> rowid,
});
typedef $$SavedItemsTableUpdateCompanionBuilder = SavedItemsCompanion Function({
  Value<String> name,
  Value<int> ord,
  Value<String> body,
  Value<int> rowid,
});

class $$SavedItemsTableFilterComposer
    extends Composer<_$AppDatabase, $SavedItemsTable> {
  $$SavedItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get ord => $composableBuilder(
      column: $table.ord, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get body => $composableBuilder(
      column: $table.body, builder: (column) => ColumnFilters(column));
}

class $$SavedItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $SavedItemsTable> {
  $$SavedItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ord => $composableBuilder(
      column: $table.ord, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get body => $composableBuilder(
      column: $table.body, builder: (column) => ColumnOrderings(column));
}

class $$SavedItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SavedItemsTable> {
  $$SavedItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);
}

class $$SavedItemsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SavedItemsTable,
    SavedItem,
    $$SavedItemsTableFilterComposer,
    $$SavedItemsTableOrderingComposer,
    $$SavedItemsTableAnnotationComposer,
    $$SavedItemsTableCreateCompanionBuilder,
    $$SavedItemsTableUpdateCompanionBuilder,
    (SavedItem, BaseReferences<_$AppDatabase, $SavedItemsTable, SavedItem>),
    SavedItem,
    PrefetchHooks Function()> {
  $$SavedItemsTableTableManager(_$AppDatabase db, $SavedItemsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SavedItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SavedItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SavedItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> name = const Value.absent(),
            Value<int> ord = const Value.absent(),
            Value<String> body = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedItemsCompanion(
            name: name,
            ord: ord,
            body: body,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String name,
            required int ord,
            required String body,
            Value<int> rowid = const Value.absent(),
          }) =>
              SavedItemsCompanion.insert(
            name: name,
            ord: ord,
            body: body,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$SavedItemsTable, SavedItem>(table),
                    BaseReferences<_$AppDatabase, $SavedItemsTable, SavedItem>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SavedItemsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SavedItemsTable,
    SavedItem,
    $$SavedItemsTableFilterComposer,
    $$SavedItemsTableOrderingComposer,
    $$SavedItemsTableAnnotationComposer,
    $$SavedItemsTableCreateCompanionBuilder,
    $$SavedItemsTableUpdateCompanionBuilder,
    (SavedItem, BaseReferences<_$AppDatabase, $SavedItemsTable, SavedItem>),
    SavedItem,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$SavedKeysTableTableManager get savedKeys =>
      $$SavedKeysTableTableManager(_db, _db.savedKeys);
  $$SavedItemsTableTableManager get savedItems =>
      $$SavedItemsTableTableManager(_db, _db.savedItems);
}

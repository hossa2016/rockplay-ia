import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// Una clave guardada (favoritos, historial, listas…) y de qué tipo es.
/// Las claves son las de siempre: ver PrefKeys.
class SavedKeys extends Table {
  TextColumn get name => text()();

  /// 'l' lista de textos · 'a' arreglo JSON partido en elementos ·
  /// 's' un solo texto.
  TextColumn get kind => text()();

  @override
  Set<Column<Object>> get primaryKey => {name};
}

/// Cada elemento de una clave en su propia fila: una canción del historial,
/// una escucha, una lista… Así, al cambiar uno solo se escribe ese.
class SavedItems extends Table {
  TextColumn get name => text()();

  /// Orden dentro de la clave. Deja huecos para insertar en medio.
  IntColumn get ord => integer()();
  TextColumn get body => text()();

  @override
  Set<Column<Object>> get primaryKey => {name, ord};
}

/// Base de datos de la app (drift sobre SQLite). El código de
/// app_database.g.dart lo genera `dart run build_runner build`.
@DriftDatabase(tables: [SavedKeys, SavedItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  // WAL: escribir no bloquea leer, y si la app se cierra a la mitad queda
  // completo lo anterior.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (_) async {
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement('PRAGMA synchronous = NORMAL');
        },
      );
}

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Base de datos SQLite local de la app (`sdcc_mobile.db`).
///
/// El esquema v1 replica la sección «Modelo local» del plan maestro móvil.
/// Cualquier cambio de esquema debe subir [schemaVersion] y añadir su migración
/// en [_onUpgrade]; las features de catálogo/pedidos usan las mismas tablas.
///
/// El token de sesión no se guarda aquí: vive en `SecureTokenStore`.
class AppDatabase {
  /// [factory] y [databasePath] son inyectables para probar con
  /// `sqflite_common_ffi`.
  AppDatabase({DatabaseFactory? factory, this.databasePath})
      : _factory = factory ?? databaseFactory;

  /// Nombre del archivo de la base de datos.
  static const databaseName = 'sdcc_mobile.db';

  /// Versión actual del esquema.
  static const schemaVersion = 1;

  /// Tablas con datos de usuario que se vacían al cerrar sesión (RF12).
  ///
  /// Al añadir una tabla nueva hay que sumarla aquí: el logout no debe dejar
  /// datos del usuario anterior visibles para el siguiente.
  static const List<String> dataTableNames = [
    'products',
    'orders',
    'order_items',
    'sagas',
    'pending_operations',
    'sync_metadata',
  ];

  final DatabaseFactory _factory;

  /// Ruta alternativa de la base (tests o escritorios); `null` usa la del
  /// sistema en Android.
  final String? databasePath;
  Database? _database;

  /// Instancia operativa; abre la base en la primera llamada.
  Future<Database> get database async => _database ??= await open();

  /// Abre (o reutiliza) la base de datos.
  Future<Database> open() async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final path =
        databasePath ?? p.join(await _factory.getDatabasesPath(), databaseName);
    final db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    _database = db;
    return db;
  }

  /// Cierra la conexión (seguro aunque nunca se haya abierto).
  Future<void> close() async {
    final db = _database;
    _database = null;
    await db?.close();
  }

  /// Vacía todas las tablas de datos sin borrar el esquema ni la conexión.
  ///
  /// Se usa al cerrar sesión (RF12 / issue #56): otro usuario del dispositivo
  /// no debe ver catálogo, pedidos, cola pendiente ni marcas de sincronización
  /// del anterior. Se hace en una sola transacción: o queda todo limpio o
  /// nada cambia.
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in dataTableNames) {
        await txn.delete(table);
      }
    });
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final statement in _schemaV1) {
      batch.execute(statement);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Migraciones incrementales: registra aquí cada paso nuevo (v1→v2, v2→v3,
    // ...) y sube `schemaVersion` a la vez. Nunca edites el esquema v1 en su
    // sitio: las bases ya instaladas solo avanzan por migraciones.
    final migrations = <int, Future<void> Function(Database)>{
      // 2: _migrateToV2,
    };
    for (var target = oldVersion + 1; target <= newVersion; target++) {
      final migrate = migrations[target];
      if (migrate == null) {
        throw StateError(
          'Falta la migración de la base local a la versión $target',
        );
      }
      await migrate(db);
    }
  }

  /// Esquema v1: tablas e índices del contrato congelado.
  static const List<String> _schemaV1 = [
    '''
CREATE TABLE products(
  product_code TEXT PRIMARY KEY,
  name TEXT,
  description TEXT,
  stock INTEGER,
  unit_price REAL,
  updated_at TEXT
)''',
    '''
CREATE TABLE orders(
  id INTEGER PRIMARY KEY,
  order_number TEXT UNIQUE,
  customer_name TEXT,
  status TEXT,
  total_amount REAL,
  created_at TEXT
)''',
    '''
CREATE TABLE order_items(
  id INTEGER,
  order_id INTEGER,
  product_code TEXT,
  product_name TEXT,
  quantity INTEGER,
  unit_price REAL,
  subtotal REAL
)''',
    '''
CREATE TABLE sagas(
  order_number TEXT PRIMARY KEY,
  status TEXT,
  current_step TEXT,
  correlation_id TEXT,
  failure_reason TEXT,
  terminal INTEGER,
  updated_at TEXT
)''',
    '''
CREATE TABLE pending_operations(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT,
  payload TEXT,
  idempotency_key TEXT UNIQUE,
  created_at TEXT,
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT
)''',
    '''
CREATE TABLE sync_metadata(
  key TEXT PRIMARY KEY,
  value TEXT
)''',
    'CREATE INDEX idx_orders_created_at ON orders(created_at)',
    'CREATE INDEX idx_pending_operations_created_at '
        'ON pending_operations(created_at)',
    'CREATE INDEX idx_sagas_correlation_id ON sagas(correlation_id)',
  ];
}

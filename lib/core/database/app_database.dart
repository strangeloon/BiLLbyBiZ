import 'package:credit_ledger_app/core/constants/app_constants.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  const AppDatabase._();

  static Future<Database> open() async {
    final databasePath = await getDatabasesPath();
    return openDatabase(
      join(databasePath, AppConstants.databaseName),
      version: AppConstants.databaseVersion,
      onConfigure: onConfigure,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
    );
  }

  static Future<void> onConfigure(Database database) {
    return database.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> onCreate(Database database, int version) async {
    await _createSchema(database);
  }

  static Future<void> onUpgrade(
    Database database,
    int oldVersion,
    int newVersion,
  ) async {
    await _createSchema(database);
  }

  static Future<void> _createSchema(Database database) async {
    final batch = database.batch();
    batch.execute('''
      CREATE TABLE IF NOT EXISTS parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        type TEXT NOT NULL CHECK (type IN ('customer', 'supplier', 'both')),
        opening_balance REAL NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sku TEXT UNIQUE,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        default_price REAL NOT NULL CHECK (default_price >= 0),
        stock_qty REAL NOT NULL DEFAULT 0,
        reorder_level REAL NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS customer_prices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        party_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        custom_price REAL NOT NULL CHECK (custom_price >= 0),
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        UNIQUE (party_id, product_id),
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_number TEXT NOT NULL,
        bill_type TEXT NOT NULL CHECK (bill_type IN ('purchase', 'order')),
        party_id INTEGER NOT NULL,
        bill_date TEXT NOT NULL,
        total_amount REAL NOT NULL CHECK (total_amount >= 0),
        paid_amount REAL NOT NULL CHECK (paid_amount >= 0),
        status TEXT NOT NULL,
        pdf_path TEXT,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE RESTRICT
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS bill_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        qty REAL NOT NULL CHECK (qty > 0),
        unit_price REAL NOT NULL CHECK (unit_price >= 0),
        line_total REAL NOT NULL CHECK (line_total >= 0),
        FOREIGN KEY (bill_id) REFERENCES bills(id) ON DELETE RESTRICT,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS ledger_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        party_id INTEGER,
        entry_type TEXT NOT NULL CHECK (
          entry_type IN (
            'receivable_sale',
            'payable_purchase',
            'payment_in',
            'payment_out',
            'expense'
          )
        ),
        amount REAL NOT NULL CHECK (amount >= 0),
        reference_bill_id INTEGER,
        notes TEXT,
        created_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE RESTRICT,
        FOREIGN KEY (reference_bill_id) REFERENCES bills(id) ON DELETE RESTRICT
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS sync_id_map (
        table_name TEXT NOT NULL,
        local_id INTEGER NOT NULL,
        origin_device_id TEXT NOT NULL,
        remote_id INTEGER NOT NULL,
        PRIMARY KEY (table_name, local_id),
        UNIQUE (table_name, origin_device_id, remote_id)
      )
    ''');
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_customer_prices_party '
      'ON customer_prices (party_id, product_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_bills_party_date '
      'ON bills (party_id, bill_date)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_entries_party '
      'ON ledger_entries (party_id, created_at)',
    );
    await batch.commit(noResult: true);
  }
}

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
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        database,
        'bills',
        'is_deleted',
        'INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1))',
      );
      await _addColumnIfMissing(
        database,
        'bill_items',
        'is_deleted',
        'INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1))',
      );
      await _addColumnIfMissing(
        database,
        'ledger_entries',
        'is_deleted',
        'INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1))',
      );
    }
    if (oldVersion < 5) {
      for (final (column, definition) in const [
        ('address_line1', 'TEXT'),
        ('address_line2', 'TEXT'),
        ('state_name', 'TEXT'),
        ('state_code', 'TEXT'),
        ('gstin', 'TEXT'),
        ('udyam_no', 'TEXT'),
      ]) {
        await _addColumnIfMissing(database, 'parties', column, definition);
      }
      await _addColumnIfMissing(database, 'products', 'hsn_code', 'TEXT');
      await _addColumnIfMissing(
        database,
        'products',
        'gst_rate',
        'REAL NOT NULL DEFAULT 18.0',
      );
      for (final column in const [
        'delivery_note',
        'payment_terms',
        'supplier_ref',
        'other_ref',
        'buyer_order_no',
        'buyer_order_date',
        'despatch_doc_no',
        'delivery_note_date',
        'despatched_through',
        'destination',
        'terms_of_delivery',
      ]) {
        await _addColumnIfMissing(database, 'bills', column, 'TEXT');
      }
      for (final column in const [
        'subtotal',
        'cgst_amount',
        'sgst_amount',
        'round_off',
        'total_qty',
      ]) {
        await _addColumnIfMissing(
          database,
          'bills',
          column,
          'REAL NOT NULL DEFAULT 0',
        );
      }
      await _addColumnIfMissing(database, 'bill_items', 'hsn_code', 'TEXT');
      await _addColumnIfMissing(
        database,
        'bill_items',
        'gst_rate',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        database,
        'bill_items',
        'disc_pct',
        'REAL NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(
        database,
        'parties',
        'is_active',
        'INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))',
      );
      await _addColumnIfMissing(
        database,
        'bills',
        'is_active',
        'INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))',
      );
      await _addColumnIfMissing(
        database,
        'customer_prices',
        'is_deleted',
        'INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1))',
      );
    }
  }

  static Future<void> _createSchema(Database database) async {
    final batch = database.batch();
    batch.execute('''
      CREATE TABLE IF NOT EXISTS parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        type TEXT NOT NULL CHECK (type IN ('customer', 'supplier', 'both')),
        address_line1 TEXT,
        address_line2 TEXT,
        state_name TEXT,
        state_code TEXT,
        gstin TEXT,
        udyam_no TEXT,
        opening_balance REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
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
        hsn_code TEXT,
        gst_rate REAL NOT NULL DEFAULT 18.0 CHECK (gst_rate >= 0),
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
        is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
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
        delivery_note TEXT,
        payment_terms TEXT,
        supplier_ref TEXT,
        other_ref TEXT,
        buyer_order_no TEXT,
        buyer_order_date TEXT,
        despatch_doc_no TEXT,
        delivery_note_date TEXT,
        despatched_through TEXT,
        destination TEXT,
        terms_of_delivery TEXT,
        subtotal REAL NOT NULL DEFAULT 0,
        cgst_amount REAL NOT NULL DEFAULT 0,
        sgst_amount REAL NOT NULL DEFAULT 0,
        round_off REAL NOT NULL DEFAULT 0,
        total_qty REAL NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
        is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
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
        hsn_code TEXT,
        gst_rate REAL NOT NULL DEFAULT 0 CHECK (gst_rate >= 0),
        disc_pct REAL NOT NULL DEFAULT 0 CHECK (disc_pct >= 0 AND disc_pct <= 100),
        is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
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
        is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE RESTRICT,
        FOREIGN KEY (reference_bill_id) REFERENCES bills(id) ON DELETE RESTRICT
      )
    ''');
    batch.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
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

  static Future<void> _addColumnIfMissing(
    Database database,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await database.rawQuery('PRAGMA table_info($table)');
    if (columns.any((row) => row['name'] == column)) {
      return;
    }
    await database.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }
}

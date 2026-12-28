import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SyncResult {
  const SyncResult({required this.pushed, required this.pulled});

  final int pushed;
  final int pulled;
}

class SyncService {
  const SyncService({required this.client, required this.database});

  static const _pageSize = 500;
  static const _conflictTarget = 'owner_id,origin_device_id,id';

  final SupabaseClient client;
  final Database database;

  Future<SyncResult> synchronize() async {
    final user = client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in before syncing this ledger.');
    }

    final serverTime = await _getServerTime();
    await _bindOwner(user.id);
    final deviceId = await _getOrCreateDeviceId();
    final cursor =
        await _metadataValue('server_sync_cursor') ??
        '1970-01-01T00:00:00.000Z';

    var pushed = 0;
    pushed += await _pushPendingTable(
      table: 'parties',
      ownerId: user.id,
      deviceId: deviceId,
    );
    pushed += await _pushPendingTable(
      table: 'products',
      ownerId: user.id,
      deviceId: deviceId,
    );
    await _pullTable(table: 'products', ownerId: user.id, cursor: cursor);
    pushed += await _pushPendingTable(
      table: 'customer_prices',
      ownerId: user.id,
      deviceId: deviceId,
    );

    final pendingBills = await database.query(
      'bills',
      where: "sync_status = 'pending'",
      orderBy: 'id',
    );
    pushed += await _pushRows(
      table: 'bills',
      rows: pendingBills,
      ownerId: user.id,
      deviceId: deviceId,
      markSynced: false,
    );
    pushed += await _pushBillItems(
      pendingBills: pendingBills,
      ownerId: user.id,
      deviceId: deviceId,
    );
    await _markRowsSynced('bills', pendingBills);

    pushed += await _pushPendingTable(
      table: 'ledger_entries',
      ownerId: user.id,
      deviceId: deviceId,
    );

    var pulled = 0;
    for (final table in const [
      'parties',
      'products',
      'customer_prices',
      'bills',
      'bill_items',
      'ledger_entries',
    ]) {
      pulled += await _pullTable(
        table: table,
        ownerId: user.id,
        cursor: cursor,
      );
    }

    await _setMetadataValue('server_sync_cursor', serverTime);
    return SyncResult(pushed: pushed, pulled: pulled);
  }

  Future<String> _getServerTime() async {
    final value = await client.rpc('sync_server_time');
    if (value is! String) {
      throw FormatException(
        'sync_server_time returned an unexpected value: $value',
      );
    }
    return DateTime.parse(value).toUtc().toIso8601String();
  }

  Future<void> _bindOwner(String ownerId) async {
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'sync_metadata',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: ['owner_id'],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final savedOwnerId = rows.single['value'] as String;
        if (savedOwnerId != ownerId) {
          throw StateError(
            'This local ledger is already linked to a different Supabase '
            'owner. Do not switch accounts on this installation.',
          );
        }
        return;
      }
      await transaction.insert('sync_metadata', {
        'key': 'owner_id',
        'value': ownerId,
      });
    });
  }

  Future<String> _getOrCreateDeviceId() async {
    final existing = await _metadataValue('device_id');
    if (existing != null) {
      return existing;
    }
    final generated = _newUuid();
    await _setMetadataValue('device_id', generated);
    return generated;
  }

  Future<String?> _metadataValue(String key) async {
    final rows = await database.query(
      'sync_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> _setMetadataValue(String key, String value) async {
    await database.insert('sync_metadata', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> _pushPendingTable({
    required String table,
    required String ownerId,
    required String deviceId,
  }) async {
    final rows = await database.query(
      table,
      where: "sync_status = 'pending'",
      orderBy: 'id',
    );
    return _pushRows(
      table: table,
      rows: rows,
      ownerId: ownerId,
      deviceId: deviceId,
    );
  }

  Future<int> _pushRows({
    required String table,
    required List<Map<String, Object?>> rows,
    required String ownerId,
    required String deviceId,
    bool markSynced = true,
  }) async {
    var pushed = 0;
    for (final chunk in _chunks(rows, _pageSize)) {
      final payload = <Map<String, Object?>>[];
      for (final row in chunk) {
        payload.add(
          await _serializeLocalRow(
            table: table,
            row: row,
            ownerId: ownerId,
            deviceId: deviceId,
          ),
        );
      }
      await client.from(table).upsert(payload, onConflict: _conflictTarget);
      if (markSynced) {
        await _markRowsSynced(table, chunk);
      }
      pushed += chunk.length;
    }
    return pushed;
  }

  Future<Map<String, Object?>> _serializeLocalRow({
    required String table,
    required Map<String, Object?> row,
    required String ownerId,
    required String deviceId,
  }) async {
    final localId = _asInt(row['id'], '$table.id');
    final identity = await _localIdentity(table, localId, deviceId);
    final payload = Map<String, Object?>.from(row)
      ..remove('sync_status')
      ..addAll({
        'owner_id': ownerId,
        'origin_device_id': identity.originDeviceId,
        'id': identity.remoteId,
        if (table == 'customer_prices' ||
            table == 'bills' ||
            table == 'bill_items' ||
            table == 'ledger_entries')
          'is_deleted': row['is_deleted'] == 1,
        if (table == 'parties' || table == 'bills')
          'is_active': row['is_active'] == 1,
        if (table == 'bills') 'pdf_path': null,
      });
    if (table == 'products') {
      payload['stock_baseline'] = await _productStockBaseline(
        localId,
        _asDouble(row['stock_qty'], 'products.stock_qty'),
      );
    }

    switch (table) {
      case 'customer_prices':
        await _serializeReference(
          payload,
          row,
          localColumn: 'party_id',
          deviceColumn: 'party_origin_device_id',
          targetTable: 'parties',
          deviceId: deviceId,
        );
        await _serializeReference(
          payload,
          row,
          localColumn: 'product_id',
          deviceColumn: 'product_origin_device_id',
          targetTable: 'products',
          deviceId: deviceId,
        );
      case 'bills':
        await _serializeReference(
          payload,
          row,
          localColumn: 'party_id',
          deviceColumn: 'party_origin_device_id',
          targetTable: 'parties',
          deviceId: deviceId,
        );
      case 'bill_items':
        await _serializeReference(
          payload,
          row,
          localColumn: 'bill_id',
          deviceColumn: 'bill_origin_device_id',
          targetTable: 'bills',
          deviceId: deviceId,
        );
        await _serializeReference(
          payload,
          row,
          localColumn: 'product_id',
          deviceColumn: 'product_origin_device_id',
          targetTable: 'products',
          deviceId: deviceId,
        );
      case 'ledger_entries':
        await _serializeReference(
          payload,
          row,
          localColumn: 'party_id',
          deviceColumn: 'party_origin_device_id',
          targetTable: 'parties',
          deviceId: deviceId,
        );
        await _serializeReference(
          payload,
          row,
          localColumn: 'reference_bill_id',
          deviceColumn: 'bill_origin_device_id',
          targetTable: 'bills',
          deviceId: deviceId,
        );
    }

    if (table == 'bill_items') {
      payload.remove('sync_status');
    } else {
      payload['sync_status'] = 'synced';
    }
    return payload;
  }

  Future<void> _serializeReference(
    Map<String, Object?> payload,
    Map<String, Object?> row, {
    required String localColumn,
    required String deviceColumn,
    required String targetTable,
    required String deviceId,
  }) async {
    final localId = row[localColumn];
    if (localId == null) {
      payload[deviceColumn] = null;
      return;
    }
    final identity = await _localIdentity(
      targetTable,
      _asInt(localId, '$targetTable.$localColumn'),
      deviceId,
    );
    payload[localColumn] = identity.remoteId;
    payload[deviceColumn] = identity.originDeviceId;
  }

  Future<_RemoteIdentity> _localIdentity(
    String table,
    int localId,
    String deviceId,
  ) async {
    final rows = await database.query(
      'sync_id_map',
      columns: ['origin_device_id', 'remote_id'],
      where: 'table_name = ? AND local_id = ?',
      whereArgs: [table, localId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return _RemoteIdentity(
        originDeviceId: rows.single['origin_device_id'] as String,
        remoteId: rows.single['remote_id'] as int,
      );
    }
    await database.insert('sync_id_map', {
      'table_name': table,
      'local_id': localId,
      'origin_device_id': deviceId,
      'remote_id': localId,
    });
    return _RemoteIdentity(originDeviceId: deviceId, remoteId: localId);
  }

  Future<int> _pushBillItems({
    required List<Map<String, Object?>> pendingBills,
    required String ownerId,
    required String deviceId,
  }) async {
    var pushed = 0;
    final billIds = pendingBills.map((row) => _asInt(row['id'], 'bills.id'));
    for (final idChunk in _chunks(billIds.toList(), 300)) {
      final placeholders = List.filled(idChunk.length, '?').join(',');
      final rows = await database.query(
        'bill_items',
        where: 'bill_id IN ($placeholders)',
        whereArgs: idChunk,
        orderBy: 'id',
      );
      pushed += await _pushRows(
        table: 'bill_items',
        rows: rows,
        ownerId: ownerId,
        deviceId: deviceId,
        markSynced: false,
      );
    }
    return pushed;
  }

  Future<void> _markRowsSynced(
    String table,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty || table == 'bill_items') {
      return;
    }
    final batch = database.batch();
    for (final row in rows) {
      final fields = row.entries.where((entry) => entry.key != 'id').toList();
      final where = [
        'id = ?',
        ...fields.map((field) => '${field.key} IS ?'),
      ].join(' AND ');
      final whereArgs = [
        _asInt(row['id'], '$table.id'),
        ...fields.map((field) => field.value),
      ];
      batch.update(
        table,
        {'sync_status': 'synced'},
        where: where,
        whereArgs: whereArgs,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<int> _pullTable({
    required String table,
    required String ownerId,
    required String cursor,
  }) async {
    var offset = 0;
    var pulled = 0;
    while (true) {
      final page = await client
          .from(table)
          .select()
          .eq('owner_id', ownerId)
          .gte('synced_at', cursor)
          .order('synced_at')
          .order('origin_device_id')
          .order('id')
          .range(offset, offset + _pageSize - 1);
      if (page.isEmpty) {
        break;
      }
      await database.transaction((transaction) async {
        for (final remoteRow in page) {
          final changed = await _applyRemoteRow(
            transaction: transaction,
            table: table,
            remoteRow: Map<String, Object?>.from(remoteRow),
          );
          if (changed) {
            pulled++;
          }
        }
      });
      if (page.length < _pageSize) {
        break;
      }
      offset += page.length;
    }
    return pulled;
  }

  Future<bool> _applyRemoteRow({
    required Transaction transaction,
    required String table,
    required Map<String, Object?> remoteRow,
  }) async {
    final originDeviceId = remoteRow['origin_device_id'];
    if (originDeviceId is! String) {
      throw FormatException('Missing $table.origin_device_id in remote row.');
    }
    final remoteId = _asInt(remoteRow['id'], '$table.id');
    final localValues = await _deserializeRemoteRow(
      transaction: transaction,
      table: table,
      remoteRow: remoteRow,
    );
    final mapped = await transaction.query(
      'sync_id_map',
      columns: ['local_id'],
      where: 'table_name = ? AND origin_device_id = ? AND remote_id = ?',
      whereArgs: [table, originDeviceId, remoteId],
      limit: 1,
    );

    if (mapped.isNotEmpty) {
      final localId = mapped.single['local_id'] as int;
      final existing = await transaction.query(
        table,
        columns: table == 'bill_items' ? ['id'] : ['id', 'sync_status'],
        where: 'id = ?',
        whereArgs: [localId],
        limit: 1,
      );
      if (existing.isNotEmpty && existing.single['sync_status'] == 'pending') {
        return false;
      }
      localValues['id'] = localId;
      if (table == 'bills') {
        await _preserveLocalPdfPath(transaction, localId, localValues);
      }
      if (existing.isEmpty) {
        await transaction.insert(table, localValues);
      } else {
        await transaction.update(
          table,
          localValues..remove('id'),
          where: 'id = ?',
          whereArgs: [localId],
        );
      }
      return true;
    }

    final mergedLocalId = await _findNaturalKeyConflict(
      transaction: transaction,
      table: table,
      values: localValues,
    );
    if (mergedLocalId != null) {
      final existing = await transaction.query(
        table,
        columns: table == 'bill_items' ? ['id'] : ['id', 'sync_status'],
        where: 'id = ?',
        whereArgs: [mergedLocalId],
        limit: 1,
      );
      await transaction.delete(
        'sync_id_map',
        where: 'table_name = ? AND local_id = ?',
        whereArgs: [table, mergedLocalId],
      );
      await transaction.insert('sync_id_map', {
        'table_name': table,
        'local_id': mergedLocalId,
        'origin_device_id': originDeviceId,
        'remote_id': remoteId,
      });
      if (existing.isNotEmpty && existing.single['sync_status'] == 'pending') {
        return false;
      }
      final updateValues = Map<String, Object?>.from(localValues)..remove('id');
      await transaction.update(
        table,
        updateValues,
        where: 'id = ?',
        whereArgs: [mergedLocalId],
      );
      return true;
    }

    final collision = await transaction.query(
      table,
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [remoteId],
      limit: 1,
    );
    int localId;
    if (collision.isEmpty) {
      localValues['id'] = remoteId;
      localId = await transaction.insert(table, localValues);
    } else {
      localValues.remove('id');
      localId = await transaction.insert(table, localValues);
    }
    await transaction.insert('sync_id_map', {
      'table_name': table,
      'local_id': localId,
      'origin_device_id': originDeviceId,
      'remote_id': remoteId,
    });
    return true;
  }

  Future<int?> _findNaturalKeyConflict({
    required Transaction transaction,
    required String table,
    required Map<String, Object?> values,
  }) async {
    String? where;
    List<Object?>? whereArgs;
    if (table == 'products' && values['sku'] != null) {
      where = 'sku = ?';
      whereArgs = [values['sku']];
    } else if (table == 'customer_prices') {
      where = 'party_id = ? AND product_id = ?';
      whereArgs = [values['party_id'], values['product_id']];
    } else {
      return null;
    }
    final conflicts = await transaction.query(
      table,
      columns: ['id'],
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );
    return conflicts.isEmpty ? null : conflicts.single['id'] as int;
  }

  Future<Map<String, Object?>> _deserializeRemoteRow({
    required Transaction transaction,
    required String table,
    required Map<String, Object?> remoteRow,
  }) async {
    final values = Map<String, Object?>.from(remoteRow)
      ..remove('owner_id')
      ..remove('origin_device_id')
      ..remove('synced_at')
      ..remove('stock_baseline');

    switch (table) {
      case 'customer_prices':
        values['party_id'] = await _resolveReference(
          transaction,
          table: 'parties',
          remoteId: remoteRow['party_id'],
          originDeviceId: remoteRow['party_origin_device_id'],
        );
        values['product_id'] = await _resolveReference(
          transaction,
          table: 'products',
          remoteId: remoteRow['product_id'],
          originDeviceId: remoteRow['product_origin_device_id'],
        );
        values.remove('party_origin_device_id');
        values.remove('product_origin_device_id');
      case 'bills':
        values['party_id'] = await _resolveReference(
          transaction,
          table: 'parties',
          remoteId: remoteRow['party_id'],
          originDeviceId: remoteRow['party_origin_device_id'],
        );
        values.remove('party_origin_device_id');
      case 'bill_items':
        values['bill_id'] = await _resolveReference(
          transaction,
          table: 'bills',
          remoteId: remoteRow['bill_id'],
          originDeviceId: remoteRow['bill_origin_device_id'],
        );
        values['product_id'] = await _resolveReference(
          transaction,
          table: 'products',
          remoteId: remoteRow['product_id'],
          originDeviceId: remoteRow['product_origin_device_id'],
        );
        values.remove('bill_origin_device_id');
        values.remove('product_origin_device_id');
      case 'ledger_entries':
        values['party_id'] = await _resolveReference(
          transaction,
          table: 'parties',
          remoteId: remoteRow['party_id'],
          originDeviceId: remoteRow['party_origin_device_id'],
        );
        values['reference_bill_id'] = await _resolveReference(
          transaction,
          table: 'bills',
          remoteId: remoteRow['reference_bill_id'],
          originDeviceId: remoteRow['bill_origin_device_id'],
        );
        values.remove('party_origin_device_id');
        values.remove('bill_origin_device_id');
    }

    if (values.containsKey('updated_at')) {
      values['updated_at'] = _normalizeTimestamp(values['updated_at']);
    }
    if (values.containsKey('is_deleted')) {
      values['is_deleted'] = values['is_deleted'] == true ? 1 : 0;
    }
    if (values.containsKey('is_active')) {
      values['is_active'] = values['is_active'] == true ? 1 : 0;
    }
    if (table == 'bills') {
      values['bill_date'] = _normalizeTimestamp(values['bill_date']);
      for (final field in const ['buyer_order_date', 'delivery_note_date']) {
        final value = values[field];
        if (value is String && value.isNotEmpty) {
          values[field] = _normalizeDate(value);
        }
      }
    }
    if (table == 'ledger_entries') {
      values['created_at'] = _normalizeTimestamp(values['created_at']);
    }
    if (table != 'bill_items') {
      values['sync_status'] = 'synced';
    }
    return values;
  }

  Future<int?> _resolveReference(
    Transaction transaction, {
    required String table,
    required Object? remoteId,
    required Object? originDeviceId,
  }) async {
    if (remoteId == null && originDeviceId == null) {
      return null;
    }
    if (remoteId == null || originDeviceId is! String) {
      throw FormatException('Incomplete remote reference to $table.');
    }
    final mappings = await transaction.query(
      'sync_id_map',
      columns: ['local_id'],
      where: 'table_name = ? AND origin_device_id = ? AND remote_id = ?',
      whereArgs: [table, originDeviceId, _asInt(remoteId, '$table.id')],
      limit: 1,
    );
    if (mappings.isEmpty) {
      throw StateError(
        'Cannot sync a row that references an unknown remote $table record.',
      );
    }
    return mappings.single['local_id'] as int;
  }

  Future<void> _preserveLocalPdfPath(
    Transaction transaction,
    int localId,
    Map<String, Object?> values,
  ) async {
    final existing = await transaction.query(
      'bills',
      columns: ['pdf_path'],
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (existing.isNotEmpty && existing.single['pdf_path'] != null) {
      values['pdf_path'] = existing.single['pdf_path'];
    }
  }

  Future<double> _productStockBaseline(
    int productId,
    double currentStock,
  ) async {
    final rows = await database.rawQuery(
      '''
      SELECT COALESCE(SUM(CASE bills.bill_type
        WHEN 'purchase' THEN bill_items.qty
        ELSE -bill_items.qty
      END), 0) AS movement
      FROM bill_items
      JOIN bills ON bills.id = bill_items.bill_id
      WHERE bill_items.product_id = ?
        AND bill_items.is_deleted = 0
        AND bills.is_deleted = 0
      ''',
      [productId],
    );
    final movement = _asDouble(rows.single['movement'], 'stock movement');
    return currentStock - movement;
  }

  static String _normalizeTimestamp(Object? value) {
    if (value is! String) {
      throw FormatException('Expected a timestamp, received $value.');
    }
    return DateTime.parse(value).toUtc().toIso8601String();
  }

  static String _normalizeDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Expected an invoice date, received $value.');
    }
    return parsed.toIso8601String().substring(0, 10);
  }

  static int _asInt(Object? value, String field) {
    if (value is num) {
      return value.toInt();
    }
    throw FormatException('Expected an integer for $field, received $value.');
  }

  static double _asDouble(Object? value, String field) {
    if (value is num) {
      return value.toDouble();
    }
    throw FormatException('Expected a number for $field, received $value.');
  }

  static String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    final value = hex.join();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }

  static Iterable<List<T>> _chunks<T>(List<T> values, int size) sync* {
    for (var start = 0; start < values.length; start += size) {
      final end = min(start + size, values.length);
      yield values.sublist(start, end);
    }
  }
}

class _RemoteIdentity {
  const _RemoteIdentity({required this.originDeviceId, required this.remoteId});

  final String originDeviceId;
  final int remoteId;
}

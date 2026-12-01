import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Model transaksi stok yang tertunda saat offline atau dalam antrean batch.
class PendingStockTx {
  final String id;
  final String itemId;
  final String itemName;
  final String itemSku;
  final String type; // 'IN', 'OUT', 'ADJUSTMENT'
  final int quantity;
  final String inputUnit;
  final int? inputQty;
  final String? channel;
  final String? refNo;
  final String? notes;
  final DateTime createdAt;

  PendingStockTx({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.itemSku,
    required this.type,
    required this.quantity,
    this.inputUnit = 'pcs',
    this.inputQty,
    this.channel,
    this.refNo,
    this.notes,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'item_id': itemId,
        'item_name': itemName,
        'item_sku': itemSku,
        'type': type,
        'quantity': quantity,
        'input_unit': inputUnit,
        'input_qty': inputQty,
        'channel': channel,
        'ref_no': refNo,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
      };

  factory PendingStockTx.fromJson(Map<String, dynamic> json) => PendingStockTx(
        id: json['id'] as String,
        itemId: json['item_id'] as String,
        itemName: json['item_name'] as String,
        itemSku: json['item_sku'] as String,
        type: json['type'] as String,
        quantity: (json['quantity'] as num).toInt(),
        inputUnit: (json['input_unit'] as String?) ?? 'pcs',
        inputQty: (json['input_qty'] as num?)?.toInt(),
        channel: json['channel'] as String?,
        refNo: json['ref_no'] as String?,
        notes: json['notes'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

/// Layanan antrean offline berbasis SharedPreferences untuk menyimpan dan
/// menyinkronkan mutasi stok saat koneksi kembali stabil.
class OfflineQueueService {
  OfflineQueueService._();
  static const String _storageKey = 'wms_offline_tx_queue_v1';
  static const String _batchStorageKey = 'wms_batch_tx_queue_v1';

  static Future<List<PendingStockTx>> getBatch() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_batchStorageKey) ?? const [];
    return raw
        .map((e) =>
            PendingStockTx.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  static Future<void> saveBatch(List<PendingStockTx> items) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = items.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_batchStorageKey, encoded);
  }

  static Future<void> clearBatch() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_batchStorageKey);
  }

  static Future<List<PendingStockTx>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_storageKey) ?? const [];
    return raw
        .map((e) =>
            PendingStockTx.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  static Future<int> count() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_storageKey) ?? const []).length;
  }

  static Future<void> enqueue(PendingStockTx tx) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList(_storageKey) ?? <String>[];
    final updated = List<String>.from(current)..add(jsonEncode(tx.toJson()));
    await prefs.setStringList(_storageKey, updated);
  }

  static Future<void> removeById(String id) async {
    final items = await getAll();
    items.removeWhere((e) => e.id == id);
    await _saveAll(items);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  /// Menjalankan sinkronisasi berurutan; item yang berhasil dihapus dari antrean.
  /// Mengembalikan jumlah item yang berhasil disinkronkan.
  static Future<int> syncAll(
    Future<void> Function(PendingStockTx tx) executor,
  ) async {
    final items = await getAll();
    if (items.isEmpty) return 0;

    int synced = 0;
    final remaining = <PendingStockTx>[];

    for (var i = 0; i < items.length; i++) {
      final tx = items[i];
      try {
        await executor(tx);
        synced++;
      } catch (_) {
        remaining.addAll(items.sublist(i));
        break;
      }
    }

    await _saveAll(remaining);
    return synced;
  }

  static Future<void> _saveAll(List<PendingStockTx> items) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = items.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_storageKey, encoded);
  }
}

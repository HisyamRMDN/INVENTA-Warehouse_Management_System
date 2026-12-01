import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:warehouse_project/services/offline_queue_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  PendingStockTx makeTx(String id, {String type = 'IN', int qty = 5}) {
    return PendingStockTx(
      id: id,
      itemId: 'item-$id',
      itemName: 'Barang $id',
      itemSku: 'SKU-$id',
      type: type,
      quantity: qty,
      inputUnit: 'pcs',
      inputQty: qty,
      notes: 'Catatan $id',
      createdAt: DateTime(2026, 12, 1, 10, 0),
    );
  }

  group('OfflineQueueService & Batch Queue', () {
    test('enqueue menambah item dan count meningkat', () async {
      expect(await OfflineQueueService.count(), 0);

      await OfflineQueueService.enqueue(makeTx('1'));
      await OfflineQueueService.enqueue(makeTx('2', type: 'ADJUSTMENT', qty: 0));

      expect(await OfflineQueueService.count(), 2);
      final items = await OfflineQueueService.getAll();
      expect(items.length, 2);
      expect(items[0].itemName, 'Barang 1');
      expect(items[1].type, 'ADJUSTMENT');
      expect(items[1].quantity, 0);
    });

    test('removeById menghapus item tertentu dari antrean', () async {
      await OfflineQueueService.enqueue(makeTx('1'));
      await OfflineQueueService.enqueue(makeTx('2'));

      await OfflineQueueService.removeById('1');

      final items = await OfflineQueueService.getAll();
      expect(items.length, 1);
      expect(items.first.id, '2');
    });

    test('syncAll menyinkronkan semua item jika berhasil', () async {
      await OfflineQueueService.enqueue(makeTx('1'));
      await OfflineQueueService.enqueue(makeTx('2'));

      final syncedIds = <String>[];
      final syncedCount = await OfflineQueueService.syncAll((tx) async {
        syncedIds.add(tx.id);
      });

      expect(syncedCount, 2);
      expect(syncedIds, ['1', '2']);
      expect(await OfflineQueueService.count(), 0);
    });

    test('syncAll berhenti saat gagal dan menyisakan item yang belum terkirim',
        () async {
      await OfflineQueueService.enqueue(makeTx('1'));
      await OfflineQueueService.enqueue(makeTx('2'));
      await OfflineQueueService.enqueue(makeTx('3'));

      final syncedCount = await OfflineQueueService.syncAll((tx) async {
        if (tx.id == '2') {
          throw Exception('Koneksi terputus');
        }
      });

      expect(syncedCount, 1);
      final remaining = await OfflineQueueService.getAll();
      expect(remaining.map((e) => e.id).toList(), ['2', '3']);
    });

    test('clear mengosongkan seluruh antrean', () async {
      await OfflineQueueService.enqueue(makeTx('1'));
      await OfflineQueueService.clear();

      expect(await OfflineQueueService.count(), 0);
    });
  });
}

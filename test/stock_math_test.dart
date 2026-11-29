import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_project/core/stock_math.dart';
import 'package:warehouse_project/models/wms_models.dart';

ItemModel _item({
  String sku = 'WOK-ENM-32',
  int stock = 4,
  int min = 24,
  int pack = 12,
  num buy = 78000,
}) =>
    ItemModel(
      id: sku,
      sku: sku,
      name: 'Wajan Wok Enamel 32cm',
      unit: 'Pcs',
      currentStock: stock,
      minStock: min,
      packQty: pack,
      packLabel: 'Dus',
      buyPrice: buy,
    );

void main() {
  group('splitPacks / packEquivalent', () {
    test('1 dus = 12 pcs', () {
      final s = splitPacks(30, 12);
      expect(s.packs, 2);
      expect(s.pcs, 6);
      expect(packEquivalent(30, 12, 'Dus', 'Pcs'), '2 Dus + 6 Pcs');
    });
    test('tanpa kemasan semua jadi ecer', () {
      final s = splitPacks(7, 1);
      expect(s.packs, 0);
      expect(s.pcs, 7);
    });
    test('di bawah satu dus', () {
      expect(packEquivalent(3, 12, 'Dus', 'Pcs'), '0 Dus + 3 Pcs');
    });
  });

  group('stockStatus / stockRatio', () {
    test('kritis, aman, melimpah', () {
      expect(stockStatus(4, 24), StockStatus.critical);
      expect(stockStatus(24, 24), StockStatus.critical);
      expect(stockStatus(40, 24), StockStatus.safe);
      expect(stockStatus(72, 24), StockStatus.abundant);
    });
    test('rasio dibatasi 0..1', () {
      expect(stockRatio(0, 24), 0);
      expect(stockRatio(36, 24), 0.5);
      expect(stockRatio(500, 24), 1);
      expect(stockRatio(5, 0), 1);
    });
  });

  group('restockSuggestion', () {
    test('dibulatkan ke atas per dus', () {
      // butuh (24*2)-4 = 44 pcs -> 4 dus = 48 pcs
      expect(restockSuggestion(current: 4, min: 24, packQty: 12), 48);
    });
    test('tanpa kemasan', () {
      expect(restockSuggestion(current: 2, min: 5, packQty: 1), 8);
    });
    test('minimal 1', () {
      expect(restockSuggestion(current: 100, min: 5, packQty: 1), 1);
    });
  });

  group('RestockPlan & WhatsApp', () {
    test('total estimasi memakai buy_price', () {
      final p = planFor(_item());
      expect(p.orderQtyPcs, 48);
      expect(p.subtotal, 78000 * 48);
      expect(totalEstimate([p, p]), 78000 * 48 * 2);
    });
    test('format WhatsApp memuat SKU, kemasan, dan total', () {
      final text = buildWhatsAppOrder(
        supplier: 'Pabrik X',
        plans: [planFor(_item())],
      );
      expect(text, contains('Halo Pabrik X'));
      expect(text, contains('[WOK-ENM-32]'));
      expect(text, contains('4 Dus (48 Pcs)'));
      expect(text, contains('Total: Rp'));
    });
  });

  test('opnameRef berformat SO-YYYY-MM-XXXX', () {
    expect(opnameRef(DateTime(2026, 5, 9), 12), 'SO-2026-05-0012');
  });

  test('ItemModel.isLowStock & packBreakdown', () {
    final i = _item(stock: 30, min: 24);
    expect(i.isLowStock, isFalse);
    expect(i.packBreakdown, '2 Dus + 6 Pcs');
    expect(_item(stock: 24).isLowStock, isTrue);
  });
}

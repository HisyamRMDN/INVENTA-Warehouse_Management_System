import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warehouse_project/models/wms_models.dart';

void main() {
  group('Audit Trail & Stock Opname Model Tests', () {
    test('StockTransactionModel mem-parsing operator_name dengan benar', () {
      final json = {
        'id': 'tx-001',
        'item_id': 'item-001',
        'type': 'OUT',
        'quantity': 5,
        'transaction_date': '2026-11-30T07:43:00.000Z',
        'channel': 'shopee',
        'ref_no': 'SHP-12345',
        'notes': 'Penjualan harian',
        'operator_name': '  Hisyam Arasy Ramadan  ',
        'items': {
          'name': 'Alat Peras Jeruk Stainless',
          'sku': 'DPR-022',
          'unit': 'pcs',
        },
      };

      final tx = StockTransactionModel.fromJson(json);

      expect(tx.itemSku, 'DPR-022');
      expect(tx.quantity, 5);
      expect(tx.operatorName, 'Hisyam Arasy Ramadan');
    });

    test('Perhitungan selisih Stock Opname mendukung selisih 0 (sesuai sistem)',
        () {
      const systemStock = 34;
      const physicalCount = 34;
      const diff = physicalCount - systemStock;

      const defaultNote = diff == 0
          ? 'Opname fisik: Sesuai ($systemStock pcs)'
          : 'Opname fisik: $systemStock -> $physicalCount pcs';

      expect(diff, 0);
      expect(defaultNote, 'Opname fisik: Sesuai (34 pcs)');
    });
  });

  group('Floating Dock Navigation UI Test', () {
    testWidgets('Render 4 tab navigasi dan tombol tengah (+)', (tester) async {
      int activeTab = 0;
      bool fabPressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Center(child: Text('Tab aktif: $activeTab')),
                bottomNavigationBar: SizedBox(
                  height: 74,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => activeTab = 0),
                              child: const Text('Beranda'),
                            ),
                          ),
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => activeTab = 1),
                              child: const Text('Katalog'),
                            ),
                          ),
                          const SizedBox(width: 62),
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => activeTab = 2),
                              child: const Text('Opname'),
                            ),
                          ),
                          Expanded(
                            child: TextButton(
                              onPressed: () => setState(() => activeTab = 3),
                              child: const Text('Restock'),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        top: 0,
                        child: FloatingActionButton(
                          onPressed: () => fabPressed = true,
                          child: const Icon(Icons.add_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Katalog'), findsOneWidget);
      expect(find.text('Opname'), findsOneWidget);
      expect(find.text('Restock'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);

      await tester.tap(find.text('Opname'));
      await tester.pumpAndSettle();
      expect(find.text('Tab aktif: 2'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      expect(fabPressed, isTrue);
    });
  });
}

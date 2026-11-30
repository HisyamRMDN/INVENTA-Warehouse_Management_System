import 'dart:math' as math;

import 'package:warehouse_project/core/format.dart';
import 'package:warehouse_project/models/wms_models.dart';

/// Hasil pemecahan pcs menjadi dus/lusin + sisa ecer.
class PackSplit {
  final int packs;
  final int pcs;
  const PackSplit(this.packs, this.pcs);
}

PackSplit splitPacks(int pcs, int packQty) {
  if (packQty <= 1) return PackSplit(0, pcs);
  return PackSplit(pcs ~/ packQty, pcs % packQty);
}

/// Contoh: (30, 12, 'Dus', 'Pcs') -> "2 Dus + 6 Pcs"
String packEquivalent(int pcs, int packQty, String packLabel, String unit) {
  final s = splitPacks(pcs.abs(), packQty);
  return '${s.packs} $packLabel + ${s.pcs} $unit';
}

enum StockStatus { critical, safe, abundant }

/// Kritis jika <= batas minimum, Melimpah jika >= 3x batas minimum.
StockStatus stockStatus(int current, int min) {
  if (current <= min) return StockStatus.critical;
  if (current >= min * 3) return StockStatus.abundant;
  return StockStatus.safe;
}

/// Rasio 0..1 stok terhadap target aman (3x batas minimum).
double stockRatio(int current, int min) {
  final target = min <= 0 ? 1 : min * 3;
  return (current / target).clamp(0.0, 1.0).toDouble();
}

/// Rekomendasi order (dalam pcs): isi sampai 2x batas minimum,
/// dibulatkan ke atas per kemasan dus/pack.
int restockSuggestion({
  required int current,
  required int min,
  required int packQty,
}) {
  final raw = math.min(9999, math.max(1, (min * 2) - current));
  if (packQty > 1) return (raw / packQty).ceil() * packQty;
  return raw;
}

/// Nomor bukti audit: SO-YYYY-MM-XXXX
String opnameRef(DateTime d, int seq) =>
    'SO-${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${seq.toString().padLeft(4, '0')}';

/// Rencana order untuk satu SKU.
class RestockPlan {
  final ItemModel item;
  final int orderQtyPcs;
  const RestockPlan({required this.item, required this.orderQtyPcs});

  num get subtotal => item.buyPrice * orderQtyPcs;

  String get qtyLabel => item.hasPack
      ? '${orderQtyPcs ~/ item.packQty} ${item.packLabel} ($orderQtyPcs ${item.unit})'
      : '$orderQtyPcs ${item.unit}';
}

RestockPlan planFor(ItemModel item) => RestockPlan(
      item: item,
      orderQtyPcs: restockSuggestion(
        current: item.currentStock,
        min: item.minStock,
        packQty: item.packQty,
      ),
    );

num totalEstimate(Iterable<RestockPlan> plans) =>
    plans.fold<num>(0, (sum, p) => sum + p.subtotal);

String buildWhatsAppOrder({
  required String supplier,
  required List<RestockPlan> plans,
}) {
  final buf = StringBuffer()..writeln('Halo $supplier, order restock Arasy39:');
  for (var i = 0; i < plans.length; i++) {
    final p = plans[i];
    buf.writeln('${i + 1}. [${p.item.sku}] ${p.item.name} — ${p.qtyLabel}');
  }
  final total = totalEstimate(plans);
  if (total > 0) buf.writeln('Total: ${formatRupiah(total)}');
  return buf.toString().trimRight();
}

/// Selisih opname: hitungan fisik dikurangi stok sistem (boleh 0 / negatif).
int opnameDiff(int systemStock, int physicalCount) =>
    physicalCount - systemStock;

/// Catatan default ledger untuk Stock Opname.
/// Selisih 0 dicatat sebagai "Sesuai" supaya tetap menjadi bukti audit.
String opnameDefaultNote(int systemStock, int physicalCount, String unit) {
  return opnameDiff(systemStock, physicalCount) == 0
      ? 'Opname fisik: Sesuai ($systemStock $unit)'
      : 'Opname fisik: $systemStock -> $physicalCount $unit';
}

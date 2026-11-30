import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:warehouse_project/core/data_helpers.dart';
import 'package:warehouse_project/core/format.dart';
import 'package:warehouse_project/core/stock_math.dart';
import 'package:warehouse_project/models/wms_models.dart';
import 'package:warehouse_project/widgets/barcode_label_sheet.dart';
import 'package:warehouse_project/widgets/wms_ui_components.dart';

/// Skema database belum punya tabel supplier; nilai ini dipakai sebagai default
/// untuk kartu ringkasan & format WhatsApp. Ganti sesuai supplier utama Anda.
const String kDefaultSupplier = 'Supplier Utama';
const int kDefaultLeadTimeDays = 2;

class RestockPage extends StatefulWidget {
  /// true = dipakai sebagai tab (tanpa Scaffold/AppBar sendiri).
  final bool embedded;
  final bool isAdmin;

  const RestockPage({
    super.key,
    this.embedded = false,
    this.isAdmin = false,
  });

  @override
  State<RestockPage> createState() => _RestockPageState();
}

class _RestockPageState extends State<RestockPage> {
  bool _isLoading = true;
  int _tab = 0; // 0 = Rekomendasi Restock, 1 = Cetak Label Barcode
  List<ItemModel> _all = [];
  List<RestockPlan> _plans = [];

  final TextEditingController _labelSearchCtrl = TextEditingController();
  String _labelQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _labelSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final all = await fetchAllActiveItems();
      final low = all.where((i) => i.isLowStock).toList()
        ..sort((a, b) => a.currentStock.compareTo(b.currentStock));
      if (!mounted) return;
      setState(() {
        _all = all;
        _plans = low.map(planFor).toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat daftar restock: $e')),
      );
    }
  }

  void _updateOrderQty(int index, int delta) {
    final cur = _plans[index];
    final step = cur.item.hasPack ? cur.item.packQty : 1;
    final next = cur.orderQtyPcs + delta * step;
    if (next < step) return;
    setState(() {
      _plans[index] = RestockPlan(item: cur.item, orderQtyPcs: next);
    });
  }

  String get _waText =>
      buildWhatsAppOrder(supplier: kDefaultSupplier, plans: _plans);

  Future<void> _copyWhatsApp() async {
    if (_plans.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _waText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Daftar order disalin! Siap ditempel ke WhatsApp'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TabPill(
                    icon: Icons.local_shipping_outlined,
                    label: 'Rekomendasi Restock',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                ),
                Expanded(
                  child: _TabPill(
                    icon: Icons.qr_code_2_rounded,
                    label: 'Cetak Label Barcode',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : (_tab == 0 ? _buildRecommendation() : _buildLabelTab()),
        ),
      ],
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F6FA),
        title: const Text('Restock & Cetak Label'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: body,
    );
  }

  // ───────────── Tab 1: Rekomendasi Restock ─────────────

  Widget _buildRecommendation() {
    final total = totalEstimate(_plans);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
        children: [
          // Ringkasan Pembelian
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _card(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RINGKASAN PEMBELIAN',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryBox(
                        label: 'Item Kritis',
                        value: '${_plans.length} SKU',
                        caption: 'Perlu dipesan segera',
                        valueColor: const Color(0xFFDC2626),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryBox(
                        label: 'Total Estimasi',
                        value: !widget.isAdmin
                            ? 'Akses Admin'
                            : (total > 0 ? formatRupiah(total) : '—'),
                        caption: !widget.isAdmin
                            ? 'Khusus peran Admin'
                            : (total > 0
                                ? 'Berdasarkan harga modal'
                                : 'Harga beli belum diisi'),
                        valueColor: const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.factory_outlined,
                          size: 17, color: Color(0xFF475569)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'SUPPLIER UTAMA\n$kDefaultSupplier',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Lead Time: $kDefaultLeadTimeDays Hari',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Pintasan cetak barcode termal
          InkWell(
            onTap: () => setState(() => _tab = 1),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: _card(16),
              child: const Row(
                children: [
                  Icon(Icons.print_outlined, color: Color(0xFF1D4ED8)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cetak Barcode Termal',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Stiker 50×30 mm • Xprinter XP-420B',
                          style: TextStyle(
                              fontSize: 11.5, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Cetak',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded,
                      size: 16, color: Color(0xFF1D4ED8)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          WmsSectionHeader(
            title: 'Daftar Rekomendasi SKU',
            trailing: Text(
              '${_plans.length} Barang Pokok',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ),
          const SizedBox(height: 8),

          if (_plans.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: _card(16),
              child: const Column(
                children: [
                  Icon(Icons.check_circle_outline_rounded,
                      size: 44, color: Color(0xFF059669)),
                  SizedBox(height: 8),
                  Text(
                    'Semua stok barang dalam kondisi aman!',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            )
          else
            ...List.generate(_plans.length, (i) => _planCard(i)),

          if (_plans.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: _card(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.chat_outlined,
                          size: 16, color: Color(0xFF059669)),
                      SizedBox(width: 6),
                      Text(
                        'FORMAT WHATSAPP SUPPLIER',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Color(0xFF475569),
                        ),
                      ),
                      Spacer(),
                      Text(
                        '1 Klik Salin',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF059669),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      _waText,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        height: 1.45,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _copyWhatsApp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4ED8),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.content_copy_rounded, size: 18),
                      label: const Text(
                        'Salin Format Order WhatsApp',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _planCard(int index) {
    final plan = _plans[index];
    final item = plan.item;
    final subtotal = plan.subtotal;
    final status = stockStatus(item.currentStock, item.minStock);
    final barColor = item.currentStock <= 0 || status == StockStatus.critical
        ? const Color(0xFFDC2626)
        : const Color(0xFFD97706);
    final hasRack = item.rackLocation != null && item.rackLocation!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _card(16),
      child: Column(
        children: [
          Row(
            children: [
              CategoryAvatar(
                categoryName: item.categoryName,
                skuPrefix: item.sku.split('-').first,
                imageUrl: item.imageUrl,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.sku}${hasRack ? '  •  Bin ${item.rackLocation}' : ''}',
                      style: const TextStyle(
                          fontSize: 11, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status == StockStatus.critical ? 'Kritis' : 'Menipis',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sisa ${item.currentStock} ${item.unit.toLowerCase()}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
              ),
              Text(
                'Min. ${item.minStock} ${item.unit.toLowerCase()}',
                style:
                    const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: stockRatio(item.currentStock, item.minStock),
              minHeight: 5,
              backgroundColor: const Color(0xFFF1F5F9),
              color: barColor,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rekomendasi: ${plan.qtyLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    if (widget.isAdmin && subtotal > 0)
                      Text(
                        formatRupiah(subtotal),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => _updateOrderQty(index, -1),
                      icon: const Icon(Icons.remove_rounded, size: 16),
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                    ),
                    Text(
                      '${plan.orderQtyPcs}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _updateOrderQty(index, 1),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────── Tab 2: Cetak Label Barcode ─────────────

  Widget _buildLabelTab() {
    final q = _labelQuery.trim().toLowerCase();
    final list = q.isEmpty
        ? _all
        : _all
            .where((i) =>
                i.name.toLowerCase().contains(q) ||
                i.sku.toLowerCase().contains(q) ||
                (i.rackLocation ?? '').toLowerCase().contains(q))
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: WmsSearchBar(
            controller: _labelSearchCtrl,
            hasText: _labelQuery.isNotEmpty,
            hintText: 'Cari SKU / nama / rak untuk cetak label...',
            onChanged: (v) => setState(() => _labelQuery = v),
            onClear: () {
              _labelSearchCtrl.clear();
              setState(() => _labelQuery = '');
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
          child: Row(
            children: [
              const Icon(Icons.print_outlined,
                  size: 14, color: Color(0xFF64748B)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Stiker 50×30 mm atau grid 4×6 inci • Xprinter XP-420B • '
                  '${list.length} SKU',
                  style:
                      const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(
                  child: Text('Tidak ada barang yang cocok.',
                      style: TextStyle(color: Color(0xFF64748B))),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 104),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final it = list[i];
                    final hasRack =
                        it.rackLocation != null && it.rackLocation!.isNotEmpty;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: _card(14),
                      child: Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                            onTap: () => BarcodeLabelSheet.show(context, it),
                            leading: CategoryAvatar(
                              categoryName: it.categoryName,
                              skuPrefix: it.sku.split('-').first,
                              imageUrl: it.imageUrl,
                            ),
                            title: Text(
                              it.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            subtitle: Text(
                              '${it.sku}${hasRack ? '  •  RAK ${it.rackLocation}' : ''}',
                              style: const TextStyle(
                                  fontSize: 11.5, color: Color(0xFF64748B)),
                            ),
                            trailing: const Icon(Icons.qr_code_2_rounded,
                                color: Color(0xFF1D4ED8)),
                          )),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

BoxDecoration _card(double r) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    );

class _SummaryBox extends StatelessWidget {
  final String label;
  final String value;
  final String caption;
  final Color valueColor;

  const _SummaryBox({
    required this.label,
    required this.value,
    required this.caption,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : const Color(0xFF64748B);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1D4ED8) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

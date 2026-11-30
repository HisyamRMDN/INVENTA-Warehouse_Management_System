import 'package:flutter/material.dart';
import 'package:warehouse_project/Pages/history_page.dart';
import 'package:warehouse_project/core/data_helpers.dart';
import 'package:warehouse_project/core/format.dart';
import 'package:warehouse_project/core/stock_math.dart';
import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/models/wms_models.dart';
import 'package:warehouse_project/widgets/barcode_scanner_sheet.dart';
import 'package:warehouse_project/widgets/wms_ui_components.dart';

class HomePage extends StatefulWidget {
  final bool isAdmin;

  /// Dipanggil dengan 'IN' | 'OUT' | 'ADJUSTMENT' untuk membuka layar Opname/Mutasi.
  final ValueChanged<String>? onOpenForm;
  final ValueChanged<int>? onNavigateTab;
  final VoidCallback? onOpenCategories;

  /// Dipanggil saat pengguna memindai/mengetik SKU dari bilah pencarian Beranda.
  final ValueChanged<String>? onSearchSku;

  const HomePage({
    super.key,
    this.isAdmin = false,
    this.onOpenForm,
    this.onNavigateTab,
    this.onOpenCategories,
    this.onSearchSku,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _isLoading = true;
  String? _errorMessage;

  int _totalSku = 0;
  int _totalStockUnits = 0;
  int _lowStockCount = 0;
  double _stockCost = 0;
  double _totalRevenue30d = 0;
  int _outTxToday = 0;
  int _outUnitsToday = 0;
  List<ItemModel> _urgentItems = [];
  List<StockTransactionModel> _recentTransactions = [];

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final now = DateTime.now();
      final startOfDay =
          DateTime(now.year, now.month, now.day).toUtc().toIso8601String();

      final results = await Future.wait<dynamic>([
        fetchAllActiveItems(),
        supabase
            .from('stock_transactions')
            .select('*, items(name, sku, unit, pack_label)')
            .order('transaction_date', ascending: false)
            .limit(10),
        supabase
            .from('stock_transactions')
            .select('quantity')
            .eq('type', 'OUT')
            .gte('transaction_date', startOfDay),
      ]);

      final items = results[0] as List<ItemModel>;
      int totalUnits = 0;
      double totalCost = 0;
      final low = <ItemModel>[];
      for (final it in items) {
        totalUnits += it.currentStock;
        totalCost += it.buyPrice.toDouble() * it.currentStock;
        if (it.isLowStock) low.add(it);
      }
      low.sort((a, b) => stockRatio(a.currentStock, a.minStock)
          .compareTo(stockRatio(b.currentStock, b.minStock)));

      final outRows = results[2] as List<dynamic>;
      int outUnits = 0;
      for (final r in outRows) {
        outUnits += (r['quantity'] as num?)?.toInt() ?? 0;
      }

      double rev30 = 0;
      if (widget.isAdmin) {
        try {
          final since = DateTime.now()
              .subtract(const Duration(days: 30))
              .toIso8601String()
              .substring(0, 10);
          final salesRes = await supabase
              .from('sales_by_channel')
              .select()
              .gte('day', since);
          for (final row in salesRes as List<dynamic>) {
            rev30 += ((row['revenue'] as num?)?.toDouble() ?? 0);
          }
        } catch (_) {}
      }

      final transactions = (results[1] as List<dynamic>)
          .map((e) => StockTransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        _totalSku = items.length;
        _totalStockUnits = totalUnits;
        _lowStockCount = low.length;
        _stockCost = totalCost;
        _totalRevenue30d = rev30;
        _outTxToday = outRows.length;
        _outUnitsToday = outUnits;
        _urgentItems = low.take(5).toList();
        _recentTransactions = transactions;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat data dashboard: $e';
        _isLoading = false;
      });
    }
  }

  String _formatRibuan(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute WIB';
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'IN':
        return 'Masuk';
      case 'OUT':
        return 'Keluar';
      default:
        return 'Opname';
    }
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadDashboardData,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDashboardData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 104),
        children: [
          // Pencarian cepat + tombol Pindai
          _SearchLaunchBar(
            onSearch: () => widget.onSearchSku?.call(''),
            onScan: () async {
              final code = await BarcodeScannerSheet.scan(context);
              if (code != null) widget.onSearchSku?.call(code);
            },
          ),
          const SizedBox(height: 14),

          // 1. Hero Card Valuasi Inventaris
          _HeroCard(
            title:
                widget.isAdmin ? 'Total Nilai Inventaris' : 'Total Stok Fisik',
            value: widget.isAdmin
                ? formatRupiah(_stockCost)
                : '${_formatRibuan(_totalStockUnits)} unit',
            caption: widget.isAdmin
                ? 'Valuasi stok berjalan • ${_formatRibuan(_totalStockUnits)} unit'
                : 'Jumlah seluruh unit di gudang',
          ),
          const SizedBox(height: 12),

          // 2. KPI: Total SKU Aktif + Stok Kritis
          IntrinsicHeight(
              child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _KpiCard(
                  onTap: () => widget.onNavigateTab?.call(1),
                  icon: Icons.inventory_2_outlined,
                  iconColor: const Color(0xFF1D4ED8),
                  label: 'Total SKU Aktif',
                  value: _formatRibuan(_totalSku),
                  suffix: 'item',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiCard(
                  onTap: () => widget.onNavigateTab?.call(3),
                  icon: Icons.warning_amber_rounded,
                  iconColor: const Color(0xFFDC2626),
                  label: 'Stok Kritis / Habis',
                  value: '$_lowStockCount',
                  suffix: 'SKU Segera',
                  valueColor: const Color(0xFFDC2626),
                  background: const Color(0xFFFEF2F2),
                  borderColor: const Color(0xFFFECACA),
                  badge: 'PENTING',
                ),
              ),
            ],
          )),

          if (widget.isAdmin && _totalRevenue30d > 0) ...[
            const SizedBox(height: 10),
            WmsStatCard(
              title: 'Omzet 30 Hari',
              value: formatRupiah(_totalRevenue30d),
              icon: Icons.trending_up_rounded,
              accentColor: const Color(0xFF059669),
            ),
          ],

          const SizedBox(height: 12),

          // 3. Strip Mutasi Keluar Hari Ini
          InkWell(
            onTap: _openHistory,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: _cardDeco(16),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.local_shipping_outlined,
                        size: 20, color: Color(0xFFD97706)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$_outTxToday transaksi keluar hari ini',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          '${_formatRibuan(_outUnitsToday)} unit • Mutasi Keluar Hari Ini',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'Lihat',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 4. Aksi Cepat (3 tombol)
          WmsSectionHeader(
            title: 'Aksi Cepat',
            trailing: TextButton.icon(
              onPressed: widget.onOpenCategories,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF1D4ED8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              icon: const Icon(Icons.category_outlined, size: 17),
              label: const Text(
                'Kategori',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _QuickActionCard(
                  title: 'Scan Resi Keluar',
                  icon: Icons.qr_code_scanner_rounded,
                  iconColor: const Color(0xFF1D4ED8),
                  onTap: () => widget.onOpenForm?.call('OUT'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickActionCard(
                  title: 'Barang Masuk',
                  icon: Icons.south_west_rounded,
                  iconColor: const Color(0xFF059669),
                  onTap: () => widget.onOpenForm?.call('IN'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickActionCard(
                  title: 'Stock Opname',
                  icon: Icons.fact_check_outlined,
                  iconColor: const Color(0xFFD97706),
                  onTap: () => widget.onOpenForm?.call('ADJUSTMENT'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // 5. Perlu Restock Cepat
          WmsSectionHeader(
            title: 'Perlu Restock Cepat',
            subtitle: '$_lowStockCount kritis',
            trailing: TextButton(
              onPressed: () => widget.onNavigateTab?.call(3),
              child: const Text(
                'Lihat Semua',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_urgentItems.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _cardDeco(18),
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded,
                      color: Color(0xFF059669)),
                  SizedBox(width: 10),
                  Text('Semua stok dalam kondisi aman.',
                      style: TextStyle(color: Color(0xFF64748B))),
                ],
              ),
            )
          else
            Container(
              decoration: _cardDeco(18),
              child: Column(
                children: List.generate(_urgentItems.length, (i) {
                  final it = _urgentItems[i];
                  final hasRack =
                      it.rackLocation != null && it.rackLocation!.isNotEmpty;
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            CategoryAvatar(
                              categoryName: it.categoryName,
                              skuPrefix: it.sku.split('-').first,
                              imageUrl: it.imageUrl,
                              size: 42,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    it.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${it.sku}${hasRack ? '  •  RAK-${it.rackLocation}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: stockRatio(
                                          it.currentStock, it.minStock),
                                      minHeight: 4,
                                      backgroundColor: const Color(0xFFF1F5F9),
                                      color: const Color(0xFFDC2626),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Sisa ${it.currentStock} ${it.unit.toLowerCase()}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < _urgentItems.length - 1)
                        const Divider(
                          height: 1,
                          indent: 14,
                          endIndent: 14,
                          color: Color(0xFFF1F5F9),
                        ),
                    ],
                  );
                }),
              ),
            ),

          const SizedBox(height: 20),

          // 6. Aktivitas Terkini
          WmsSectionHeader(
            title: 'Aktivitas Terkini',
            trailing: TextButton(
              onPressed: _openHistory,
              child: const Text(
                'Lihat Semua',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_recentTransactions.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: _cardDeco(18),
              child: const Column(
                children: [
                  Icon(Icons.receipt_long_outlined,
                      size: 36, color: Color(0xFF94A3B8)),
                  SizedBox(height: 8),
                  Text('Belum ada aktivitas mutasi stok.',
                      style: TextStyle(color: Color(0xFF64748B))),
                ],
              ),
            )
          else
            Container(
              decoration: _cardDeco(18),
              child: Column(
                children: List.generate(_recentTransactions.length, (index) {
                  final tx = _recentTransactions[index];
                  final delta = tx.type == 'OUT' ? -tx.quantity : tx.quantity;
                  final isInbound = delta > 0;
                  final Color deltaColor = isInbound
                      ? const Color(0xFF059669)
                      : tx.type == 'ADJUSTMENT'
                          ? const Color(0xFFDC2626)
                          : const Color(0xFFD97706);

                  return Column(
                    children: [
                      Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 4),
                            title: Text(
                              tx.itemName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '${_typeLabel(tx.type)} • ${_formatTime(tx.transactionDate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ),
                            trailing: Text(
                              '${isInbound ? '+' : '-'}${delta.abs()} ${tx.itemUnit.toLowerCase()}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: deltaColor,
                              ),
                            ),
                          )),
                      if (index < _recentTransactions.length - 1)
                        const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: Color(0xFFF1F5F9),
                        ),
                    ],
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDeco(double radius) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    );

class _SearchLaunchBar extends StatelessWidget {
  final VoidCallback onSearch;
  final VoidCallback onScan;
  const _SearchLaunchBar({required this.onSearch, required this.onScan});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onSearch,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: _cardDeco(14),
        child: Row(
          children: [
            const Icon(Icons.search_rounded,
                size: 20, color: Color(0xFF64748B)),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Cari SKU, nama produk, atau rak...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
              ),
            ),
            GestureDetector(
                onTap: onScan,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D4ED8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.qr_code_scanner_rounded,
                          size: 16, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'Pindai',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final String title;
  final String value;
  final String caption;

  const _HeroCard({
    required this.title,
    required this.value,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D4ED8).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 16, color: Colors.white70),
                    SizedBox(width: 4),
                    Text(
                      'Perkiraan',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String suffix;
  final Color valueColor;
  final Color background;
  final Color borderColor;
  final String? badge;

  const _KpiCard({
    required this.onTap,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.suffix,
    this.valueColor = const Color(0xFF0F172A),
    this.background = Colors.white,
    this.borderColor = const Color(0xFFE2E8F0),
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, size: 20, color: iconColor),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFDC2626),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: valueColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      suffix,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback? onTap;

  const _QuickActionCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              Icon(icon, color: iconColor, size: 22),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

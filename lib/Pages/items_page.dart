import 'dart:async';
import 'package:flutter/material.dart';
import 'package:warehouse_project/core/data_helpers.dart';
import 'package:warehouse_project/core/stock_math.dart';
import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/models/wms_models.dart';
import 'package:warehouse_project/widgets/barcode_label_sheet.dart';
import 'package:warehouse_project/widgets/barcode_scanner_sheet.dart';
import 'package:warehouse_project/widgets/csv_import_dialog.dart';
import 'package:warehouse_project/widgets/item_detail_sheet.dart';
import 'package:warehouse_project/widgets/item_form_dialog.dart';
import 'package:warehouse_project/widgets/wms_ui_components.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _SortMode {
  rack('Lokasi Rak'),
  name('Nama'),
  stock('Stok Terendah');

  final String label;
  const _SortMode(this.label);
}

class ItemsPage extends StatefulWidget {
  final VoidCallback onDataChanged;
  final bool isAdmin;

  /// Isi kolom pencarian saat halaman dibuka (mis. hasil pindai dari Beranda).
  final String? initialSearch;

  const ItemsPage({
    super.key,
    required this.onDataChanged,
    this.isAdmin = false,
    this.initialSearch,
  });

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  static const int _pageSize = 50;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _debounce;

  List<ItemModel> _items = [];
  List<ItemModel> _allItems =
      []; // cache seluruh SKU aktif (untuk hitungan & filter stok menipis)
  List<CategoryModel> _categories = [];

  String _searchQuery = '';
  String? _selectedCategoryId;
  bool _onlyLowStock = false;
  _SortMode _sort = _SortMode.rack;

  int _totalCount = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    final init = widget.initialSearch?.trim() ?? '';
    if (init.isNotEmpty) {
      _searchCtrl.text = init;
      _searchQuery = init;
    }
    _scrollCtrl.addListener(_onScroll);
    _initLoad();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _isLoading || _isLoadingMore) return;
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 240) {
      _fetchItems(reset: false);
    }
  }

  Future<void> _initLoad() async {
    await Future.wait([
      _fetchCategories(),
      _refreshAllCache(),
      _fetchItems(reset: true),
    ]);
  }

  Future<void> _refreshAllCache() async {
    try {
      final all = await fetchAllActiveItems();
      if (!mounted) return;
      setState(() => _allItems = all);
    } catch (_) {}
  }

  Future<void> _fetchCategories() async {
    try {
      final catRes = await supabase
          .from('categories')
          .select()
          .order('name', ascending: true);

      if (!mounted) return;
      setState(() {
        _categories = (catRes as List<dynamic>)
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } catch (_) {}
  }

  String _escapeLike(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_')
        .replaceAll(',', ' ');
  }

  int _compare(ItemModel a, ItemModel b) {
    switch (_sort) {
      case _SortMode.rack:
        final ra = (a.rackLocation ?? '').isEmpty ? '~' : a.rackLocation!;
        final rb = (b.rackLocation ?? '').isEmpty ? '~' : b.rackLocation!;
        final c = ra.compareTo(rb);
        return c != 0 ? c : a.name.compareTo(b.name);
      case _SortMode.name:
        return a.name.compareTo(b.name);
      case _SortMode.stock:
        final c = a.currentStock.compareTo(b.currentStock);
        return c != 0 ? c : a.name.compareTo(b.name);
    }
  }

  Future<void> _fetchItems({required bool reset}) async {
    // Mode "Stok Menipis": perbandingan kolom tidak bisa di server,
    // jadi difilter dari cache seluruh SKU agar tidak terpotong per halaman.
    if (_onlyLowStock) {
      if (reset) {
        setState(() => _isLoading = true);
        await _refreshAllCache();
      }
      final q = _searchQuery.trim().toLowerCase();
      final list = _allItems.where((it) {
        if (!it.isLowStock) return false;
        if (_selectedCategoryId != null &&
            it.categoryId != _selectedCategoryId) {
          return false;
        }
        if (q.isNotEmpty &&
            !(it.name.toLowerCase().contains(q) ||
                it.sku.toLowerCase().contains(q))) {
          return false;
        }
        return true;
      }).toList()
        ..sort(_compare);
      if (!mounted) return;
      setState(() {
        _items = list;
        _totalCount = list.length;
        _hasMore = false;
        _isLoading = false;
        _isLoadingMore = false;
      });
      return;
    }

    if (reset) {
      setState(() {
        _isLoading = true;
        _hasMore = true;
      });
    } else {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final from = reset ? 0 : _items.length;
      final to = from + _pageSize - 1;

      var query = supabase
          .from('items')
          .select('*, categories(name)')
          .eq('is_active', true);

      if (_selectedCategoryId != null) {
        query = query.eq('category_id', _selectedCategoryId!);
      }

      final q = _searchQuery.trim();
      if (q.isNotEmpty) {
        final safe = _escapeLike(q);
        query = query.or('name.ilike.%$safe%,sku.ilike.%$safe%');
      }

      final ordered = switch (_sort) {
        _SortMode.rack => query
            .order('rack_location', ascending: true, nullsFirst: false)
            .order('name', ascending: true),
        _SortMode.name => query.order('name', ascending: true),
        _SortMode.stock => query
            .order('current_stock', ascending: true)
            .order('name', ascending: true),
      };

      final response = await ordered.range(from, to).count(CountOption.exact);

      final rawList = response.data as List<dynamic>;
      final fetched = rawList
          .map((e) => ItemModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() {
        if (reset) {
          _items = fetched;
        } else {
          _items.addAll(fetched);
        }
        _totalCount = response.count;
        _hasMore = rawList.length == _pageSize;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat barang: $e')),
      );
    }
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _searchQuery = val);
      _fetchItems(reset: true);
    });
  }

  void _setSearch(String text) {
    _searchCtrl.text = text;
    setState(() => _searchQuery = text);
    _fetchItems(reset: true);
  }

  void _openItemDetail(ItemModel item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Center(
        child: ItemDetailSheet(
          item: item,
          isAdmin: widget.isAdmin,
          onEditPressed: () => _openItemForm(item),
        ),
      ),
    );
  }

  void _openItemForm([ItemModel? item]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Center(
        child: ItemFormDialog(
          item: item,
          categories: _categories,
          defaultCategoryId: _selectedCategoryId,
          onSaved: () async {
            await _refreshAllCache();
            await _fetchItems(reset: true);
            widget.onDataChanged();
          },
        ),
      ),
    );
  }

  Future<void> _openCsvImport() async {
    List<ItemModel> allActiveForCheck =
        _allItems.isNotEmpty ? _allItems : _items;
    try {
      allActiveForCheck = await fetchAllActiveItems();
    } catch (_) {}

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => CsvImportDialog(
        existingItems: allActiveForCheck,
        existingCategories: _categories,
        onImportSuccess: () async {
          await _initLoad();
          widget.onDataChanged();
        },
      ),
    );
  }

  /// Dialog konversi satuan: pcs <-> dus/lusin untuk satu SKU.
  void _openConvert(ItemModel item) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final v = int.tryParse(ctrl.text.trim());
          final stockSplit = splitPacks(item.currentStock, item.packQty);
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text('Konversi ${item.sku}',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.hasPack
                      ? 'Rasio: 1 ${item.packLabel} = ${item.packQty} ${item.unit}'
                      : 'SKU ini tidak punya konversi kemasan (satuan ecer).',
                  style:
                      const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 8),
                Text(
                  'Stok sekarang: ${item.currentStock} ${item.unit}'
                  '${item.hasPack ? ' = ${stockSplit.packs} ${item.packLabel} + ${stockSplit.pcs} ${item.unit}' : ''}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                if (item.hasPack) ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setD(() {}),
                    decoration: InputDecoration(
                      labelText: 'Jumlah ${item.unit}',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (v != null)
                    Text(
                      '$v ${item.unit} = ${packEquivalent(v, item.packQty, item.packLabel, item.unit)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(ctrl.dispose);
  }

  int _lowCountFor(String? categoryId) => _allItems
      .where((i) =>
          i.isLowStock && (categoryId == null || i.categoryId == categoryId))
      .length;

  @override
  Widget build(BuildContext context) {
    final bool isAllSelected = _selectedCategoryId == null && !_onlyLowStock;
    final lowCount = _lowCountFor(null);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: WmsSearchBar(
            controller: _searchCtrl,
            hasText: _searchCtrl.text.isNotEmpty,
            hintText: 'Cari nama barang, SKU, atau rak...',
            onChanged: _onSearchChanged,
            onClear: () => _setSearch(''),
            onScanTap: () async {
              final scannedSku = await BarcodeScannerSheet.scan(context);
              if (scannedSku != null && mounted) _setSearch(scannedSku);
            },
          ),
        ),

        // Chip filter berpenghitung
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _FilterPill(
                label: 'Semua',
                count: _allItems.length,
                selected: isAllSelected,
                selectedBg: const Color(0xFF1D4ED8),
                selectedFg: Colors.white,
                onTap: () {
                  setState(() {
                    _selectedCategoryId = null;
                    _onlyLowStock = false;
                  });
                  _fetchItems(reset: true);
                },
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Stok Menipis',
                count: lowCount,
                icon: Icons.warning_amber_rounded,
                selected: _onlyLowStock,
                defaultBg: const Color(0xFFFEF3C7),
                defaultFg: const Color(0xFFB45309),
                selectedBg: const Color(0xFFD97706),
                selectedFg: Colors.white,
                onTap: () {
                  setState(() => _onlyLowStock = !_onlyLowStock);
                  _fetchItems(reset: true);
                },
              ),
              const SizedBox(width: 8),
              ..._categories.map((cat) {
                final active = _selectedCategoryId == cat.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterPill(
                    label: cat.name,
                    count:
                        _allItems.where((i) => i.categoryId == cat.id).length,
                    icon: WmsCategoryStyle.icon(cat.name),
                    selected: active,
                    selectedBg: const Color(0xFF1D4ED8),
                    selectedFg: Colors.white,
                    onTap: () {
                      setState(() {
                        _selectedCategoryId = active ? null : cat.id;
                      });
                      _fetchItems(reset: true);
                    },
                  ),
                );
              }),
            ],
          ),
        ),

        // Toolbar aksi: Urut | Impor CSV | + Tambah SKU
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              PopupMenuButton<_SortMode>(
                tooltip: 'Urutkan',
                initialValue: _sort,
                onSelected: (m) {
                  setState(() => _sort = m);
                  _fetchItems(reset: true);
                },
                itemBuilder: (_) => _SortMode.values
                    .map((m) => PopupMenuItem(value: m, child: Text(m.label)))
                    .toList(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort_rounded,
                        size: 17, color: Color(0xFF475569)),
                    const SizedBox(width: 4),
                    Text(
                      'Urut: ${_sort.label}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (widget.isAdmin) ...[
                OutlinedButton.icon(
                  onPressed: _openCsvImport,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1D4ED8),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('Impor CSV Shopee',
                      style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _openItemForm(),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4ED8),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label:
                      const Text('Tambah SKU', style: TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _onlyLowStock
                    ? '${_items.length} barang perlu restock'
                    : 'Menampilkan ${_items.length} dari $_totalCount SKU aktif',
                style:
                    const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              if (!isAllSelected || _searchQuery.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchCtrl.clear();
                    setState(() {
                      _searchQuery = '';
                      _selectedCategoryId = null;
                      _onlyLowStock = false;
                    });
                    _fetchItems(reset: true);
                  },
                  child: const Text(
                    'Reset',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? Center(
                      child: Text(
                        (!isAllSelected || _searchQuery.isNotEmpty)
                            ? 'Tidak ada barang yang cocok.'
                            : 'Belum ada master barang.',
                        style: const TextStyle(color: Color(0xFF64748B)),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        await _refreshAllCache();
                        await _fetchItems(reset: true);
                      },
                      child: ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                        itemCount: _items.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _items.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: _isLoadingMore
                                    ? const CircularProgressIndicator()
                                    : OutlinedButton(
                                        onPressed: () =>
                                            _fetchItems(reset: false),
                                        child: Text(
                                          'Muat Lebih Banyak (${_items.length}/$_totalCount)',
                                        ),
                                      ),
                              ),
                            );
                          }
                          final item = _items[index];
                          return _ItemCard(
                            item: item,
                            onTap: () => _openItemDetail(item),
                            onConvert: () => _openConvert(item),
                            onLedger: () => _openItemDetail(item),
                            onPrint: () =>
                                BarcodeLabelSheet.show(context, item),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  final ItemModel item;
  final VoidCallback onTap;
  final VoidCallback onConvert;
  final VoidCallback onLedger;
  final VoidCallback onPrint;

  const _ItemCard({
    required this.item,
    required this.onTap,
    required this.onConvert,
    required this.onLedger,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final status = stockStatus(item.currentStock, item.minStock);
    final ratio = stockRatio(item.currentStock, item.minStock);
    final hasRack = item.rackLocation != null && item.rackLocation!.isNotEmpty;

    final (Color color, String label, Color pillBg) = switch (status) {
      StockStatus.critical => (
          const Color(0xFFDC2626),
          'Kritis',
          const Color(0xFFFEE2E2)
        ),
      StockStatus.safe => (
          const Color(0xFF059669),
          'Aman',
          const Color(0xFFD1FAE5)
        ),
      StockStatus.abundant => (
          const Color(0xFF1D4ED8),
          'Melimpah',
          const Color(0xFFDBEAFE)
        ),
    };

    final barCaption = switch (status) {
      StockStatus.critical =>
        'Stok Rendah (Batas min. ${item.minStock} ${item.unit.toLowerCase()})',
      StockStatus.safe =>
        'Stok Aman (Batas min. ${item.minStock} ${item.unit.toLowerCase()})',
      StockStatus.abundant =>
        'Stok Melimpah (Target aman ${item.minStock * 3} ${item.unit.toLowerCase()})',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CategoryAvatar(
                        categoryName: item.categoryName,
                        skuPrefix: item.sku.split('-').first,
                        imageUrl: item.imageUrl,
                        size: 54,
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
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  item.sku,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                if (hasRack)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.location_on_outlined,
                                            size: 11, color: Color(0xFF1D4ED8)),
                                        const SizedBox(width: 2),
                                        Text(
                                          'RAK ${item.rackLocation}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF1D4ED8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            if (item.hasPack) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Konversi: ${packEquivalent(item.currentStock, item.packQty, item.packLabel, item.unit)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${item.currentStock} ${item.unit}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: pillBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          barCaption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                      Text(
                        '${(ratio * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 5,
                      backgroundColor: const Color(0xFFF1F5F9),
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Row(
            children: [
              _MiniAction(
                  icon: Icons.swap_horiz_rounded,
                  label: 'Konversi',
                  onTap: onConvert),
              _MiniAction(
                  icon: Icons.menu_book_outlined,
                  label: 'Buku Mutasi',
                  onTap: onLedger),
              _MiniAction(
                  icon: Icons.qr_code_2_rounded,
                  label: 'Cetak Barcode',
                  onTap: onPrint),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MiniAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: const Color(0xFF334155)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final int? count;
  final IconData? icon;
  final bool selected;
  final Color defaultBg;
  final Color defaultFg;
  final Color selectedBg;
  final Color selectedFg;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    this.count,
    this.icon,
    required this.selected,
    this.defaultBg = Colors.white,
    this.defaultFg = const Color(0xFF334155),
    required this.selectedBg,
    required this.selectedFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected ? selectedBg : defaultBg;
    final fg = selected ? selectedFg : defaultFg;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: selected || defaultBg != Colors.white
              ? null
              : Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.22)
                      : fg.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

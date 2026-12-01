import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:warehouse_project/core/format.dart';
import 'package:warehouse_project/core/stock_math.dart';
import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/models/wms_models.dart';
import 'package:warehouse_project/widgets/barcode_scanner_sheet.dart';
import 'package:warehouse_project/widgets/wms_ui_components.dart';
import 'package:warehouse_project/services/offline_queue_service.dart';
import 'package:warehouse_project/theme/app_tokens.dart';

class FormPage extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onSaved;
  final bool isAdmin;

  /// 'ADJUSTMENT' (Stock Opname Fisik) | 'IN' | 'OUT'
  final String initialType;

  const FormPage({
    super.key,
    this.embedded = false,
    this.isAdmin = false,
    this.onSaved,
    this.initialType = 'ADJUSTMENT',
  });

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  static const _inReasons = {
    'pembelian': 'Pembelian / restock',
    'retur': 'Retur dari pembeli',
    'lainnya': 'Lainnya',
  };
  static const _outReasons = {
    'penjualan': 'Penjualan',
    'rusak': 'Rusak',
    'pecah': 'Pecah',
    'hilang': 'Hilang',
    'lainnya': 'Lainnya',
  };
  static const _adjustReasons = {
    'lainnya': 'Hasil Stock Opname Fisik',
    'rusak': 'Barang Rusak / Penyok',
    'pecah': 'Barang Pecah',
    'hilang': 'Selisih / Hilang',
  };
  static const _channels = {
    'shopee': 'Shopee',
    'tokopedia': 'Tokopedia',
    'tiktokshop': 'TikTok Shop',
    'offline': 'Offline / langsung',
    'lainnya': 'Lainnya',
  };

  List<ItemModel> _items = [];
  ItemModel? _selectedItem;

  late String _transactionType; // 'IN' | 'OUT' | 'ADJUSTMENT'
  String _lastMutasiType = 'IN';
  String _inputUnit = 'pcs'; // 'pcs' | 'pack'
  String _reason = 'pembelian';
  String? _channel;

  final _qtyController = TextEditingController();
  final _priceController = TextEditingController();
  final _refController = TextEditingController();
  final _notesController = TextEditingController();

  bool _isLoadingItems = true;
  bool _isSubmitting = false;
  int _pendingOfflineCount = 0;
  bool _isSyncingOffline = false;
  final List<PendingStockTx> _batchQueue = [];

  bool get _isAdjust => _transactionType == 'ADJUSTMENT';
  bool get _isPack =>
      !_isAdjust && _inputUnit == 'pack' && (_selectedItem?.hasPack ?? false);
  int get _packQty => _isPack ? _selectedItem!.packQty : 1;

  Map<String, String> get _reasons {
    if (_transactionType == 'IN') return _inReasons;
    if (_transactionType == 'OUT') return _outReasons;
    return _adjustReasons;
  }

  bool get _isSale => _transactionType == 'OUT' && _reason == 'penjualan';

  @override
  void initState() {
    super.initState();
    _refreshOfflineCount();
    _loadBatchQueue();
    _transactionType = widget.initialType;
    if (_transactionType == 'IN' || _transactionType == 'OUT') {
      _lastMutasiType = _transactionType;
    }
    _applyTypeDefaults();
    _initData();
  }

  void _applyTypeDefaults() {
    if (_transactionType == 'IN') {
      _reason = 'pembelian';
    } else if (_transactionType == 'OUT') {
      _reason = 'penjualan';
      _channel = 'shopee';
    } else {
      _reason = 'lainnya';
      _inputUnit = 'pcs';
    }
  }

  Future<void> _initData() async {
    try {
      final res = await supabase
          .from('items')
          .select('*, categories(name)')
          .eq('is_active', true)
          .order('name', ascending: true)
          .limit(5000);

      final loaded = (res as List<dynamic>)
          .map((e) => ItemModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      final prevId = _selectedItem?.id;
      setState(() {
        _items = loaded;
        if (loaded.isNotEmpty) {
          _selectedItem = loaded.firstWhere(
            (i) => i.id == prevId,
            orElse: () => loaded.first,
          );
        }
        _isLoadingItems = false;
        if (_isAdjust) {
          _qtyController.text = (_selectedItem?.currentStock ?? 0).toString();
        }
        _applyDefaultPrice();
      });
      if (_isAdjust) _generateOpnameRef();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingItems = false);
    }
  }

  /// Nomor bukti audit otomatis: SO-YYYY-MM-XXXX (urut per bulan).
  Future<void> _generateOpnameRef() async {
    final now = DateTime.now();
    final prefix = 'SO-${now.year}-${now.month.toString().padLeft(2, '0')}-';
    int seq;
    try {
      final res = await supabase
          .from('stock_transactions')
          .select('id')
          .like('ref_no', '$prefix%')
          .count(CountOption.exact);
      seq = res.count + 1;
    } catch (_) {
      seq = now.millisecondsSinceEpoch % 10000;
    }
    if (!mounted || !_isAdjust) return;
    setState(() => _refController.text = opnameRef(now, seq));
  }

  void _applyDefaultPrice() {
    final item = _selectedItem;
    if (item == null || _isAdjust) {
      _priceController.clear();
      return;
    }
    final num price;
    if (_transactionType == 'OUT') {
      price = _isPack
          ? (item.sellPricePack ?? item.sellPrice * item.packQty)
          : item.sellPrice;
    } else {
      price = item.buyPrice * _packQty;
    }
    _priceController.text = price > 0 ? price.round().toString() : '';
  }

  void _onTypeChanged(String type) {
    setState(() {
      _transactionType = type;
      _qtyController.clear();
      if (type == 'IN' || type == 'OUT') {
        _lastMutasiType = type;
        _refController.clear();
      }
      _applyTypeDefaults();
      _channel = _isSale ? 'shopee' : null;
      if (_isAdjust) {
        _qtyController.text = (_selectedItem?.currentStock ?? 0).toString();
        _refController.clear();
      }
      _applyDefaultPrice();
    });
    if (type == 'ADJUSTMENT') _generateOpnameRef();
  }

  void _onReasonChanged(String reason) {
    setState(() {
      _reason = reason;
      _channel = _isSale ? (_channel ?? 'shopee') : null;
    });
  }

  void _onItemChanged(ItemModel item) {
    setState(() {
      _selectedItem = item;
      if (!item.hasPack) _inputUnit = 'pcs';
      if (_isAdjust) {
        _qtyController.text = item.currentStock.toString();
      }
      _applyDefaultPrice();
    });
  }

  void _onUnitChanged(String unit) {
    setState(() {
      _inputUnit = unit;
      _applyDefaultPrice();
    });
  }

  int _availableStockForOut(ItemModel item) {
    final reservedOut = _batchQueue
        .where((tx) => tx.itemId == item.id && tx.type == 'OUT')
        .fold<int>(0, (sum, tx) => sum + tx.quantity);
    return (item.currentStock - reservedOut).clamp(0, item.currentStock);
  }

  void _stepQty(int delta) {
    final current = int.tryParse(_qtyController.text.trim()) ?? 0;
    final maxVal = (_transactionType == 'OUT' && _selectedItem != null)
        ? (_availableStockForOut(_selectedItem!) ~/ _packQty)
        : 999999;
    final next = (current + delta).clamp(0, maxVal);
    setState(() => _qtyController.text = next.toString());
  }

  /// Scan kamera -> pilih SKU otomatis.
  Future<void> _scanToSelect() async {
    final code = await BarcodeScannerSheet.scan(
      context,
      title: 'Pindai Barcode Barang',
      subtitle: 'Scan barcode rak / dus untuk memilih SKU otomatis',
    );
    if (code == null || !mounted) return;
    final match = _items.where((i) => i.sku.toUpperCase() == code).toList();
    if (match.isEmpty) {
      _showError('SKU "$code" tidak ditemukan di katalog aktif');
      return;
    }
    _onItemChanged(match.first);
  }

  Future<void> _openItemPicker() async {
    final searchCtrl = TextEditingController();
    String query = '';

    final picked = await showModalBottomSheet<ItemModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? _items
              : _items
                  .where((it) =>
                      it.name.toLowerCase().contains(q) ||
                      it.sku.toLowerCase().contains(q))
                  .toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.5,
            maxChildSize: 0.92,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pilih Barang',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 10),
                      WmsSearchBar(
                        controller: searchCtrl,
                        hasText: query.isNotEmpty,
                        hintText: 'Ketik nama barang atau kode SKU...',
                        onChanged: (val) => setSheetState(() => query = val),
                        onClear: () => setSheetState(() {
                          searchCtrl.clear();
                          query = '';
                        }),
                        onScanTap: () async {
                          final scannedSku = await BarcodeScannerSheet.scan(
                            context,
                            title: 'Pindai Barang Mutasi',
                            subtitle:
                                'Scan barcode rak untuk memilih SKU otomatis',
                          );
                          if (scannedSku != null && context.mounted) {
                            setSheetState(() {
                              searchCtrl.text = scannedSku;
                              query = scannedSku;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Barang tidak ditemukan',
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final it = filtered[idx];
                            final selected = it.id == _selectedItem?.id;
                            return Material(
                              color: selected
                                  ? const Color(0xFFEFF6FF)
                                  : const Color(0xFFF8FAFC),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: selected
                                      ? const Color(0xFF1D4ED8)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                onTap: () => Navigator.pop(ctx, it),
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
                                  it.sku,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                trailing: StockBadge(item: it),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();

    if (picked != null) _onItemChanged(picked);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
    );
  }

  void _finishSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    if (widget.embedded) {
      _qtyController.clear();
      _refController.clear();
      _notesController.clear();
      _initData();
      widget.onSaved?.call();
    } else {
      Navigator.pop(context, true);
    }
  }

  Future<void> _loadBatchQueue() async {
    final saved = await OfflineQueueService.getBatch();
    if (mounted && saved.isNotEmpty) {
      setState(() => _batchQueue
        ..clear()
        ..addAll(saved));
    }
  }

  Future<void> _refreshOfflineCount() async {
    final cnt = await OfflineQueueService.count();
    if (mounted) setState(() => _pendingOfflineCount = cnt);
  }

  Future<void> _syncOfflineQueue() async {
    if (_isSyncingOffline) return;
    setState(() => _isSyncingOffline = true);
    try {
      final synced = await OfflineQueueService.syncAll((tx) async {
        await supabase.from('stock_transactions').insert({
          'item_id': tx.itemId,
          'type': tx.type,
          'input_unit': tx.inputUnit,
          'input_qty': tx.inputQty,
          'quantity': tx.quantity,
          'channel': tx.channel,
          'ref_no': tx.refNo,
          'notes': tx.notes,
          'created_by': supabase.auth.currentUser?.id,
        });
      });
      await OfflineQueueService.saveBatch(_batchQueue);
      await _refreshOfflineCount();
      if (!mounted) return;
      if (synced > 0) {
        _finishSuccess('$synced transaksi offline berhasil disinkronkan');
      } else {
        _showError('Gagal menyinkronkan: koneksi masih bermasalah');
      }
    } finally {
      if (mounted) setState(() => _isSyncingOffline = false);
    }
  }

  void _addToBatch() {
    final item = _selectedItem;
    if (item == null) return;
    final rawText = _qtyController.text.trim();
    final inputVal = int.tryParse(rawText);
    if (rawText.isEmpty || inputVal == null) {
      _showError(_isAdjust
          ? 'Masukkan jumlah stok fisik aktual'
          : 'Jumlah barang wajib diisi');
      return;
    }
    if (!_isAdjust && inputVal <= 0) {
      _showError('Jumlah barang harus lebih dari 0');
      return;
    }

    final qtyPcs = _isAdjust
        ? opnameDiff(item.currentStock, inputVal)
        : inputVal * _packQty;

    if (_transactionType == 'OUT') {
      final available = _availableStockForOut(item);
      if (qtyPcs > available) {
        _showError(
          'Stok tidak mencukupi! Sisa stok tersedia ${item.name}: $available ${item.unit}',
        );
        return;
      }
    }

    setState(() {
      _batchQueue.add(
        PendingStockTx(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          itemId: item.id,
          itemName: item.name,
          itemSku: item.sku,
          type: _transactionType,
          quantity: qtyPcs,
          inputUnit: _isAdjust ? 'pcs' : (_isPack ? 'pack' : 'pcs'),
          inputQty: _isAdjust ? qtyPcs : inputVal,
          channel: _isSale ? _channel : null,
          refNo: _refController.text.trim().isEmpty
              ? null
              : _refController.text.trim(),
          notes: _notesController.text.trim().isEmpty && _isAdjust
              ? opnameDefaultNote(item.currentStock, inputVal, item.unit)
              : _notesController.text.trim(),
          createdAt: DateTime.now(),
        ),
      );
      _qtyController.clear();
    });
    OfflineQueueService.saveBatch(_batchQueue);
  }

  Future<void> _submitBatch() async {
    if (_batchQueue.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    int saved = 0;
    try {
      for (final tx in List<PendingStockTx>.from(_batchQueue)) {
        try {
          await supabase.from('stock_transactions').insert({
            'item_id': tx.itemId,
            'type': tx.type,
            'input_unit': tx.inputUnit,
            'input_qty': tx.inputQty,
            'quantity': tx.quantity,
            'channel': tx.channel,
            'ref_no': tx.refNo,
            'notes': tx.notes,
            'created_by': supabase.auth.currentUser?.id,
          });
          saved++;
          _batchQueue.removeWhere((e) => e.id == tx.id);
        } catch (_) {
          await OfflineQueueService.enqueue(tx);
          _batchQueue.removeWhere((e) => e.id == tx.id);
        }
      }
      await OfflineQueueService.saveBatch(_batchQueue);
      await _refreshOfflineCount();
      if (!mounted) return;
      _finishSuccess(
        saved > 0
            ? '$saved item batch disimpan'
            : 'Batch disimpan ke antrean offline',
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitTransaction() async {
    final item = _selectedItem;
    if (item == null) return;

    final rawText = _qtyController.text.trim();
    if (rawText.isEmpty) {
      _showError(_isAdjust
          ? 'Masukkan jumlah stok fisik aktual'
          : 'Jumlah barang wajib diisi');
      return;
    }

    final inputVal = int.tryParse(rawText);
    if (inputVal == null) return;

    if (_isAdjust) {
      final diff = opnameDiff(item.currentStock, inputVal);
      final defaultNote =
          opnameDefaultNote(item.currentStock, inputVal, item.unit);

      setState(() => _isSubmitting = true);
      try {
        await supabase.from('stock_transactions').insert({
          'item_id': item.id,
          'type': 'ADJUSTMENT',
          'input_unit': 'pcs',
          'input_qty': diff,
          'quantity': diff,
          'reason': _reason,
          'ref_no': _refController.text.trim().isEmpty
              ? null
              : _refController.text.trim(),
          'notes': _notesController.text.trim().isEmpty
              ? defaultNote
              : 'Opname: ${_notesController.text.trim()}',
        });

        if (!mounted) return;
        _finishSuccess(
          diff == 0
              ? 'Hasil Stock Opname (Sesuai) dicatat ke ledger'
              : 'Hasil Stock Opname disimpan ke ledger',
        );
      } on PostgrestException catch (e) {
        if (!mounted) return;
        _showError('Ditolak server: ${e.message}');
      } catch (e) {
        await OfflineQueueService.enqueue(
          PendingStockTx(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            itemId: item.id,
            itemName: item.name,
            itemSku: item.sku,
            type: 'ADJUSTMENT',
            quantity: diff,
            inputUnit: 'pcs',
            inputQty: diff,
            refNo: _refController.text.trim().isEmpty
                ? null
                : _refController.text.trim(),
            notes: _notesController.text.trim().isEmpty
                ? defaultNote
                : 'Opname: ${_notesController.text.trim()}',
            createdAt: DateTime.now(),
          ),
        );
        if (!mounted) return;
        _finishSuccess('Koneksi terputus. Opname disimpan ke antrean offline.');
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
      return;
    }

    if (inputVal <= 0) {
      _showError('Jumlah barang harus lebih dari 0');
      return;
    }

    final qtyPcs = inputVal * _packQty;

    if (_transactionType == 'OUT') {
      final available = _availableStockForOut(item);
      if (qtyPcs > available) {
        _showError(
          'Stok tidak mencukupi! Sisa stok tersedia ${item.name}: $available ${item.unit}',
        );
        return;
      }
    }

    final enteredPrice = int.tryParse(_priceController.text.trim());
    final unitPricePerPcs =
        enteredPrice == null ? null : enteredPrice / _packQty;

    setState(() => _isSubmitting = true);

    try {
      await supabase.from('stock_transactions').insert({
        'item_id': item.id,
        'type': _transactionType,
        'input_unit': _isPack ? 'pack' : 'pcs',
        'input_qty': inputVal,
        'quantity': qtyPcs,
        'unit_price': unitPricePerPcs,
        'reason': _reason,
        'channel': _isSale ? _channel : null,
        'ref_no': _refController.text.trim().isEmpty
            ? null
            : _refController.text.trim(),
        'notes': _notesController.text.trim(),
        'created_by': supabase.auth.currentUser?.id,
      });

      if (!mounted) return;
      _finishSuccess(
        _transactionType == 'IN'
            ? 'Barang masuk dicatat'
            : 'Barang keluar dicatat',
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      _showError('Ditolak server: ${e.message}');
    } catch (e) {
      await OfflineQueueService.enqueue(
        PendingStockTx(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          itemId: item.id,
          itemName: item.name,
          itemSku: item.sku,
          type: _transactionType,
          quantity: qtyPcs,
          inputUnit: _isPack ? 'pack' : 'pcs',
          inputQty: inputVal,
          channel: _isSale ? _channel : null,
          refNo: _refController.text.trim().isEmpty
              ? null
              : _refController.text.trim(),
          notes: _notesController.text.trim(),
          createdAt: DateTime.now(),
        ),
      );
      if (!mounted) return;
      _finishSuccess('Koneksi terputus. Mutasi disimpan ke antrean offline.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _priceController.dispose();
    _refController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Color _deltaColor(int? d) {
    if (d == null || d == 0) return const Color(0xFF475569);
    return d > 0 ? const Color(0xFF059669) : const Color(0xFFDC2626);
  }

  BoxDecoration _cardDeco() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      );

  @override
  Widget build(BuildContext context) {
    final item = _selectedItem;
    final parsedInput = int.tryParse(_qtyController.text.trim());
    final qty = parsedInput ?? 0;
    final price = int.tryParse(_priceController.text.trim());
    final unitLabel =
        _isPack ? (item?.packLabel ?? 'lusin') : (item?.unit ?? 'pcs');

    final int? diff = (_isAdjust && item != null && parsedInput != null)
        ? parsedInput - item.currentStock
        : null;

    String? equivalent;
    if (item != null && item.hasPack && parsedInput != null) {
      final pcs = _isPack ? parsedInput * item.packQty : parsedInput;
      final s = splitPacks(pcs, item.packQty);
      equivalent =
          'Setara ${s.packs} ${item.packLabel} + ${s.pcs} ${item.unit} '
          '(1 ${item.packLabel} = ${item.packQty} ${item.unit})';
    }

    final canSubmit =
        !_isSubmitting && item != null && (_isAdjust ? diff != null : qty > 0);

    final String barLabel;
    final String barValue;
    Color barColor = const Color(0xFF0F172A);
    if (_isAdjust) {
      barLabel = 'Selisih opname';
      barValue = diff == null
          ? '—'
          : diff == 0
              ? 'Sesuai sistem'
              : '${diff > 0 ? '+' : ''}$diff ${item?.unit.toLowerCase() ?? ''}';
      barColor = _deltaColor(diff);
    } else if (price != null && qty > 0) {
      barLabel = 'Total nilai';
      barValue = formatRupiah(price * qty);
    } else {
      barLabel = 'Jumlah';
      barValue = '$qty $unitLabel';
    }

    final submitLabel = _transactionType == 'OUT'
        ? 'Simpan Keluar'
        : _isAdjust
            ? 'Simpan Opname'
            : 'Simpan Masuk';

    if (_isLoadingItems) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty || item == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Belum ada Master Barang terdaftar.',
              textAlign: TextAlign.center),
        ),
      );
    }

    final hasRack = item.rackLocation?.isNotEmpty == true;

    final content = Column(
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 104),
                children: [
                  if (_pendingOfflineCount > 0) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.warningBg,
                        borderRadius:
                            BorderRadius.circular(AppTokens.cardRadius),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 18,
                            color: AppTokens.warning,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '$_pendingOfflineCount transaksi menunggu sinkronisasi',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTokens.warning,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed:
                                _isSyncingOffline ? null : _syncOfflineQueue,
                            child: Text(
                              _isSyncingOffline
                                  ? 'Menyinkron...'
                                  : 'Sinkronkan',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_batchQueue.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: AppTokens.cardDecoration(
                        borderColor: AppTokens.primary.withValues(alpha: 0.35),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.playlist_add_check_rounded,
                                size: 18,
                                color: AppTokens.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Antrean Batch (${_batchQueue.length} item)',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTokens.textPrimary,
                                  ),
                                ),
                              ),
                              FilledButton(
                                onPressed: _isSubmitting ? null : _submitBatch,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTokens.primary,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                ),
                                child: const Text(
                                  'Simpan Semua',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ..._batchQueue.map((tx) {
                            final isOpname = tx.type == 'ADJUSTMENT';
                            final isInbound = tx.type == 'IN' ||
                                (isOpname && tx.quantity > 0);
                            final Color pillBg = isOpname
                                ? AppTokens.primaryBg
                                : isInbound
                                    ? AppTokens.positiveBg
                                    : AppTokens.warningBg;
                            final Color pillFg = isOpname
                                ? AppTokens.primary
                                : isInbound
                                    ? AppTokens.positive
                                    : AppTokens.warning;
                            final String typeLabel = isOpname
                                ? 'Opname'
                                : (tx.type == 'IN' ? 'Masuk' : 'Keluar');
                            final String qtyLabel = isOpname
                                ? (tx.quantity == 0
                                    ? 'Sesuai'
                                    : '${tx.quantity > 0 ? '+' : ''}${tx.quantity} pcs')
                                : '${tx.type == 'IN' ? '+' : '-'}${tx.quantity.abs()} pcs';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppTokens.surfaceMuted,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTokens.borderSubtle,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pillBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      typeLabel,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: pillFg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      tx.itemName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    qtyLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: pillFg,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () {
                                      setState(() {
                                        _batchQueue
                                            .removeWhere((e) => e.id == tx.id);
                                      });
                                      OfflineQueueService.saveBatch(
                                          _batchQueue);
                                    },
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: AppTokens.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ],
                  _SegmentBar(
                    labels: const ['Stock Opname', 'Mutasi In / Out'],
                    selectedIndex: _isAdjust ? 0 : 1,
                    onChanged: (i) =>
                        _onTypeChanged(i == 0 ? 'ADJUSTMENT' : _lastMutasiType),
                  ),
                  if (!_isAdjust) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _DirectionButton(
                            label: 'Barang Keluar',
                            icon: Icons.north_east_rounded,
                            color: const Color(0xFFD97706),
                            selected: _transactionType == 'OUT',
                            onTap: () => _onTypeChanged('OUT'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _DirectionButton(
                            label: 'Barang Masuk',
                            icon: Icons.south_west_rounded,
                            color: const Color(0xFF059669),
                            selected: _transactionType == 'IN',
                            onTap: () => _onTypeChanged('IN'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),

                  // 1. Barang + scan (satu kartu)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDeco(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'BARANG',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            const Spacer(),
                            if (_isAdjust && _refController.text.isNotEmpty)
                              _InfoChip(
                                icon: Icons.description_outlined,
                                text: _refController.text,
                                bg: const Color(0xFFF1F5F9),
                                fg: const Color(0xFF475569),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: _openItemPicker,
                                borderRadius: BorderRadius.circular(14),
                                child: Row(
                                  children: [
                                    CategoryAvatar(
                                      categoryName: item.categoryName,
                                      skuPrefix: item.sku.split('-').first,
                                      imageUrl: item.imageUrl,
                                      size: 60,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                              height: 1.25,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              _InfoChip(
                                                text: item.sku,
                                                bg: const Color(0xFFF1F5F9),
                                                fg: const Color(0xFF475569),
                                              ),
                                              if (hasRack)
                                                _InfoChip(
                                                  icon: Icons
                                                      .location_on_outlined,
                                                  text:
                                                      'RAK ${item.rackLocation}',
                                                  bg: const Color(0xFFEFF6FF),
                                                  fg: const Color(0xFF1D4ED8),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              children: [
                                IconButton.filled(
                                  tooltip: 'Scan barcode',
                                  onPressed: _scanToSelect,
                                  style: IconButton.styleFrom(
                                    backgroundColor: const Color(0xFF1D4ED8),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      size: 20),
                                ),
                                const SizedBox(height: 4),
                                IconButton.outlined(
                                  tooltip: 'Ganti barang',
                                  onPressed: _openItemPicker,
                                  icon: const Icon(Icons.search_rounded,
                                      size: 20),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. Hitung / jumlah
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDeco(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              _isAdjust
                                  ? 'HITUNG FISIK'
                                  : 'JUMLAH (${unitLabel.toUpperCase()})',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            const Spacer(),
                            if (_isAdjust)
                              TextButton.icon(
                                onPressed: () => setState(() => _qtyController
                                    .text = item.currentStock.toString()),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                ),
                                icon: const Icon(Icons.sync_rounded, size: 15),
                                label: const Text('Samakan dgn sistem',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _StepperButton(
                              icon: Icons.remove_rounded,
                              isPrimary: false,
                              onTap: () => _stepQty(-1),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _qtyController,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            _StepperButton(
                              icon: Icons.add_rounded,
                              isPrimary: true,
                              onTap: () => _stepQty(1),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final n in const [-10, -5, 5, 10]) ...[
                              _QuickStepChip(
                                label: n > 0 ? '+$n' : '$n',
                                onTap: () => _stepQty(n),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ],
                        ),
                        if (equivalent != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            equivalent,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                        ],
                        if (!_isAdjust && item.hasPack) ...[
                          const SizedBox(height: 12),
                          SegmentedButton<String>(
                            segments: [
                              ButtonSegment(
                                  value: 'pcs', label: Text(item.unit)),
                              ButtonSegment(
                                value: 'pack',
                                label: Text(
                                    '${item.packLabel} (isi ${item.packQty})'),
                              ),
                            ],
                            selected: {_inputUnit},
                            onSelectionChanged: (set) =>
                                _onUnitChanged(set.first),
                          ),
                        ],
                        if (_isAdjust) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 6),
                            decoration: BoxDecoration(
                              color: diff == null || diff == 0
                                  ? const Color(0xFFF8FAFC)
                                  : diff < 0
                                      ? const Color(0xFFFEF2F2)
                                      : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                children: [
                                  _StatCell(
                                    label: 'Sistem',
                                    value: '${item.currentStock} ${item.unit}',
                                  ),
                                  const VerticalDivider(
                                      width: 1, color: Color(0xFFE2E8F0)),
                                  _StatCell(
                                    label: 'Hitung',
                                    value: parsedInput == null
                                        ? '—'
                                        : '$parsedInput ${item.unit}',
                                  ),
                                  const VerticalDivider(
                                      width: 1, color: Color(0xFFE2E8F0)),
                                  _StatCell(
                                    label: 'Selisih',
                                    value: diff == null
                                        ? '—'
                                        : '${diff > 0 ? '+' : ''}$diff',
                                    color: _deltaColor(diff),
                                    bold: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (diff != null && diff < 0)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded,
                                      size: 15, color: Color(0xFFDC2626)),
                                  SizedBox(width: 6),
                                  Text(
                                    'Stok fisik kurang dari catatan sistem',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFFDC2626)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. Detail
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDeco(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isAdjust ? 'ALASAN SELISIH' : 'ALASAN',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _ChipChoices(
                          options: _reasons,
                          selected: _reason,
                          onSelected: _onReasonChanged,
                        ),
                        if (_isSale) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'CHANNEL PENJUALAN',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _ChipChoices(
                            options: _channels,
                            selected: _channel ?? 'shopee',
                            onSelected: (v) => setState(() => _channel = v),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (!_isAdjust) ...[
                          TextField(
                            controller: _priceController,
                            enabled:
                                _transactionType == 'OUT' || widget.isAdmin,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText:
                                  _transactionType == 'IN' && !widget.isAdmin
                                      ? 'Harga Modal (Akses Admin)'
                                      : 'Harga per $unitLabel (Rp)',
                              prefixIcon:
                                  const Icon(Icons.payments_outlined, size: 18),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _refController,
                            decoration: const InputDecoration(
                              labelText: 'No. Pesanan / Surat Jalan',
                              hintText: 'Contoh: 2611ABCD123',
                              prefixIcon:
                                  Icon(Icons.receipt_long_outlined, size: 18),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: _isAdjust
                                ? 'Catatan lapangan (opsional)'
                                : 'Catatan (opsional)',
                            hintText: _isAdjust
                                ? 'Contoh: 1 unit gagang retak saat pemindahan rak'
                                : 'Contoh: Restock Supplier',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Bar simpan menempel di bawah
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            barLabel,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          Text(
                            barValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: barColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.outlined(
                      tooltip: 'Tambah ke Batch',
                      onPressed: canSubmit ? _addToBatch : null,
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: canSubmit ? _submitTransaction : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1D4ED8),
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_rounded, size: 20),
                        label: Text(
                          submitLabel,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(title: const Text('Stock Opname & Mutasi')),
      body: content,
    );
  }
}

class _DirectionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _DirectionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : const Color(0xFFE2E8F0),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 17, color: selected ? color : const Color(0xFF64748B)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? color : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color bg;
  final Color fg;

  const _InfoChip({
    this.icon,
    required this.text,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style:
                TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

class _QuickStepChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _QuickStepChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool bold;

  const _StatCell({
    required this.label,
    required this.value,
    this.color = const Color(0xFF0F172A),
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: bold ? 18 : 15,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipChoices extends StatelessWidget {
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const _ChipChoices({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.entries.map((e) {
        final active = e.key == selected;
        return ChoiceChip(
          label: Text(e.value),
          selected: active,
          showCheckmark: false,
          onSelected: (_) => onSelected(e.key),
          selectedColor: const Color(0xFF1D4ED8),
          backgroundColor: const Color(0xFFF8FAFC),
          side: BorderSide(
            color: active ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0),
          ),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : const Color(0xFF334155),
          ),
        );
      }).toList(),
    );
  }
}

class _SegmentBar extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _SegmentBar({
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: _ModePill(
                label: labels[i],
                selected: selectedIndex == i,
                onTap: () => onChanged(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1D4ED8) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  final IconData icon;
  final bool isPrimary;
  final VoidCallback onTap;

  const _StepperButton({
    required this.icon,
    required this.isPrimary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isPrimary ? const Color(0xFF1D4ED8) : const Color(0xFFE2E8F0),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(
            icon,
            color: isPrimary ? Colors.white : const Color(0xFF0F172A),
            size: 24,
          ),
        ),
      ),
    );
  }
}

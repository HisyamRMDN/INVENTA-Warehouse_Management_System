import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:warehouse_project/Pages/category_page.dart';
import 'package:warehouse_project/Pages/form_page.dart';
import 'package:warehouse_project/Pages/home_page.dart';
import 'package:warehouse_project/Pages/items_page.dart';
import 'package:warehouse_project/Pages/login_page.dart';
import 'package:warehouse_project/Pages/restock_page.dart';
import 'package:warehouse_project/core/auth_role.dart';
import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/widgets/floating_dock.dart';
import 'package:warehouse_project/widgets/staff_management_sheet.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  // 0: Beranda, 1: Katalog, 2: Opname/Mutasi, 3: Restock
  int _selectedIndex = 0;
  int _refreshTick = 0;
  String _formType = 'ADJUSTMENT'; // 'ADJUSTMENT' | 'IN' | 'OUT'
  String _itemsSearch = '';
  UserRole _userRole = UserRole.operator;
  String _displayName = 'Staf Gudang';

  bool get _isAdmin => _userRole.isAdmin;

  Future<void> _loadRole() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) {
      await _forceLogout('Sesi berakhir, silakan login ulang');
      return;
    }
    try {
      final row = await supabase
          .from('profiles')
          .select('role, is_active, full_name, username')
          .eq('id', uid)
          .maybeSingle();
      if (!mounted) return;
      if (row == null) {
        await _forceLogout('Profil akun belum terdaftar di sistem');
        return;
      }
      final session = UserProfileSession.fromRow(uid, row);
      if (!session.isActive) {
        await _forceLogout('Akun dinonaktifkan oleh Admin');
        return;
      }
      setState(() {
        _userRole = session.role;
        _displayName = session.displayName;
      });
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRole());
  }

  Future<void> _forceLogout(String message) async {
    final messenger = ScaffoldMessenger.of(context);
    await _handleLogout();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Keluar dari Akun?'),
        content: const Text('Anda akan kembali ke layar login.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1D4ED8),
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok == true) await _handleLogout();
  }

  void _triggerRefresh() => setState(() => _refreshTick++);

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
  }

  /// Dipanggil dari Aksi Cepat Beranda: buka layar Opname/Mutasi dengan mode tertentu.
  void _openForm(String type) {
    setState(() {
      _formType = type;
      _selectedIndex = 2;
      _refreshTick++;
    });
  }

  /// Tombol tengah (+) pada Floating Dock: pilih cepat Mutasi Keluar, Masuk, atau Opname.
  void _openQuickActionSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Pencatatan Cepat',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pilih jenis mutasi stok yang ingin dicatat',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 14),
              _QuickSheetTile(
                icon: Icons.north_east_rounded,
                iconBg: const Color(0xFFFEF3C7),
                iconColor: const Color(0xFFD97706),
                title: 'Barang Keluar (OUT)',
                subtitle: 'Penjualan marketplace, barang rusak, atau hilang',
                onTap: () {
                  Navigator.pop(ctx);
                  _openForm('OUT');
                },
              ),
              const SizedBox(height: 8),
              _QuickSheetTile(
                icon: Icons.south_west_rounded,
                iconBg: const Color(0xFFECFDF5),
                iconColor: const Color(0xFF059669),
                title: 'Barang Masuk (IN)',
                subtitle: 'Restock pembelian supplier atau retur pembeli',
                onTap: () {
                  Navigator.pop(ctx);
                  _openForm('IN');
                },
              ),
              const SizedBox(height: 8),
              _QuickSheetTile(
                icon: Icons.fact_check_outlined,
                iconBg: const Color(0xFFEFF6FF),
                iconColor: const Color(0xFF1D4ED8),
                title: 'Stock Opname Fisik',
                subtitle: 'Hitung fisik rak dan verifikasi selisih stok',
                onTap: () {
                  Navigator.pop(ctx);
                  _openForm('ADJUSTMENT');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _searchSku(String sku) {
    setState(() {
      _itemsSearch = sku;
      _selectedIndex = 1;
      _refreshTick++;
    });
  }

  void _openCategoriesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF4F6FA),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CategoryPage(
            isAdmin: _isAdmin,
            onDataChanged: _triggerRefresh,
          ),
        ),
      ),
    );
  }

  Future<void> _handleLogout() async {
    await supabase.auth.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final headerTitles = [
      'Halo, $_displayName',
      'Katalog SKU & Stok',
      'Stock Opname & Mutasi',
      'Restock & Cetak Label',
    ];
    final headerSubtitles = [
      'Inventa • Gudang Utama',
      'Inventa • Katalog SKU Aktif',
      'Inventa • Pencatatan Stok',
      'Inventa • Kalkulasi Otomatis',
    ];

    final pages = [
      HomePage(
        key: ValueKey('home_${_selectedIndex}_$_refreshTick'),
        isAdmin: _isAdmin,
        onOpenForm: _openForm,
        onNavigateTab: _selectTab,
        onOpenCategories: _openCategoriesSheet,
        onSearchSku: _searchSku,
      ),
      ItemsPage(
        key: ValueKey('items_${_selectedIndex}_$_refreshTick'),
        onDataChanged: _triggerRefresh,
        isAdmin: _isAdmin,
        initialSearch: _itemsSearch,
      ),
      FormPage(
        key: ValueKey('form_${_selectedIndex}_${_formType}_$_refreshTick'),
        embedded: true,
        isAdmin: _isAdmin,
        initialType: _formType,
        onSaved: () {
          _triggerRefresh();
          _selectTab(0);
        },
      ),
      RestockPage(
        key: ValueKey('restock_${_selectedIndex}_$_refreshTick'),
        embedded: true,
        isAdmin: _isAdmin,
      ),
    ];

    return Container(
      color: const Color(0xFFE2E8F0),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F6FA),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 14, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D4ED8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.inventory_2_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Align(
                            key: ValueKey(_selectedIndex),
                            alignment: Alignment.centerLeft,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  headerTitles[_selectedIndex],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _isAdmin
                                            ? const Color(0xFFDBEAFE)
                                            : const Color(0xFFD1FAE5),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _userRole.label.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                          color: _isAdmin
                                              ? const Color(0xFF1D4ED8)
                                              : const Color(0xFF047857),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        headerSubtitles[_selectedIndex],
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Menu',
                        offset: const Offset(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        onSelected: (v) {
                          switch (v) {
                            case 'categories':
                              _openCategoriesSheet();
                            case 'staff':
                              StaffManagementSheet.show(context);
                            case 'refresh':
                              _triggerRefresh();
                            case 'logout':
                              _confirmLogout();
                          }
                        },
                        itemBuilder: (_) => [
                          if (_isAdmin) ...[
                            const PopupMenuItem(
                              value: 'categories',
                              child: _MenuRow(
                                  Icons.grid_view_rounded, 'Kategori Barang'),
                            ),
                            const PopupMenuItem(
                              value: 'staff',
                              child: _MenuRow(Icons.manage_accounts_outlined,
                                  'Kelola Staf'),
                            ),
                          ],
                          const PopupMenuItem(
                            value: 'refresh',
                            child:
                                _MenuRow(Icons.refresh_rounded, 'Muat Ulang'),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'logout',
                            child: _MenuRow(
                              Icons.logout_rounded,
                              'Keluar',
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Icon(Icons.more_horiz_rounded,
                              size: 20, color: Color(0xFF475569)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageTransitionSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder:
                        (child, primaryAnimation, secondaryAnimation) {
                      return FadeThroughTransition(
                        animation: primaryAnimation,
                        secondaryAnimation: secondaryAnimation,
                        fillColor: Colors.transparent,
                        child: child,
                      );
                    },
                    child: pages[_selectedIndex],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: FloatingDock(
            selectedIndex: _selectedIndex,
            onTabSelected: _selectTab,
            onQuickAdd: _openQuickActionSheet,
          ),
        ),
      ),
    );
  }
}

class _QuickSheetTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickSheetTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF94A3B8),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MenuRow(this.icon, this.label, {this.color = const Color(0xFF0F172A)});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:warehouse_project/Pages/category_page.dart';
import 'package:warehouse_project/Pages/form_page.dart';
import 'package:warehouse_project/Pages/home_page.dart';
import 'package:warehouse_project/Pages/items_page.dart';
import 'package:warehouse_project/Pages/login_page.dart';
import 'package:warehouse_project/Pages/restock_page.dart';
import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/core/auth_role.dart';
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
      'Arasy39 WMS • Gudang Utama',
      'Arasy39 WMS • Katalog SKU Aktif',
      'Arasy39 WMS • Pencatatan Stok',
      'Arasy39 WMS • Kalkulasi Otomatis',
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
        initialType: _formType,
        onSaved: () {
          _triggerRefresh();
          _selectTab(0);
        },
      ),
      RestockPage(
        key: ValueKey('restock_${_selectedIndex}_$_refreshTick'),
        embedded: true,
      ),
    ];

    return Scaffold(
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
                    child: const Text(
                      'A39',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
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
                          child: _MenuRow(
                              Icons.manage_accounts_outlined, 'Kelola Staf'),
                        ),
                      ],
                      const PopupMenuItem(
                        value: 'refresh',
                        child: _MenuRow(Icons.refresh_rounded, 'Muat Ulang'),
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  final offsetAnim = Tween<Offset>(
                    begin: const Offset(0.03, 0),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: offsetAnim, child: child),
                  );
                },
                child: pages[_selectedIndex],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: Container(
            height: 58,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutBack,
                  alignment: Alignment(-1 + 2 * _selectedIndex / 3, 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / 4,
                    heightFactor: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    _navItem(
                        Icons.home_outlined, Icons.home_rounded, 'Beranda', 0),
                    _navItem(Icons.inventory_2_outlined,
                        Icons.inventory_2_rounded, 'Katalog', 1),
                    _navItem(Icons.fact_check_outlined, Icons.fact_check,
                        'Opname', 2),
                    _navItem(Icons.local_shipping_outlined,
                        Icons.local_shipping, 'Restock', 3),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData outlined, IconData filled, String label, int i) {
    return Expanded(
      child: _AnimatedNavItem(
        outlinedIcon: outlined,
        filledIcon: filled,
        label: label,
        selected: _selectedIndex == i,
        onTap: () => _selectTab(i),
      ),
    );
  }
}

class _AnimatedNavItem extends StatelessWidget {
  final IconData outlinedIcon;
  final IconData filledIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AnimatedNavItem({
    required this.outlinedIcon,
    required this.filledIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF1D4ED8);
    const inactiveColor = Color(0xFF64748B);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1.0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: Icon(
                selected ? filledIcon : outlinedIcon,
                size: 20,
                color: selected ? activeColor : inactiveColor,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: activeColor,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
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
        Text(label,
            style: TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}

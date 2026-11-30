import 'package:flutter/material.dart';

/// Floating Dock navigasi utama: 4 tab + tombol aksi cepat (+) di tengah.
class FloatingDock extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onQuickAdd;

  const FloatingDock({
    super.key,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.onQuickAdd,
  });

  static const _tabs = [
    _DockTab(Icons.home_outlined, Icons.home_rounded, 'Beranda'),
    _DockTab(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Katalog'),
    _DockTab(Icons.fact_check_outlined, Icons.fact_check_rounded, 'Opname'),
    _DockTab(
        Icons.local_shipping_outlined, Icons.local_shipping_rounded, 'Restock'),
  ];

  Widget _item(int i) {
    final t = _tabs[i];
    return Expanded(
      child: _DockNavItem(
        key: ValueKey('dock_tab_$i'),
        outlinedIcon: t.outlined,
        filledIcon: t.filled,
        label: t.label,
        selected: selectedIndex == i,
        onTap: () => onTabSelected(i),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
        child: SizedBox(
          height: 74,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                height: 62,
                padding: const EdgeInsets.symmetric(horizontal: 6),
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
                child: Row(
                  children: [
                    _item(0),
                    _item(1),
                    const SizedBox(width: 62),
                    _item(2),
                    _item(3),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1D4ED8),
                    border: Border.all(color: Colors.white, width: 3.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1D4ED8).withValues(alpha: 0.32),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const ValueKey('dock_quick_add'),
                      onTap: onQuickAdd,
                      customBorder: const CircleBorder(),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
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

class _DockTab {
  final IconData outlined;
  final IconData filled;
  final String label;
  const _DockTab(this.outlined, this.filled, this.label);
}

class _DockNavItem extends StatelessWidget {
  final IconData outlinedIcon;
  final IconData filledIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DockNavItem({
    super.key,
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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: selected ? 1.08 : 1.0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            child: Icon(
              selected ? filledIcon : outlinedIcon,
              size: 21,
              color: selected ? activeColor : inactiveColor,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? activeColor : inactiveColor,
            ),
          ),
        ],
      ),
    );
  }
}

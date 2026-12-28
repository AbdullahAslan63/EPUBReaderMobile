import 'package:flutter/material.dart';

import 'siraze_band.dart';

/// Üç bölümlü gezinme: dar ekranda altta, geniş ekranda solda.
class AppNav extends StatelessWidget {
  const AppNav({
    super.key,
    required this.index,
    required this.onSelected,
    this.axis = Axis.horizontal,
  });

  final int index;
  final ValueChanged<int> onSelected;
  final Axis axis;

  static const _items = <(IconData, String)>[
    (Icons.shelves, 'Kitaplık'),
    (Icons.bookmarks_outlined, 'İşaretler'),
    (Icons.tune, 'Ayarlar'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final vertical = axis == Axis.vertical;
    final items = [
      for (var i = 0; i < _items.length; i++)
        _NavItem(
          icon: _items[i].$1,
          label: _items[i].$2,
          selected: i == index,
          vertical: vertical,
          onTap: () => onSelected(i),
        ),
    ];
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: vertical,
        right: !vertical,
        child: vertical
            ? SizedBox(
                width: 104,
                child: ListView(
                  padding: const EdgeInsets.only(top: 20),
                  children: items,
                ),
              )
            : Row(children: [for (final item in items) Expanded(child: item)]),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.vertical,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool vertical;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.4),
            style: Theme.of(
              context,
            ).textTheme.labelMedium!.copyWith(color: color),
          ),
        ],
      ),
    );
    const band = 4.0;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: vertical
            ? Stack(
                children: [
                  Center(child: content),
                  if (selected)
                    const Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      child: SirazeBand(axis: Axis.vertical, thickness: band),
                    ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: band,
                    child: selected ? const SirazeBand(thickness: band) : null,
                  ),
                  content,
                ],
              ),
      ),
    );
  }
}

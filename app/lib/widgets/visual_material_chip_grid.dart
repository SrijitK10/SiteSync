import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class VisualMaterialChipGrid extends StatefulWidget {
  final List<Map<String, dynamic>> catalogItems;
  final String? selectedSkuId;
  final ValueChanged<Map<String, dynamic>> onSelect;

  const VisualMaterialChipGrid({
    super.key,
    required this.catalogItems,
    this.selectedSkuId,
    required this.onSelect,
  });

  @override
  State<VisualMaterialChipGrid> createState() => _VisualMaterialChipGridState();
}

class _VisualMaterialChipGridState extends State<VisualMaterialChipGrid> {
  String _selectedCategory = 'all';

  // Fallback catalog if backend catalog is empty
  static final List<Map<String, dynamic>> _fallbackCatalog = [
    {
      'id': 'sku-cement-ppc',
      'name': 'Cement PPC (Ultratech / Ambuja)',
      'category': 'Cement & Concrete',
      'default_unit': 'Bags',
      'icon_key': 'cement',
      'standard_rate_inr': 380,
    },
    {
      'id': 'sku-cement-opc',
      'name': 'Cement OPC 53 Grade',
      'category': 'Cement & Concrete',
      'default_unit': 'Bags',
      'icon_key': 'cement',
      'standard_rate_inr': 410,
    },
    {
      'id': 'sku-tmt-12mm',
      'name': 'TMT Steel Fe 550D - 12mm',
      'category': 'Steel & Metals',
      'default_unit': 'Kg',
      'icon_key': 'steel',
      'standard_rate_inr': 68,
    },
    {
      'id': 'sku-tmt-16mm',
      'name': 'TMT Steel Fe 550D - 16mm',
      'category': 'Steel & Metals',
      'default_unit': 'Kg',
      'icon_key': 'steel',
      'standard_rate_inr': 67,
    },
    {
      'id': 'sku-tmt-10mm',
      'name': 'TMT Steel Fe 550D - 10mm',
      'category': 'Steel & Metals',
      'default_unit': 'Kg',
      'icon_key': 'steel',
      'standard_rate_inr': 69,
    },
    {
      'id': 'sku-river-sand',
      'name': 'River Sand (Coarse / Plaster)',
      'category': 'Sand & Aggregates',
      'default_unit': 'Tons',
      'icon_key': 'sand',
      'standard_rate_inr': 1850,
    },
    {
      'id': 'sku-stone-chips-20mm',
      'name': 'Stone Chips 20mm (Granite)',
      'category': 'Sand & Aggregates',
      'default_unit': 'Tons',
      'icon_key': 'aggregate',
      'standard_rate_inr': 1450,
    },
    {
      'id': 'sku-red-bricks',
      'name': 'Red Clay Bricks (Class 1)',
      'category': 'Masonry',
      'default_unit': 'Pieces',
      'icon_key': 'bricks',
      'standard_rate_inr': 11,
    },
    {
      'id': 'sku-aac-blocks',
      'name': 'AAC Lightweight Blocks 600x200x150',
      'category': 'Masonry',
      'default_unit': 'Pieces',
      'icon_key': 'aac_blocks',
      'standard_rate_inr': 65,
    },
    {
      'id': 'sku-wall-putty',
      'name': 'Wall Putty (Birla White / JK)',
      'category': 'Finishing',
      'default_unit': 'Bags',
      'icon_key': 'putty',
      'standard_rate_inr': 850,
    },
    {
      'id': 'sku-vitrified-tiles',
      'name': 'Vitrified Floor Tiles 600x600',
      'category': 'Finishing',
      'default_unit': 'Boxes',
      'icon_key': 'tiles',
      'standard_rate_inr': 720,
    },
    {
      'id': 'sku-pvc-conduit',
      'name': 'PVC Electrical Conduit 25mm Heavy',
      'category': 'Electrical',
      'default_unit': 'Meters',
      'icon_key': 'conduit',
      'standard_rate_inr': 38,
    },
    {
      'id': 'sku-copper-wire-25',
      'name': 'FR Copper Wire 2.5 sq mm (Polycab)',
      'category': 'Electrical',
      'default_unit': 'Rolls',
      'icon_key': 'wire',
      'standard_rate_inr': 1850,
    },
    {
      'id': 'sku-cpvc-pipe',
      'name': 'CPVC Pipe 1 inch SDR 11 (Astral)',
      'category': 'Plumbing',
      'default_unit': 'Meters',
      'icon_key': 'pipes',
      'standard_rate_inr': 140,
    },
  ];

  IconData _getIconForCategory(String? category, String? iconKey) {
    if (iconKey == 'cement') return Icons.domain_add;
    if (iconKey == 'steel') return Icons.reorder;
    if (iconKey == 'sand' || iconKey == 'aggregate') return Icons.grain;
    if (iconKey == 'bricks' || iconKey == 'aac_blocks') return Icons.dashboard;
    if (iconKey == 'putty' || iconKey == 'tiles') return Icons.format_paint;
    if (iconKey == 'conduit' || iconKey == 'wire') return Icons.electrical_services;
    if (iconKey == 'pipes') return Icons.plumbing;

    final cat = (category ?? '').toLowerCase();
    if (cat.contains('cement')) return Icons.domain_add;
    if (cat.contains('steel')) return Icons.reorder;
    if (cat.contains('sand') || cat.contains('aggregate')) return Icons.grain;
    if (cat.contains('masonry') || cat.contains('brick')) return Icons.dashboard;
    if (cat.contains('finish') || cat.contains('tile') || cat.contains('paint')) return Icons.format_paint;
    if (cat.contains('elec')) return Icons.electrical_services;
    if (cat.contains('plumb')) return Icons.plumbing;
    return Icons.category_outlined;
  }

  Color _getColorForCategory(String? category) {
    final cat = (category ?? '').toLowerCase();
    if (cat.contains('cement')) return Colors.blueGrey;
    if (cat.contains('steel')) return Colors.indigo;
    if (cat.contains('sand') || cat.contains('aggregate')) return Colors.amber.shade800;
    if (cat.contains('masonry')) return Colors.deepOrange;
    if (cat.contains('finish')) return Colors.purple;
    if (cat.contains('elec')) return Colors.amber.shade700;
    if (cat.contains('plumb')) return Colors.teal;
    return AppTheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allItems = widget.catalogItems.isNotEmpty ? widget.catalogItems : _fallbackCatalog;

    final categories = <String>{'all'};
    for (final item in allItems) {
      if (item['category'] != null) {
        categories.add(item['category'].toString());
      }
    }

    final filteredItems = allItems.where((item) {
      if (_selectedCategory != 'all' && item['category'] != _selectedCategory) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Category horizontal scroll chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: categories.map((cat) {
              final isSelected = _selectedCategory == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 8),
                child: ChoiceChip(
                  label: Text(
                    cat == 'all' ? 'All Materials' : cat,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) setState(() => _selectedCategory = cat);
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),

        // Grid of material items
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: GridView.builder(
            shrinkWrap: true,
            itemCount: filteredItems.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
            ),
            itemBuilder: (context, index) {
              final item = filteredItems[index];
              final isSelected = widget.selectedSkuId == (item['id'] ?? item['_id']);
              final name = item['name'] ?? 'Material';
              final category = item['category'] ?? '';
              final unit = item['default_unit'] ?? 'units';
              final accentColor = _getColorForCategory(category);
              final icon = _getIconForCategory(category, item['icon_key']);

              return InkWell(
                onTap: () => widget.onSelect(item),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accentColor.withValues(alpha: isDark ? 0.25 : 0.12)
                        : (isDark ? const Color(0xFF1E293B) : Colors.white),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected ? accentColor : (isDark ? Colors.white12 : Colors.black12),
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: isSelected
                        ? [BoxShadow(color: accentColor.withValues(alpha: 0.2), blurRadius: 4)]
                        : null,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, color: accentColor, size: 20),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? accentColor : null,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              unit,
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark ? Colors.white60 : Colors.black54,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        Icon(Icons.check_circle, color: accentColor, size: 18),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';

/// Standard construction categories used consistently across Stock, Orders,
/// Admin Catalog, and Request sheets.
const List<String> kMaterialCategories = [
  'Cement',
  'Steel',
  'Aggregates',
  'Masonry',
  'Plumbing',
  'Electrical',
  'Finishing',
  'Hardware',
  'Safety',
  'General',
];

/// Searchable grid of catalog items so site staff can pick common materials
/// without scrolling long lists.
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
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'all';
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  IconData _iconForCategory(String? category) {
    switch ((category ?? '').toLowerCase()) {
      case 'civil':
      case 'cement':
        return Icons.inventory_2_outlined;
      case 'steel':
        return Icons.linear_scale_rounded;
      case 'aggregates':
        return Icons.landscape_outlined;
      case 'plumbing':
        return Icons.plumbing_outlined;
      case 'electrical':
        return Icons.bolt_outlined;
      case 'finishing':
        return Icons.format_paint_outlined;
      case 'safety':
        return Icons.health_and_safety_outlined;
      default:
        return Icons.construction_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final allItems = widget.catalogItems;

    final categories = <String>{'all'};
    for (final item in allItems) {
      final cat = (item['category'] ?? '').toString().trim();
      if (cat.isNotEmpty) categories.add(cat);
    }

    final query = _searchQuery.trim().toLowerCase();
    final filtered = allItems.where((item) {
      final cat = (item['category'] ?? '').toString().trim();
      if (_selectedCategory != 'all' &&
          cat.toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (query.isEmpty) return true;
      final name = (item['name'] ?? '').toString().toLowerCase();
      return name.contains(query) || cat.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: l.searchMaterialsHint,
          hint: l.searchMaterialsHint,
          controller: _searchController,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        if (categories.length > 1) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat == 'all' ? l.filterAll : cat),
                    selected: _selectedCategory == cat,
                    onSelected: (sel) {
                      if (sel) setState(() => _selectedCategory = cat);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              l.noStockYet,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisExtent: 64,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: filtered.length,
              itemBuilder: (ctx, index) {
                final item = filtered[index];
                final id = (item['id'] ?? item['_id'] ?? '').toString();
                final isSelected = widget.selectedSkuId == id && id.isNotEmpty;
                final name = (item['name'] ?? '').toString();
                final unit =
                    (item['unit'] ?? item['default_unit'] ?? 'units').toString();
                final category = (item['category'] ?? '').toString();

                return InkWell(
                  onTap: () => widget.onSelect(item),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: AppTheme.cardDecoration(
                      ctx,
                      radius: 10,
                      color: isSelected
                          ? cs.primary.withValues(alpha: 0.08)
                          : cs.surface,
                      borderColor: isSelected ? cs.primary : null,
                      borderWidth: isSelected ? 1.5 : 1,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _iconForCategory(category),
                          size: 20,
                          color: isSelected ? cs.primary : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected ? cs.primary : cs.onSurface,
                                ),
                              ),
                              Text(
                                unit,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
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

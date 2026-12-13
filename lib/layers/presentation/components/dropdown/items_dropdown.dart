import 'package:flutter/material.dart';
import 'package:nilesoft_erp/layers/domain/models/items_model.dart';

class SearchableItemDropdown extends StatelessWidget {
  final List<ItemsModel>? items;
  final ItemsModel? selecteditem;
  final ValueChanged<ItemsModel?> onItemSelected;
  final double width;
  final Function(String) onSearch;

  const SearchableItemDropdown({
    super.key,
    required this.items,
    required this.selecteditem,
    required this.onItemSelected,
    required this.width,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final result = await showSearch(
          context: context,
          delegate: ItemSearchDelegate(
            items: items ?? [],
            onSearch: onSearch,
          ),
        );
        if (result != null) {
          onItemSelected(result);
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: "اختر الصنف",
          labelStyle: const TextStyle(fontFamily: 'Almarai'),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade400, width: 1),
          ),
        ),
        child: Text(
          selecteditem?.name ?? "اختر الصنف",
          style: const TextStyle(overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}

class ItemSearchDelegate extends SearchDelegate<ItemsModel?> {
  final List<ItemsModel> items;
  final Function(String) onSearch;

  ItemSearchDelegate({
    required this.items,
    required this.onSearch,
  });

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
          onSearch(query);
        },
      ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, null);
      },
    );
  }

  /// Matches on item name, part number or barcode so reps can type a part number.
  bool _matches(ItemsModel item, String q) {
    if (q.isEmpty) return true;
    return (item.name ?? '').toLowerCase().contains(q) ||
        (item.partno ?? '').toLowerCase().contains(q) ||
        (item.barcode ?? '').toLowerCase().contains(q);
  }

  static String _formatQty(double? qty) {
    final double v = qty ?? 0;
    return v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
  }

  @override
  Widget buildResults(BuildContext context) {
    final String q = query.trim().toLowerCase();
    final filteredItems = items.where((item) => _matches(item, q)).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView.separated(
        itemCount: filteredItems.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = filteredItems[index];
          final double qty = item.qty ?? 0;
          final String unit = (item.unitname ?? '').trim();
          return Container(
            color: Colors.white,
            child: ListTile(
              title: Text(
                item.name ?? '',
                style: const TextStyle(
                    fontFamily: 'Almarai', fontWeight: FontWeight.w700),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 2,
                  children: [
                    Text(
                      "رقم القطعة: ${item.partno ?? '-'}",
                      style: const TextStyle(fontFamily: 'Almarai'),
                    ),
                    Text(
                      "الرصيد: ${_formatQty(qty)}${unit.isEmpty ? '' : ' $unit'}",
                      style: TextStyle(
                        fontFamily: 'Almarai',
                        fontWeight: FontWeight.w700,
                        color: qty > 0 ? Colors.green.shade700 : Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
              onTap: () {
                close(context, item);
              },
            ),
          );
        },
      ),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return buildResults(context);
  }
}

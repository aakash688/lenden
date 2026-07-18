import 'package:flutter/material.dart';

/// Filter bottom sheet for list screens
class FilterBottomSheet extends StatefulWidget {
  final Map<String, dynamic> initialFilters;
  final List<FilterOption> filterOptions;

  const FilterBottomSheet({
    super.key,
    required this.initialFilters,
    required this.filterOptions,
  });

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late Map<String, dynamic> _filters;

  @override
  void initState() {
    super.initState();
    _filters = Map.from(widget.initialFilters);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Filters',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _filters.clear();
                  });
                },
                child: const Text('Clear All'),
              ),
            ],
          ),
          const Divider(),
          ...widget.filterOptions.map((option) {
            return _buildFilterOption(option);
          }),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context, _filters),
                  child: const Text('Apply'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterOption(FilterOption option) {
    switch (option.type) {
      case FilterType.dropdown:
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String>(
            decoration: InputDecoration(
              labelText: option.label,
              border: const OutlineInputBorder(),
            ),
            value: _filters[option.key],
            items: option.options!
                .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                .toList(),
            onChanged: (value) {
              setState(() {
                _filters[option.key] = value;
              });
            },
          ),
        );
      case FilterType.checkbox:
        return CheckboxListTile(
          title: Text(option.label),
          value: _filters[option.key] ?? false,
          onChanged: (value) {
            setState(() {
              _filters[option.key] = value;
            });
          },
        );
      default:
        return const SizedBox();
    }
  }
}

enum FilterType { dropdown, checkbox, dateRange }

class FilterOption {
  final String key;
  final String label;
  final FilterType type;
  final List<String>? options; // For dropdown

  const FilterOption({
    required this.key,
    required this.label,
    required this.type,
    this.options,
  });
}

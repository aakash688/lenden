import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/item_model.dart';
import '../providers/catalog_provider.dart';

/// Category management screen
class CategoryManagementScreen extends ConsumerWidget {
  const CategoryManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Categories'),
      ),
      body: categoriesAsync.when(
        data: (categories) {
          if (categories.isEmpty) {
            return _buildEmptyState(context);
          }

          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              return _CategoryCard(category: categories[index]);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(categoriesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_category_fab',
        onPressed: () => _showAddEditDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add Category'),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.category_outlined,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'No categories yet',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.grey[600],
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add categories to organize your catalog',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[500],
                ),
          ),
        ],
      ),
    );
  }

  void _showAddEditDialog(
    BuildContext context,
    WidgetRef ref, {
    CategoryModel? category,
  }) {
    showDialog(
      context: context,
      builder: (context) => _AddEditCategoryDialog(
        category: category,
      ),
    );
  }
}

/// Category card widget
class _CategoryCard extends ConsumerWidget {
  final CategoryModel category;

  const _CategoryCard({required this.category});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
          child: Icon(
            _getIconData(category.icon),
            color: Theme.of(context).primaryColor,
          ),
        ),
        title: Text(
          category.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: category.description != null
            ? Text(
                category.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: PopupMenuButton<String>(
          onSelected: (value) async {
            switch (value) {
              case 'edit':
                _showEditDialog(context, ref);
                break;
              case 'delete':
                _deleteCategory(context, ref);
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(Icons.edit, size: 20),
                  SizedBox(width: 12),
                  Text('Edit'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete, size: 20, color: Colors.red),
                  SizedBox(width: 12),
                  Text('Delete', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => _AddEditCategoryDialog(category: category),
    );
  }

  Future<void> _deleteCategory(BuildContext context, WidgetRef ref) async {
    // Check item count first
    final itemCount = await ref
        .read(categoryStateProvider.notifier)
        .getItemCount(category.id);

    if (!context.mounted) return;

    if (itemCount > 0) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cannot Delete'),
          content: Text(
            'This category has $itemCount item(s). Please move or delete the items before deleting this category.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text('Are you sure you want to delete "${category.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      final success = await ref
          .read(categoryStateProvider.notifier)
          .deleteCategory(category.id);

      if (success && context.mounted) {
        ref.invalidate(categoriesProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Category deleted'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  IconData _getIconData(String? iconName) {
    if (iconName == null) return Icons.category;

    final iconMap = {
      'construction': Icons.construction,
      'hardware': Icons.hardware,
      'build': Icons.build,
      'plumbing': Icons.plumbing,
      'electrical': Icons.electrical_services,
      'paint': Icons.format_paint,
      'tools': Icons.handyman,
      'kitchen': Icons.kitchen,
      'bathroom': Icons.bathroom,
      'door': Icons.door_front_door,
      'window': Icons.window,
      'roofing': Icons.roofing,
      'flooring': Icons.layers,
      'lighting': Icons.lightbulb,
      'hvac': Icons.ac_unit,
    };

    return iconMap[iconName] ?? Icons.category;
  }
}

/// Add/Edit category dialog
class _AddEditCategoryDialog extends ConsumerStatefulWidget {
  final CategoryModel? category;

  const _AddEditCategoryDialog({this.category});

  @override
  ConsumerState<_AddEditCategoryDialog> createState() =>
      __AddEditCategoryDialogState();
}

class __AddEditCategoryDialogState
    extends ConsumerState<_AddEditCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  String? _selectedIcon;

  final List<Map<String, dynamic>> _availableIcons = [
    {'name': 'construction', 'icon': Icons.construction, 'label': 'Construction'},
    {'name': 'hardware', 'icon': Icons.hardware, 'label': 'Hardware'},
    {'name': 'build', 'icon': Icons.build, 'label': 'Build'},
    {'name': 'plumbing', 'icon': Icons.plumbing, 'label': 'Plumbing'},
    {'name': 'electrical', 'icon': Icons.electrical_services, 'label': 'Electrical'},
    {'name': 'paint', 'icon': Icons.format_paint, 'label': 'Paint'},
    {'name': 'tools', 'icon': Icons.handyman, 'label': 'Tools'},
    {'name': 'kitchen', 'icon': Icons.kitchen, 'label': 'Kitchen'},
    {'name': 'bathroom', 'icon': Icons.bathroom, 'label': 'Bathroom'},
    {'name': 'door', 'icon': Icons.door_front_door, 'label': 'Doors'},
    {'name': 'window', 'icon': Icons.window, 'label': 'Windows'},
    {'name': 'roofing', 'icon': Icons.roofing, 'label': 'Roofing'},
    {'name': 'flooring', 'icon': Icons.layers, 'label': 'Flooring'},
    {'name': 'lighting', 'icon': Icons.lightbulb, 'label': 'Lighting'},
    {'name': 'hvac', 'icon': Icons.ac_unit, 'label': 'HVAC'},
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
    _descriptionController =
        TextEditingController(text: widget.category?.description ?? '');
    _selectedIcon = widget.category?.icon;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final categoryState = ref.read(categoryStateProvider.notifier);

    if (widget.category != null) {
      // Update existing category
      final result = await categoryState.updateCategory(
        widget.category!.id,
        {
          'name': _nameController.text.trim(),
          'description': _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          'icon': _selectedIcon,
        },
      );

      if (!mounted) return;

      if (result != null) {
        ref.invalidate(categoriesProvider);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Category updated'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      // Create new category
      final result = await categoryState.createCategory(
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        icon: _selectedIcon,
      );

      if (!mounted) return;

      if (result != null) {
        ref.invalidate(categoriesProvider);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Category created'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoryState = ref.watch(categoryStateProvider);

    return AlertDialog(
      title: Text(widget.category != null ? 'Edit Category' : 'Add Category'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Category Name *',
                  hintText: 'e.g., Cement & Concrete',
                ),
                textCapitalization: TextCapitalization.words,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Category name is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Description (Optional)',
                  hintText: 'Brief description...',
                ),
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 16),
              Text(
                'Select Icon',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _availableIcons.map((iconData) {
                  final isSelected = _selectedIcon == iconData['name'];
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedIcon = iconData['name'];
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: isSelected
                              ? Theme.of(context).primaryColor
                              : Colors.grey[300]!,
                          width: isSelected ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        color: isSelected
                            ? Theme.of(context).primaryColor.withOpacity(0.1)
                            : null,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            iconData['icon'],
                            color: isSelected
                                ? Theme.of(context).primaryColor
                                : Colors.grey[700],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            iconData['label'],
                            style: TextStyle(
                              fontSize: 10,
                              color: isSelected
                                  ? Theme.of(context).primaryColor
                                  : Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: categoryState.isLoading ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: categoryState.isLoading ? null : _save,
          child: categoryState.isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.category != null ? 'Update' : 'Create'),
        ),
      ],
    );
  }
}

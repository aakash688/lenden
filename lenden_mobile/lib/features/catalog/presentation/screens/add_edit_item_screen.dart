import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../shared/models/item_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../core/config/imagekit_config.dart';
import '../providers/catalog_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Add/Edit item screen for vendors
class AddEditItemScreen extends ConsumerStatefulWidget {
  final ItemModel? existingItem;

  const AddEditItemScreen({
    super.key,
    this.existingItem,
  });

  @override
  ConsumerState<AddEditItemScreen> createState() => _AddEditItemScreenState();
}

class _AddEditItemScreenState extends ConsumerState<AddEditItemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _unitController = TextEditingController();
  final _hsnController = TextEditingController();
  final _gstController = TextEditingController();
  final _skuController = TextEditingController();
  final _moqController = TextEditingController();
  final _stockQtyController = TextEditingController();
  final _thresholdController = TextEditingController();

  String? _selectedCategoryId;
  StockStatus _stockStatus = StockStatus.inStock;
  bool _trackInventory = true;
  List<String> _imageUrls = [];
  bool _isUploadingImages = false;

  @override
  void initState() {
    super.initState();
    _initializeForm();
  }

  void _initializeForm() {
    if (widget.existingItem != null) {
      final item = widget.existingItem!;
      _nameController.text = item.name;
      _descriptionController.text = item.description ?? '';
      _unitController.text = item.unit;
      _hsnController.text = item.hsnCode ?? '';
      _gstController.text = item.gstPercentage.toString();
      _skuController.text = item.sku ?? '';
      _moqController.text = item.minOrderQty.toString();
      _selectedCategoryId = item.categoryId;
      _stockStatus = item.stockStatus;
      _imageUrls = List.from(item.images);
    } else {
      _unitController.text = 'Piece';
      _gstController.text = '18.0';
      _moqController.text = '1.0';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _unitController.dispose();
    _hsnController.dispose();
    _gstController.dispose();
    _skuController.dispose();
    _moqController.dispose();
    _stockQtyController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    setState(() => _isUploadingImages = true);

    try {
      final newImageUrls = await ImageKitConfig.pickAndUploadMultipleImages(
        folder: '/catalog',
        maxImages: 5 - _imageUrls.length,
      );

      setState(() {
        _imageUrls.addAll(newImageUrls);
        _isUploadingImages = false;
      });

      if (!mounted) return;

      if (newImageUrls.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${newImageUrls.length} image(s) uploaded')),
        );
      }
    } catch (e) {
      setState(() => _isUploadingImages = false);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload images: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _removeImage(int index) {
    setState(() {
      _imageUrls.removeAt(index);
    });
  }

  Future<void> _saveItem() async {
    if (!_formKey.currentState!.validate()) return;

    final user = ref.read(authStateProvider).user;
    if (user == null || user.role != UserRole.vendor) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only vendors can create items'), backgroundColor: Colors.red),
      );
      return;
    }

    final itemData = <String, dynamic>{
      'vendor_id': user.id,
      'category_id': _selectedCategoryId,
      'name': _nameController.text.trim(),
      'description': _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      'unit': _unitController.text.trim(),
      'hsn_code': _hsnController.text.trim().isEmpty ? null : _hsnController.text.trim(),
      'gst_percentage': double.tryParse(_gstController.text) ?? 0,
      'sku': _skuController.text.trim().isEmpty ? null : _skuController.text.trim(),
      'min_order_qty': double.tryParse(_moqController.text) ?? 1,
      'images': _imageUrls,
    };

    if (_trackInventory) {
      final qty = double.tryParse(_stockQtyController.text.trim());
      final threshold = double.tryParse(_thresholdController.text.trim());
      if (threshold == null || threshold < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a valid alert threshold (0 or higher)'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      if (qty != null && qty < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Current quantity cannot be negative'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final q = qty ?? 0;
      itemData['track_stock'] = true;
      itemData['stock_quantity'] = q;
      itemData['low_stock_threshold'] = threshold;
      itemData['stock_status'] = q <= 0 ? StockStatus.outOfStock.value : StockStatus.inStock.value;
    } else {
      itemData['track_stock'] = false;
      itemData['stock_status'] = _stockStatus.value;
    }

    ItemModel? result;

    if (widget.existingItem != null) {
      // Update existing item
      result = await ref.read(catalogStateProvider.notifier).updateItem(
            widget.existingItem!.id,
            itemData,
          );
    } else {
      // Create new item
      itemData['id'] = const Uuid().v4();
      result = await ref.read(catalogStateProvider.notifier).createItem(itemData);
    }

    if (!mounted) return;

    if (result != null) {
      // Refresh items list
      ref.invalidate(myItemsProvider);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.existingItem != null ? 'Item updated' : 'Item created'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } else {
      final error = ref.read(catalogStateProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error ?? 'Failed to save item'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogState = ref.watch(catalogStateProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingItem != null ? 'Edit Item' : 'Add New Item'),
        actions: [
          TextButton(
            onPressed: catalogState.isLoading ? null : _saveItem,
            child: const Text('SAVE'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Images section
            _buildImagesSection(),
            const SizedBox(height: 24),

            // Basic info
            Text(
              'Basic Information',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),

            // Item name
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Item Name *',
                hintText: 'e.g., Portland Cement 53 Grade',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Item name is required';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Description
            TextFormField(
              controller: _descriptionController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
                hintText: 'Brief description of the item...',
              ),
            ),
            const SizedBox(height: 16),

            // Category
            categoriesAsync.when(
              data: (categories) => DropdownButtonFormField<String>(
                initialValue: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'Category (Optional)',
                ),
                items: categories
                    .map((cat) => DropdownMenuItem(
                          value: cat.id,
                          child: Text(cat.name),
                        ))
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedCategoryId = value;
                  });
                },
              ),
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const SizedBox(),
            ),
            const SizedBox(height: 24),

            // Pricing & Units
            Text(
              'Units & Pricing',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),

            // Unit
            TextFormField(
              controller: _unitController,
              decoration: const InputDecoration(
                labelText: 'Unit *',
                hintText: 'e.g., Bag, Piece, Kg, Ton',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Unit is required';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Minimum Order Quantity
            TextFormField(
              controller: _moqController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Minimum Order Quantity',
                hintText: '1',
              ),
              validator: (value) {
                if (value != null && value.isNotEmpty) {
                  final moq = double.tryParse(value);
                  if (moq == null || moq <= 0) {
                    return 'Must be a positive number';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Tax & Compliance
            Text(
              'Tax & Compliance',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),

            // HSN Code
            TextFormField(
              controller: _hsnController,
              decoration: const InputDecoration(
                labelText: 'HSN Code (Optional)',
                hintText: 'e.g., 2523',
              ),
            ),
            const SizedBox(height: 16),

            // GST Percentage
            TextFormField(
              controller: _gstController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'GST Percentage',
                hintText: '18.0',
                suffixText: '%',
              ),
              validator: (value) {
                if (value != null && value.isNotEmpty) {
                  final gst = double.tryParse(value);
                  if (gst == null || gst < 0 || gst > 100) {
                    return 'Must be between 0 and 100';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // SKU
            TextFormField(
              controller: _skuController,
              decoration: const InputDecoration(
                labelText: 'SKU (Optional)',
                hintText: 'Stock Keeping Unit',
              ),
            ),
            const SizedBox(height: 24),

            // Inventory (tracked qty + threshold + notifications)
            Text(
              'Inventory',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add opening quantity here. When you raise invoices, quantities reduce automatically. '
              'For walk-in / shop sales, create an invoice so inventory stays accurate.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Track inventory for this item'),
              subtitle: const Text(
                'When enabled, you can set stock on hand and get alerts at your threshold.',
              ),
              value: _trackInventory,
              onChanged: (v) => setState(() => _trackInventory = v),
            ),
            if (_trackInventory) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _stockQtyController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Current quantity on hand',
                  hintText: 'e.g. 100',
                  helperText: 'Opening / adjusted stock. Invoices will subtract from this.',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _thresholdController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Alert threshold',
                  hintText: 'e.g. 10',
                  helperText:
                      'You will be notified when quantity reaches this level or below (not zero). At zero you get an out-of-stock alert.',
                ),
              ),
            ],
            if (!_trackInventory) ...[
              const SizedBox(height: 16),
              Text(
                'Stock status (catalog display)',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: RadioListTile<StockStatus>(
                      title: const Text('In Stock'),
                      value: StockStatus.inStock,
                      groupValue: _stockStatus,
                      onChanged: (value) {
                        setState(() {
                          _stockStatus = value!;
                        });
                      },
                    ),
                  ),
                  Expanded(
                    child: RadioListTile<StockStatus>(
                      title: const Text('Out of Stock'),
                      value: StockStatus.outOfStock,
                      groupValue: _stockStatus,
                      onChanged: (value) {
                        setState(() {
                          _stockStatus = value!;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildImagesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Product Images',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            if (_imageUrls.length < 5)
              TextButton.icon(
                onPressed: _isUploadingImages ? null : _pickImages,
                icon: const Icon(Icons.add_photo_alternate),
                label: const Text('Add Images'),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (_isUploadingImages)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: CircularProgressIndicator(),
            ),
          ),

        if (_imageUrls.isEmpty && !_isUploadingImages)
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate, size: 48, color: Colors.grey[400]),
                  const SizedBox(height: 8),
                  Text(
                    'No images added',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),

        if (_imageUrls.isNotEmpty)
          SizedBox(
            height: 120,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _imageUrls.length,
              itemBuilder: (context, index) {
                return Container(
                  margin: const EdgeInsets.only(right: 8),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          ImageKitConfig.getThumbnailUrl(_imageUrls[index]),
                          width: 120,
                          height: 120,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: 120,
                              height: 120,
                              color: Colors.grey[300],
                              child: const Icon(Icons.broken_image),
                            );
                          },
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => _removeImage(index),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      if (index == 0)
                        Positioned(
                          bottom: 4,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Primary',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

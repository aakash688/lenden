import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/item_model.dart';
import '../../../../shared/widgets/loading_states.dart';
import '../../../catalog/data/catalog_repository.dart';
import '../providers/cart_provider.dart';
import '../widgets/quantity_picker_sheet.dart';

/// Provider for catalog repository
final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(supabase);
});

/// Provider for vendor catalog items
final vendorCatalogProvider = FutureProvider.autoDispose.family<List<ItemModel>, String>((ref, vendorId) async {
  final catalogRepo = ref.read(catalogRepositoryProvider);
  return await catalogRepo.getVendorItems(vendorId);
});

/// Browse Catalog Screen - For creating RFQ from chat
class BrowseCatalogScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String chatId;
  final String vendorName;

  const BrowseCatalogScreen({
    super.key,
    required this.vendorId,
    required this.chatId,
    required this.vendorName,
  });

  @override
  ConsumerState<BrowseCatalogScreen> createState() => _BrowseCatalogScreenState();
}

class _BrowseCatalogScreenState extends ConsumerState<BrowseCatalogScreen> {
  String _searchQuery = '';
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    // Initialize cart with vendor context
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(cartProvider.notifier).initialize(widget.vendorId, widget.chatId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(vendorCatalogProvider(widget.vendorId));
    final cart = ref.watch(cartProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Browse Catalog', style: TextStyle(fontSize: 18)),
            Text(
              widget.vendorName,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          if (cart.itemCount > 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  '${cart.itemCount} items',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search items...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value.toLowerCase();
                });
              },
            ),
          ),
        ),
      ),
      body: catalogAsync.when(
        data: (items) {
          // Show empty state if vendor has no items at all
          if (items.isEmpty && _searchQuery.isEmpty && _selectedCategory == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 80,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No Products Available',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[700],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${widget.vendorName} hasn\'t added any products to their catalog yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Please check back later or contact the vendor directly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // Filter items
          final filteredItems = items.where((item) {
            final matchesSearch = _searchQuery.isEmpty ||
                item.name.toLowerCase().contains(_searchQuery) ||
                (item.description?.toLowerCase().contains(_searchQuery) ?? false);
            
            final matchesCategory = _selectedCategory == null ||
                item.categoryId == _selectedCategory;
            
            return matchesSearch && matchesCategory;
          }).toList();

          if (filteredItems.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.search_off,
              title: 'No Items Found',
              message: _searchQuery.isNotEmpty
                  ? 'No products match "$_searchQuery".\nTry a different search term.'
                  : _selectedCategory != null
                      ? 'No products in this category'
                      : 'This vendor has not added any items yet',
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vendorCatalogProvider(widget.vendorId));
            },
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.65, // Reduced from 0.7 to give more height
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: filteredItems.length,
              itemBuilder: (context, index) {
                final item = filteredItems[index];
                final inCart = cart.items.containsKey(item.id);

                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      _showQuantityPicker(item);
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Image
                        Container(
                          height: 120,
                          width: double.infinity,
                          color: Colors.grey.shade200,
                          child: item.images.isNotEmpty
                              ? Image.network(
                                  item.images.first,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.inventory_2,
                                    size: 48,
                                    color: Colors.grey,
                                  ),
                                )
                              : const Icon(
                                  Icons.inventory_2,
                                  size: 48,
                                  color: Colors.grey,
                                ),
                        ),

                        // Details
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.unit,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                const Spacer(),
                                
                                // Stock status - use stockStatus enum
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 7,
                                        color: item.isInStock
                                            ? Colors.green
                                            : Colors.red,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          item.isInStock ? 'Available' : 'Out of Stock',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: item.isInStock ? Colors.green[700] : Colors.red[700],
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Add to cart button
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: item.isInStock ? () => _showQuantityPicker(item) : null,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: inCart 
                                          ? Colors.green 
                                          : (item.isInStock ? Colors.blue : Colors.grey),
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      minimumSize: const Size(double.infinity, 32),
                                    ),
                                    child: Text(
                                      item.isInStock 
                                          ? (inCart ? 'In Cart' : 'Add')
                                          : 'Out of Stock',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
        loading: () => LoadingStates.shimmerGrid(),
        error: (error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.orange),
                const SizedBox(height: 16),
                Text(
                  'Unable to Load Catalog',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'There was an issue loading the catalog.\nThis could be because the vendor hasn\'t set up their catalog yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    ref.invalidate(vendorCatalogProvider(widget.vendorId));
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try Again'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: cart.itemCount > 0
          ? FloatingActionButton.extended(
              heroTag: 'create_rfq_from_catalog_fab',
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  '/simple-rfq',
                  arguments: {
                    'vendorId': widget.vendorId,
                    'vendorName': widget.vendorName,
                    'chatId': widget.chatId,
                  },
                );
              },
              icon: const Icon(Icons.request_quote),
              label: Text('Create RFQ (${cart.itemCount})'),
              backgroundColor: Colors.green,
            )
          : null,
    );
  }

  void _showQuantityPicker(ItemModel item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => QuantityPickerSheet(item: item),
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/catalog_repository.dart';

/// Bulk item upload screen for vendors
class BulkItemUploadScreen extends ConsumerStatefulWidget {
  const BulkItemUploadScreen({super.key});

  @override
  ConsumerState<BulkItemUploadScreen> createState() => _BulkItemUploadScreenState();
}

class _BulkItemUploadScreenState extends ConsumerState<BulkItemUploadScreen> {
  List<List<dynamic>>? _csvData;
  List<Map<String, dynamic>> _parsedItems = [];
  bool _isLoading = false;
  String? _error;
  int _uploadedCount = 0;

  Future<void> _pickCSVFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        final input = file.readAsStringSync();
        final csvData = const CsvToListConverter().convert(input);

        setState(() {
          _csvData = csvData;
          _error = null;
        });

        _parseCSVData();
      }
    } catch (e) {
      setState(() {
        _error = 'Error reading CSV file: $e';
      });
    }
  }

  void _parseCSVData() {
    if (_csvData == null || _csvData!.length < 2) {
      setState(() {
        _error = 'CSV file is empty or invalid';
      });
      return;
    }

    try {
      final headers = _csvData![0].map((e) => e.toString().toLowerCase()).toList();
      final items = <Map<String, dynamic>>[];

      for (int i = 1; i < _csvData!.length; i++) {
        final row = _csvData![i];
        final item = <String, dynamic>{};

        for (int j = 0; j < headers.length && j < row.length; j++) {
          item[headers[j]] = row[j];
        }

        // Validate required fields
        if (item['name'] != null && item['name'].toString().isNotEmpty) {
          items.add(item);
        }
      }

      setState(() {
        _parsedItems = items;
      });
    } catch (e) {
      setState(() {
        _error = 'Error parsing CSV: $e';
      });
    }
  }

  Future<void> _uploadItems() async {
    if (_parsedItems.isEmpty) return;

    setState(() {
      _isLoading = true;
      _uploadedCount = 0;
      _error = null;
    });

    final user = ref.read(authStateProvider).user;
    if (user == null) {
      setState(() {
        _error = 'User not authenticated';
        _isLoading = false;
      });
      return;
    }

    final catalogRepo = CatalogRepository(supabase);

    for (final item in _parsedItems) {
      try {
        final itemData = {
          'vendor_id': user.id,
          'name': item['name']?.toString() ?? '',
          'description': item['description']?.toString(),
          'sku': item['sku']?.toString(),
          'unit': item['unit']?.toString() ?? 'pcs',
          'price': _parseDouble(item['price']) ?? 0,
          'min_order_qty': _parseDouble(item['min_order_quantity']) ?? 1,
          'category_id': item['category_id']?.toString(),
          'images': item['image_url'] != null ? [item['image_url'].toString()] : [],
          'stock_quantity': _parseDouble(item['stock_quantity']) ?? 0,
          'low_stock_threshold': _parseDouble(item['low_stock_threshold']) ?? 10,
          'track_stock': item['track_stock']?.toString().toLowerCase() == 'true',
          'stock_status': 'in_stock',
          'gst_percentage': _parseDouble(item['gst_percentage']) ?? 0,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        };
        
        await catalogRepo.createItem(itemData);

        setState(() {
          _uploadedCount++;
        });
      } catch (e) {
        print('Error uploading item ${item['name']}: $e');
      }
    }

    setState(() {
      _isLoading = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Uploaded $_uploadedCount of ${_parsedItems.length} items'),
          backgroundColor: Colors.green,
        ),
      );

      // Navigate back
      Navigator.pop(context);
    }
  }

  double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return double.tryParse(value.toString());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulk Upload Items'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Instructions
            Card(
              color: Colors.blue.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue.shade700),
                        const SizedBox(width: 8),
                        Text(
                          'CSV Format',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Required columns: name\n'
                      'Optional columns: description, sku, unit, price, min_order_quantity, category_id, image_url, stock_quantity, low_stock_threshold, track_stock',
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Example:\n'
                      'name,description,price,unit,stock_quantity\n'
                      'Cement Bag,50kg Portland Cement,350,bag,100',
                      style: TextStyle(fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Pick File Button
            Center(
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _pickCSVFile,
                icon: const Icon(Icons.upload_file),
                label: const Text('Select CSV File'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 16),
              Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (_parsedItems.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Preview (${_parsedItems.length} items)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 12),
              Card(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Name')),
                      DataColumn(label: Text('Description')),
                      DataColumn(label: Text('Price')),
                      DataColumn(label: Text('Unit')),
                      DataColumn(label: Text('Stock')),
                    ],
                    rows: _parsedItems.take(10).map((item) {
                      return DataRow(cells: [
                        DataCell(Text(item['name']?.toString() ?? '')),
                        DataCell(Text(item['description']?.toString() ?? '')),
                        DataCell(Text(item['price']?.toString() ?? '')),
                        DataCell(Text(item['unit']?.toString() ?? 'pcs')),
                        DataCell(Text(item['stock_quantity']?.toString() ?? '0')),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
              if (_parsedItems.length > 10)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'Showing 10 of ${_parsedItems.length} items',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
              const SizedBox(height: 24),
              if (_isLoading)
                Column(
                  children: [
                    LinearProgressIndicator(
                      value: _uploadedCount / _parsedItems.length,
                    ),
                    const SizedBox(height: 8),
                    Text('Uploading $_uploadedCount of ${_parsedItems.length}...'),
                  ],
                )
              else
                Center(
                  child: ElevatedButton.icon(
                    onPressed: _uploadItems,
                    icon: const Icon(Icons.cloud_upload),
                    label: Text('Upload ${_parsedItems.length} Items'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

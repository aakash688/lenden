import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/invoice_model.dart';
import '../../../../shared/models/payment_mode.dart';
import '../../data/payments_repository.dart';
import '../../../invoices/data/invoice_repository.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/user_model.dart';

/// Screen for recording payment against an invoice
class RecordPaymentScreen extends ConsumerStatefulWidget {
  final String? invoiceId;

  const RecordPaymentScreen({
    super.key,
    this.invoiceId,
  });

  @override
  ConsumerState<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends ConsumerState<RecordPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _transactionIdController = TextEditingController();
  final _notesController = TextEditingController();

  InvoiceModel? _selectedInvoice;
  List<InvoiceModel> _availableInvoices = [];
  String _paymentMethod = 'bank_transfer';
  DateTime _paymentDate = DateTime.now();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _transactionIdController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadInvoices() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final invoiceRepo = InvoiceRepository(supabase);
      final me = ref.read(authStateProvider).user;
      if (me == null) return;

      if (widget.invoiceId != null) {
        // Load specific invoice
        final invoice = await invoiceRepo.getInvoiceById(widget.invoiceId!);
        if (!mounted) return;
        setState(() {
          _selectedInvoice = invoice;
          _availableInvoices = [invoice];
          _amountController.text = invoice.outstandingAmount.toStringAsFixed(2);
        });
      } else {
        // Load all unpaid/partial invoices
        // IMPORTANT: use the app user id (public.users.id) from authStateProvider,
        // not supabase.auth.currentUser.id (auth UID).
        final allInvoices = await invoiceRepo.getInvoices(me.id);
        final pendingInvoices = allInvoices.where(
          (invoice) => invoice.status == InvoiceStatus.unpaid || invoice.status == InvoiceStatus.partiallyPaid
        ).toList();
        if (!mounted) return;
        setState(() => _availableInvoices = pendingInvoices);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading invoices: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _recordPayment() async {
    if (!_formKey.currentState!.validate() || _selectedInvoice == null) {
      return;
    }

    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid amount'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (amount > _selectedInvoice!.outstandingAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment amount cannot exceed balance amount'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final paymentsRepo = PaymentsRepository(supabase);

      // We'll allocate this payment to the selected invoice.
      final allocations = [
        {
          'invoice_id': _selectedInvoice!.id,
          'allocated_amount': amount,
        }
      ];

      final role = ref.read(authStateProvider).user?.role;
      final isBuyer = role == UserRole.buyer;

      final payment = await paymentsRepo.recordPayment(
        buyerId: _selectedInvoice!.buyerId,
        vendorId: _selectedInvoice!.vendorId,
        amount: amount,
        invoiceAllocations: allocations,
        paymentMode: PaymentMode.fromString(_paymentMethod).value,
        referenceNumber: _transactionIdController.text.trim().isEmpty
            ? null
            : _transactionIdController.text.trim(),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        initialPaymentStatus:
            isBuyer ? 'pending_vendor_confirmation' : 'pending',
      );

      // Vendor-recorded payments: confirm immediately (single source: DB trigger).
      if (!isBuyer && role == UserRole.vendor) {
        await paymentsRepo.confirmPayment(payment.id);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment recorded successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error recording payment: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _selectDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (pickedDate != null) {
      setState(() => _paymentDate = pickedDate);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Record Payment'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Invoice Selection
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Select Invoice',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_availableInvoices.isEmpty)
                              const Text('No pending invoices')
                            else
                              DropdownButtonFormField<InvoiceModel>(
                                value: _selectedInvoice,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Invoice',
                                  border: OutlineInputBorder(),
                                ),
                                selectedItemBuilder: (context) {
                                  return _availableInvoices.map((invoice) {
                                    return Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${invoice.invoiceNumber} - Balance: ₹${invoice.outstandingAmount.toStringAsFixed(2)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList();
                                },
                                items: _availableInvoices.map((invoice) {
                                  return DropdownMenuItem(
                                    value: invoice,
                                    child: Text(
                                      '${invoice.invoiceNumber} - Balance: ₹${invoice.outstandingAmount.toStringAsFixed(2)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: widget.invoiceId == null
                                    ? (invoice) {
                                        setState(() {
                                          _selectedInvoice = invoice;
                                          _amountController.text = invoice!.outstandingAmount.toStringAsFixed(2);
                                        });
                                      }
                                    : null,
                                validator: (value) =>
                                    value == null ? 'Please select an invoice' : null,
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Invoice Details
                    if (_selectedInvoice != null) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Invoice Details',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Divider(),
                              _buildDetailRow('Invoice Number', _selectedInvoice!.invoiceNumber),
                              _buildDetailRow('Status', _selectedInvoice!.status.name.toUpperCase()),
                              _buildDetailRow(
                                'Total Amount',
                                '₹${_selectedInvoice!.totalAmount.toStringAsFixed(2)}',
                              ),
                              _buildDetailRow(
                                'Paid Amount',
                                '₹${_selectedInvoice!.paidAmount.toStringAsFixed(2)}',
                              ),
                              _buildDetailRow(
                                'Balance Amount',
                                '₹${_selectedInvoice!.outstandingAmount.toStringAsFixed(2)}',
                                isBold: true,
                                color: Colors.red,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Payment Details
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Payment Details',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 16),
                              
                              // Amount
                              TextFormField(
                                controller: _amountController,
                                decoration: const InputDecoration(
                                  labelText: 'Payment Amount *',
                                  prefixText: '₹',
                                  border: OutlineInputBorder(),
                                ),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Please enter amount';
                                  }
                                  final amount = double.tryParse(value);
                                  if (amount == null || amount <= 0) {
                                    return 'Please enter a valid amount';
                                  }
                                  if (_selectedInvoice != null && amount > _selectedInvoice!.outstandingAmount) {
                                    return 'Amount exceeds balance';
                                  }
                                  return null;
                                },
                              ),

                              const SizedBox(height: 16),

                              // Payment Method
                              DropdownButtonFormField<String>(
                                value: _paymentMethod,
                                decoration: const InputDecoration(
                                  labelText: 'Payment Method *',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                                  DropdownMenuItem(value: 'bank_transfer', child: Text('Bank Transfer')),
                                  DropdownMenuItem(value: 'upi', child: Text('UPI')),
                                  DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
                                  DropdownMenuItem(value: 'card', child: Text('Card')),
                                  DropdownMenuItem(value: 'other', child: Text('Other')),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => _paymentMethod = value);
                                  }
                                },
                              ),

                              const SizedBox(height: 16),

                              // Transaction ID
                              TextFormField(
                                controller: _transactionIdController,
                                decoration: const InputDecoration(
                                  labelText: 'Transaction ID (Optional)',
                                  hintText: 'Reference/UTR number',
                                  border: OutlineInputBorder(),
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Payment Date
                              InkWell(
                                onTap: _selectDate,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Payment Date *',
                                    border: OutlineInputBorder(),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${_paymentDate.day}/${_paymentDate.month}/${_paymentDate.year}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.calendar_today, size: 20),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Notes
                              TextFormField(
                                controller: _notesController,
                                decoration: const InputDecoration(
                                  labelText: 'Notes (Optional)',
                                  hintText: 'Add any additional notes...',
                                  border: OutlineInputBorder(),
                                ),
                                maxLines: 3,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Submit Button
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : _recordPayment,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.payment),
                        label: const Text('Record Payment'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.all(16),
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[600],
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontSize: isBold ? 16 : 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

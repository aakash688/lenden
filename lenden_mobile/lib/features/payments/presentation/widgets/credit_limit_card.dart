import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/credit_repository.dart';

/// Provider for credit check result
final creditCheckProvider = FutureProvider.family<CreditCheckResult, String>((ref, buyerId) async {
  final creditRepo = ref.read(creditRepositoryProvider);
  return await creditRepo.checkCreditLimit(buyerId, 0); // Check current status
});

/// Credit Limit Card Widget
class CreditLimitCard extends ConsumerWidget {
  final String buyerId;
  final bool compact;

  const CreditLimitCard({
    super.key,
    required this.buyerId,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creditAsync = ref.watch(creditCheckProvider(buyerId));

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: creditAsync.when(
        data: (result) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet,
                    color: Colors.blue.shade700,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Credit Status',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Credit limit
              if (result.creditLimit > 0) ...[
                _buildInfoRow(
                  'Credit Limit',
                  '₹${result.creditLimit.toStringAsFixed(2)}',
                  Colors.blue,
                ),
                const SizedBox(height: 8),
              ],

              // Outstanding balance
              _buildInfoRow(
                'Outstanding',
                '₹${result.outstandingBalance.toStringAsFixed(2)}',
                Colors.orange,
              ),
              const SizedBox(height: 8),

              // Available credit
              _buildInfoRow(
                'Available',
                result.creditLimit == 0
                    ? 'Unlimited'
                    : '₹${result.availableCredit.toStringAsFixed(2)}',
                result.availableCredit > result.creditLimit * 0.3
                    ? Colors.green
                    : Colors.red,
              ),

              if (!compact && result.creditLimit > 0) ...[
                const SizedBox(height: 16),

                // Progress bar
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Credit Usage',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          '${((result.outstandingBalance / result.creditLimit) * 100).toStringAsFixed(1)}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (result.outstandingBalance / result.creditLimit).clamp(0.0, 1.0),
                      backgroundColor: Colors.grey.shade300,
                      valueColor: AlwaysStoppedAnimation(
                        result.outstandingBalance > result.creditLimit * 0.8
                            ? Colors.red
                            : result.outstandingBalance > result.creditLimit * 0.5
                                ? Colors.orange
                                : Colors.green,
                      ),
                      minHeight: 8,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        loading: () => const Padding(
          padding: EdgeInsets.all(32.0),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, stack) => Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Error loading credit info',
            style: TextStyle(color: Colors.red.shade700),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            color: Colors.grey,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

/// Status chip widget with color-coded status display
class StatusChip extends StatelessWidget {
  final String status;
  final double? fontSize;
  final EdgeInsets? padding;

  const StatusChip({
    super.key,
    required this.status,
    this.fontSize,
    this.padding,
  });

  Color get backgroundColor {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'pending_approval':
        return Colors.orange.shade100;
      case 'accepted':
      case 'approved':
        return Colors.green.shade100;
      case 'completed':
        return Colors.blue.shade100;
      case 'partially_completed':
      case 'partial':
        return Colors.purple.shade100;
      case 'rejected':
      case 'cancelled':
        return Colors.red.shade100;
      case 'in_progress':
      case 'in_transit':
        return Colors.amber.shade100;
      case 'sent':
        return Colors.lightBlue.shade100;
      case 'expired':
        return Colors.brown.shade100;
      case 'paid':
        return Colors.teal.shade100;
      case 'unpaid':
      case 'overdue':
        return Colors.deepOrange.shade100;
      case 'delivered':
        return Colors.green.shade200;
      default:
        return Colors.grey.shade100;
    }
  }

  Color get textColor {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'pending_approval':
        return Colors.orange.shade900;
      case 'accepted':
      case 'approved':
        return Colors.green.shade900;
      case 'completed':
        return Colors.blue.shade900;
      case 'partially_completed':
      case 'partial':
        return Colors.purple.shade900;
      case 'rejected':
      case 'cancelled':
        return Colors.red.shade900;
      case 'in_progress':
      case 'in_transit':
        return Colors.amber.shade900;
      case 'sent':
        return Colors.lightBlue.shade900;
      case 'expired':
        return Colors.brown.shade900;
      case 'paid':
        return Colors.teal.shade900;
      case 'unpaid':
      case 'overdue':
        return Colors.deepOrange.shade900;
      case 'delivered':
        return Colors.green.shade900;
      default:
        return Colors.grey.shade900;
    }
  }

  String get displayText {
    // Format status for display
    return status
        .replaceAll('_', ' ')
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ??
          const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        displayText,
        style: TextStyle(
          color: textColor,
          fontSize: fontSize ?? 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

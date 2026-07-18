import 'package:equatable/equatable.dart';

/// Credit settings model (vendor-buyer relationship)
class CreditSettingsModel extends Equatable {
  final String id;
  final String vendorId;
  final String buyerId;
  final double creditLimit;
  final int creditPeriodDays;
  final double interestRate;
  final bool autoReminder;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CreditSettingsModel({
    required this.id,
    required this.vendorId,
    required this.buyerId,
    this.creditLimit = 0,
    this.creditPeriodDays = 30,
    this.interestRate = 0,
    this.autoReminder = true,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Get available credit based on outstanding
  double getAvailableCredit(double outstandingAmount) {
    return creditLimit - outstandingAmount;
  }

  /// Check if credit limit exceeded
  bool isCreditLimitExceeded(double outstandingAmount) {
    return outstandingAmount > creditLimit;
  }

  /// Calculate interest on outstanding amount
  double calculateInterest(double outstandingAmount, int daysOverdue) {
    if (interestRate <= 0 || daysOverdue <= 0) return 0;
    // Simple interest calculation
    return outstandingAmount * (interestRate / 100) * (daysOverdue / 365);
  }

  factory CreditSettingsModel.fromJson(Map<String, dynamic> json) {
    return CreditSettingsModel(
      id: json['id'] as String,
      vendorId: json['vendor_id'] as String,
      buyerId: json['buyer_id'] as String,
      creditLimit: (json['credit_limit'] as num?)?.toDouble() ?? 0,
      creditPeriodDays: json['credit_period_days'] as int? ?? 30,
      interestRate: (json['interest_rate'] as num?)?.toDouble() ?? 0,
      autoReminder: json['auto_reminder'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      'credit_limit': creditLimit,
      'credit_period_days': creditPeriodDays,
      'interest_rate': interestRate,
      'auto_reminder': autoReminder,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  CreditSettingsModel copyWith({
    String? id,
    String? vendorId,
    String? buyerId,
    double? creditLimit,
    int? creditPeriodDays,
    double? interestRate,
    bool? autoReminder,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CreditSettingsModel(
      id: id ?? this.id,
      vendorId: vendorId ?? this.vendorId,
      buyerId: buyerId ?? this.buyerId,
      creditLimit: creditLimit ?? this.creditLimit,
      creditPeriodDays: creditPeriodDays ?? this.creditPeriodDays,
      interestRate: interestRate ?? this.interestRate,
      autoReminder: autoReminder ?? this.autoReminder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        vendorId,
        buyerId,
        creditLimit,
        creditPeriodDays,
        interestRate,
        autoReminder,
        createdAt,
        updatedAt,
      ];
}

/// Payment mode enum
enum PaymentMode {
  upi('upi'),
  cash('cash'),
  cheque('cheque'),
  bankTransfer('bank_transfer');

  final String value;
  const PaymentMode(this.value);

  static PaymentMode fromString(String value) {
    return PaymentMode.values.firstWhere(
      (mode) => mode.value == value,
      orElse: () => PaymentMode.cash,
    );
  }
}

/// Form validators for common fields
class Validators {
  /// Validate phone number (10 digits)
  static String? phone(String? value) {
    if (value == null || value.isEmpty) {
      return 'Phone number is required';
    }
    
    final cleaned = value.replaceAll(RegExp(r'[^\d]'), '');
    if (cleaned.length != 10) {
      return 'Phone number must be 10 digits';
    }
    
    return null;
  }

  /// Validate email
  static String? email(String? value) {
    if (value == null || value.isEmpty) {
      return null; // Email is optional in most cases
    }
    
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(value)) {
      return 'Enter a valid email address';
    }
    
    return null;
  }

  /// Validate GSTIN (15 characters)
  static String? gstin(String? value) {
    if (value == null || value.isEmpty) {
      return null; // GSTIN is optional
    }
    
    if (value.length != 15) {
      return 'GSTIN must be 15 characters';
    }
    
    final gstinRegex = RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z]{1}[A-Z\d]{1}[Z]{1}[A-Z\d]{1}$');
    if (!gstinRegex.hasMatch(value)) {
      return 'Enter a valid GSTIN';
    }
    
    return null;
  }

  /// Validate amount (positive number)
  static String? amount(String? value) {
    if (value == null || value.isEmpty) {
      return 'Amount is required';
    }
    
    final amount = double.tryParse(value);
    if (amount == null) {
      return 'Enter a valid number';
    }
    
    if (amount <= 0) {
      return 'Amount must be greater than 0';
    }
    
    return null;
  }

  /// Validate required field
  static String? required(String? value, {String fieldName = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  /// Validate minimum length
  static String? minLength(String? value, int length, {String fieldName = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    
    if (value.length < length) {
      return '$fieldName must be at least $length characters';
    }
    
    return null;
  }

  /// Validate maximum length
  static String? maxLength(String? value, int length, {String fieldName = 'This field'}) {
    if (value != null && value.length > length) {
      return '$fieldName must be at most $length characters';
    }
    return null;
  }

  /// Validate positive integer
  static String? positiveInt(String? value) {
    if (value == null || value.isEmpty) {
      return 'Value is required';
    }
    
    final number = int.tryParse(value);
    if (number == null) {
      return 'Enter a valid number';
    }
    
    if (number <= 0) {
      return 'Value must be greater than 0';
    }
    
    return null;
  }
}

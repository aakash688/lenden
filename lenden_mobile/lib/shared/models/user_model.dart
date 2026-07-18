import 'package:equatable/equatable.dart';

/// User role enum
enum UserRole {
  superAdmin('super_admin'),
  vendor('vendor'),
  buyer('buyer');

  final String value;
  const UserRole(this.value);

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (role) => role.value == value,
      orElse: () => UserRole.buyer,
    );
  }
}

/// User status enum
enum UserStatus {
  active('active'),
  pendingSetup('pending_setup'),
  suspended('suspended'),
  inactive('inactive'),
  banned('banned');

  final String value;
  const UserStatus(this.value);

  static UserStatus fromString(String value) {
    return UserStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => UserStatus.active,
    );
  }
}

/// User model
class UserModel extends Equatable {
  final String id;
  final String phone;
  final UserRole role;
  final UserStatus status;
  final String? businessName;
  final String? ownerName;
  final String? email;
  final String? gstin;
  final String? address;
  final String? city;
  final String? state;
  final String? profilePhotoUrl;
  final String? firebaseUid;
  final bool isProfileComplete;
  final bool isVendorProfileComplete;
  final String? vendorStatus; // null, 'pending', 'approved', 'rejected'
  final DateTime createdAt;
  final DateTime updatedAt;

  const UserModel({
    required this.id,
    required this.phone,
    required this.role,
    required this.status,
    this.businessName,
    this.ownerName,
    this.email,
    this.gstin,
    this.address,
    this.city,
    this.state,
    this.profilePhotoUrl,
    this.firebaseUid,
    this.isProfileComplete = false,
    this.isVendorProfileComplete = false,
    this.vendorStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Check if user is vendor
  bool get isVendor => role == UserRole.vendor;

  /// Check if user is buyer
  bool get isBuyer => role == UserRole.buyer;

  /// Check if user is admin
  bool get isAdmin => role == UserRole.superAdmin;

  /// Check if user is active
  bool get isActive => status == UserStatus.active;

  /// Check if user is suspended
  bool get isSuspended => status == UserStatus.suspended;

  /// Check if user needs to complete profile
  bool get needsProfileCompletion => !isProfileComplete && status == UserStatus.pendingSetup;

  /// Check if vendor needs to complete vendor profile
  bool get needsVendorProfileCompletion => isVendor && !isVendorProfileComplete;

  /// Check if user can access app features
  bool get canAccessApp => isProfileComplete;

  /// Check if user has pending vendor request
  bool get hasPendingVendorRequest => vendorStatus == 'pending';

  /// Check if user's vendor request was rejected
  bool get wasVendorRequestRejected => vendorStatus == 'rejected';

  /// Check if user can request vendor upgrade
  bool get canRequestVendorUpgrade => 
      !isVendor && 
      vendorStatus != 'pending' && 
      isProfileComplete;

  /// Get display name
  String get displayName {
    if (businessName != null && businessName!.isNotEmpty) {
      return businessName!;
    }
    if (ownerName != null && ownerName!.isNotEmpty) {
      return ownerName!;
    }
    return phone;
  }

  /// Create from JSON
  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      role: UserRole.fromString((json['role'] as String?) ?? 'buyer'),
      status: UserStatus.fromString((json['status'] as String?) ?? 'active'),
      businessName: json['business_name'] as String?,
      ownerName: json['owner_name'] as String?,
      email: json['email'] as String?,
      gstin: json['gstin'] as String?,
      address: json['address'] as String?,
      city: json['city'] as String?,
      state: json['state'] as String?,
      profilePhotoUrl: json['profile_photo_url'] as String?,
      firebaseUid: json['firebase_uid'] as String?,
      isProfileComplete: (json['is_profile_complete'] as bool?) ?? false,
      isVendorProfileComplete: (json['is_vendor_profile_complete'] as bool?) ?? false,
      vendorStatus: json['vendor_status'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : DateTime.now(),
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'phone': phone,
      'role': role.value,
      'status': status.value,
      'business_name': businessName,
      'owner_name': ownerName,
      'email': email,
      'gstin': gstin,
      'address': address,
      'city': city,
      'state': state,
      'profile_photo_url': profilePhotoUrl,
      'firebase_uid': firebaseUid,
      'is_profile_complete': isProfileComplete,
      'is_vendor_profile_complete': isVendorProfileComplete,
      'vendor_status': vendorStatus,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// Copy with
  UserModel copyWith({
    String? id,
    String? phone,
    UserRole? role,
    UserStatus? status,
    String? businessName,
    String? ownerName,
    String? email,
    String? gstin,
    String? address,
    String? city,
    String? state,
    String? profilePhotoUrl,
    String? firebaseUid,
    bool? isProfileComplete,
    bool? isVendorProfileComplete,
    String? vendorStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      status: status ?? this.status,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      email: email ?? this.email,
      gstin: gstin ?? this.gstin,
      address: address ?? this.address,
      city: city ?? this.city,
      state: state ?? this.state,
      profilePhotoUrl: profilePhotoUrl ?? this.profilePhotoUrl,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      isVendorProfileComplete: isVendorProfileComplete ?? this.isVendorProfileComplete,
      vendorStatus: vendorStatus ?? this.vendorStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        phone,
        role,
        status,
        businessName,
        ownerName,
        email,
        gstin,
        address,
        city,
        state,
        profilePhotoUrl,
        firebaseUid,
        isProfileComplete,
        isVendorProfileComplete,
        vendorStatus,
        createdAt,
        updatedAt,
      ];
}

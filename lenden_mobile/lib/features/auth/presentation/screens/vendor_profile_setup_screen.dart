import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/auth_provider.dart';
import '../../domain/home_screen.dart';

/// Mandatory Vendor Profile Setup Screen - Vendors MUST complete this after role upgrade
class VendorProfileSetupScreen extends ConsumerStatefulWidget {
  const VendorProfileSetupScreen({super.key});

  @override
  ConsumerState<VendorProfileSetupScreen> createState() => _VendorProfileSetupScreenState();
}

class _VendorProfileSetupScreenState extends ConsumerState<VendorProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _gstinController = TextEditingController();
  final _businessAddressController = TextEditingController();
  final _businessCityController = TextEditingController();
  final _businessStateController = TextEditingController();
  final _businessTypeController = TextEditingController();
  final _businessDescriptionController = TextEditingController();

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Helpful prompt when user is newly upgraded
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your account is upgraded to Vendor. Please complete your vendor profile to continue.'),
          backgroundColor: Colors.green,
        ),
      );
    });
    // Pre-fill business name from user profile if available
    final user = ref.read(authStateProvider).user;
    if (user?.businessName != null) {
      _businessNameController.text = user!.businessName!;
    }
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _gstinController.dispose();
    _businessAddressController.dispose();
    _businessCityController.dispose();
    _businessStateController.dispose();
    _businessTypeController.dispose();
    _businessDescriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveVendorProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final updates = {
        'business_name': _businessNameController.text.trim(),
        'gstin': _gstinController.text.trim().isEmpty 
            ? null 
            : _gstinController.text.trim(),
        'address': _businessAddressController.text.trim(),
        'city': _businessCityController.text.trim(),
        'state': _businessStateController.text.trim(),
        'business_type': _businessTypeController.text.trim(),
        'business_description': _businessDescriptionController.text.trim().isEmpty 
            ? null 
            : _businessDescriptionController.text.trim(),
        'is_vendor_profile_complete': true,
      };

      final success = await ref.read(authStateProvider.notifier).updateProfile(updates);

      if (!mounted) return;

      if (success) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        _showError('Failed to update vendor profile');
      }
    } catch (e) {
      if (!mounted) return;
      _showError('Error: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false, // Prevent back navigation
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Complete Vendor Profile',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          automaticallyImplyLeading: false,
          centerTitle: true,
          backgroundColor: Colors.green[700],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Congratulations badge
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.green[700]!, Colors.green[500]!],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified, color: Colors.white, size: 40),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Congratulations!',
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'You\'ve been upgraded to a Vendor account',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Required indicator
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.orange[200]!),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.orange[700]),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Complete your business details to access vendor features',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              color: Colors.orange[900],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Business Name (Required)
                  TextFormField(
                    controller: _businessNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Business Name *',
                      hintText: 'ABC Enterprises',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.store),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Business name is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Business Type (Required)
                  TextFormField(
                    controller: _businessTypeController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Business Type *',
                      hintText: 'Retailer, Wholesaler, Manufacturer, etc.',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.category),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Business type is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // GSTIN (Optional)
                  TextFormField(
                    controller: _gstinController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'GST Number (Optional)',
                      hintText: '27XXXXX1234X1ZX',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.receipt_long),
                      labelStyle: GoogleFonts.poppins(),
                      helperText: 'Enter GST number if registered',
                    ),
                    validator: (value) {
                      if (value != null && value.trim().isNotEmpty) {
                        if (value.trim().length != 15) {
                          return 'GST number must be 15 characters';
                        }
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Business Address (Required)
                  TextFormField(
                    controller: _businessAddressController,
                    textCapitalization: TextCapitalization.words,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Business Address *',
                      hintText: 'Shop No. 45, Main Market',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.location_on),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Business address is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // City (Required)
                  TextFormField(
                    controller: _businessCityController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'City *',
                      hintText: 'Mumbai',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.location_city),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'City is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // State (Required)
                  TextFormField(
                    controller: _businessStateController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'State *',
                      hintText: 'Maharashtra',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.map),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'State is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Business Description (Optional)
                  TextFormField(
                    controller: _businessDescriptionController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Business Description (Optional)',
                      hintText: 'Brief description of your business...',
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.description),
                      labelStyle: GoogleFonts.poppins(),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Continue Button
                  ElevatedButton(
                    onPressed: _isLoading ? null : _saveVendorProfile,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Colors.green[700],
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(
                            'Complete Setup & Start Selling',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),

                  // Info text
                  Text(
                    '* Required fields',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

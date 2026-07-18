import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Monitors internet connectivity status
class ConnectionMonitor {
  final _connectivity = Connectivity();
  final _controller = StreamController<bool>.broadcast();
  
  bool _isOnline = true;
  StreamSubscription? _subscription;

  Stream<bool> get onConnectivityChanged => _controller.stream;
  bool get isOnline => _isOnline;

  /// Initialize connection monitoring
  Future<void> initialize() async {
    // Check initial connectivity
    final result = await _connectivity.checkConnectivity();
    _isOnline = result.first != ConnectivityResult.none;
    
    // Listen for connectivity changes
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      final wasOnline = _isOnline;
      _isOnline = results.first != ConnectivityResult.none;
      
      if (wasOnline != _isOnline) {
        print('📡 Connectivity changed: ${_isOnline ? "ONLINE" : "OFFLINE"}');
        _controller.add(_isOnline);
      }
    });
  }

  /// Dispose resources
  void dispose() {
    _subscription?.cancel();
    _controller.close();
  }
}

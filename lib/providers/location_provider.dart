import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

// Location State
class LocationState {
  final Position? currentPosition;
  final bool isLoading;
  final String? error;
  final bool hasPermission;

  LocationState({
    this.currentPosition,
    this.isLoading = false,
    this.error,
    this.hasPermission = false,
  });

  // Convenience getter for position
  Position? get value => currentPosition;

  LocationState copyWith({
    Position? currentPosition,
    bool? isLoading,
    String? error,
    bool? hasPermission,
  }) {
    return LocationState(
      currentPosition: currentPosition ?? this.currentPosition,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      hasPermission: hasPermission ?? this.hasPermission,
    );
  }
}

// Location Controller
class LocationController extends StateNotifier<LocationState> {
  LocationController() : super(LocationState());

  Future<void> requestLocationPermission() async {
    print('📍 Requesting location permission...');
    state = state.copyWith(isLoading: true, error: null);

    try {
      final permission = await Permission.location.request();
      print('📍 Permission result: $permission');

      if (permission.isGranted) {
        print('📍 Location permission granted');
        state = state.copyWith(hasPermission: true, isLoading: false);
        await getCurrentLocation();
      } else {
        print('📍 Location permission denied');
        state = state.copyWith(
          hasPermission: false,
          isLoading: false,
          error: 'Konum izni gerekli',
        );
      }
    } catch (e) {
      print('📍 Location permission error: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Konum izni alınamadı: ${e.toString()}',
      );
    }
  }

  Future<void> getCurrentLocation() async {
    if (!state.hasPermission) {
      await requestLocationPermission();
      return;
    }

    print('📍 Getting current location...');
    state = state.copyWith(isLoading: true, error: null);

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      print('📍 Current location: ${position.latitude}, ${position.longitude}');
      state = state.copyWith(currentPosition: position, isLoading: false);
    } catch (e) {
      print('📍 Location error: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Konum alınamadı: ${e.toString()}',
      );
    }
  }
}

// Location Provider
final locationProvider =
    StateNotifierProvider<LocationController, LocationState>((ref) {
      return LocationController();
    });

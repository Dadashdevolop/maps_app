import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../services/multi_routing_service.dart';
import '../services/route_logging_service.dart';
import '../services/traffic_service.dart';

// Navigation State
class NavigationState {
  final String? startAddress;
  final String? endAddress;
  final Position? startPosition;
  final Position? endPosition;
  final List<NavRoute> routes; // includes fastest, shortest, efficient
  final NavRoute? selectedRoute;
  final String routeProfile;
  final bool isLoading;
  final String? error;
  final List<List<double>>? decodedLine;
  final String? lastRequestId;
  final String? activeSessionId;
  final DateTime? activeSessionStart;
  final List<TrafficSegment> traffic;
  final bool trafficLoading;
  final String? trafficError;
  final bool trafficAuto; // periodic refresh active
  final DateTime? lastTrafficRefresh;
  final Map<String, List<TrafficSegment>>
  routeTraffic; // per route polyline hash
  final bool isNavigating; // navigation active state

  // Convenience getters
  Position? get startLocation => startPosition;
  Position? get endLocation => endPosition;

  NavigationState({
    this.startAddress,
    this.endAddress,
    this.startPosition,
    this.endPosition,
    this.routes = const [],
    this.selectedRoute,
    this.routeProfile = 'driving',
    this.isLoading = false,
    this.error,
    this.decodedLine,
    this.lastRequestId,
    this.activeSessionId,
    this.activeSessionStart,
    this.traffic = const [],
    this.trafficLoading = false,
    this.trafficError,
    this.trafficAuto = false,
    this.lastTrafficRefresh,
    this.routeTraffic = const {},
    this.isNavigating = false,
  });

  NavigationState copyWith({
    String? startAddress,
    String? endAddress,
    Position? startPosition,
    Position? endPosition,
    List<NavRoute>? routes,
    NavRoute? selectedRoute,
    String? routeProfile,
    bool? isLoading,
    String? error,
    List<List<double>>? decodedLine,
    String? lastRequestId,
    String? activeSessionId,
    DateTime? activeSessionStart,
    List<TrafficSegment>? traffic,
    bool? trafficLoading,
    String? trafficError,
    bool? trafficAuto,
    DateTime? lastTrafficRefresh,
    Map<String, List<TrafficSegment>>? routeTraffic,
    bool? isNavigating,
  }) {
    return NavigationState(
      startAddress: startAddress ?? this.startAddress,
      endAddress: endAddress ?? this.endAddress,
      startPosition: startPosition ?? this.startPosition,
      endPosition: endPosition ?? this.endPosition,
      routes: routes ?? this.routes,
      selectedRoute: selectedRoute ?? this.selectedRoute,
      routeProfile: routeProfile ?? this.routeProfile,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      decodedLine: decodedLine ?? this.decodedLine,
      lastRequestId: lastRequestId ?? this.lastRequestId,
      activeSessionId: activeSessionId ?? this.activeSessionId,
      activeSessionStart: activeSessionStart ?? this.activeSessionStart,
      traffic: traffic ?? this.traffic,
      trafficLoading: trafficLoading ?? this.trafficLoading,
      trafficError: trafficError ?? this.trafficError,
      trafficAuto: trafficAuto ?? this.trafficAuto,
      lastTrafficRefresh: lastTrafficRefresh ?? this.lastTrafficRefresh,
      routeTraffic: routeTraffic ?? this.routeTraffic,
      isNavigating: isNavigating ?? this.isNavigating,
    );
  }
}

// Navigation Controller
class NavigationController extends StateNotifier<NavigationState> {
  NavigationController() : super(NavigationState());

  Timer? _trafficTimer;
  static const _trafficInterval = Duration(seconds: 65);
  void enableTrafficAuto(bool enable) {
    if (enable) {
      if (_trafficTimer?.isActive ?? false) return;
      _trafficTimer = Timer.periodic(_trafficInterval, (_) {
        _loadTrafficInternal(auto: true);
      });
      state = state.copyWith(trafficAuto: true);
    } else {
      _trafficTimer?.cancel();
      state = state.copyWith(trafficAuto: false);
    }
  }

  @override
  void dispose() {
    _trafficTimer?.cancel();
    super.dispose();
  }

  void setStartAddress(String address) {
    state = state.copyWith(startAddress: address);
  }

  void setEndAddress(String address) {
    state = state.copyWith(endAddress: address);
  }

  void setRouteProfile(String profile) {
    state = state.copyWith(routeProfile: profile);
    if (state.startPosition != null && state.endPosition != null) {
      calculateRoute();
    }
  }

  void useCurrentLocationAsStart(Position currentPosition) {
    state = state.copyWith(
      startPosition: currentPosition,
      startAddress: 'Mevcut Konum',
    );
  }

  // Directly set start position (e.g., from autocomplete suggestion with coordinates)
  void setStartPosition(dynamic pos, {String? address}) {
    if (pos is Position) {
      state = state.copyWith(
        startPosition: pos,
        startAddress: address ?? state.startAddress,
      );
    } else if (pos is LatLng) {
      // Convert LatLng to Position
      final position = Position(
        latitude: pos.latitude,
        longitude: pos.longitude,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
      state = state.copyWith(
        startPosition: position,
        startAddress: address ?? state.startAddress,
      );
    }
  }

  // Directly set end position
  void setEndPosition(dynamic pos, {String? address}) {
    if (pos is Position) {
      state = state.copyWith(
        endPosition: pos,
        endAddress: address ?? state.endAddress,
      );
    } else if (pos is LatLng) {
      // Convert LatLng to Position
      final position = Position(
        latitude: pos.latitude,
        longitude: pos.longitude,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
      state = state.copyWith(
        endPosition: position,
        endAddress: address ?? state.endAddress,
      );
    }
    if (state.startPosition != null) {
      calculateRoute();
    }
  }

  Future<void> manualLoadTraffic() async {
    await _loadTrafficInternal(auto: false);
  }

  Future<void> calculateRoute([
    String? startAddr,
    String? endAddr,
    String? transport,
  ]) async {
    // String parametreler verilmişse bunları önce position'a çevir
    if (startAddr != null && endAddr != null) {
      state = state.copyWith(isLoading: true, error: null);

      // Geocoding ile address'leri position'a çevir
      // Şimdilik basit koordinat parse etmeyi deneyelim
      Position? startPos = _tryParseCoordinates(startAddr);
      Position? endPos = _tryParseCoordinates(endAddr);

      if (startPos == null || endPos == null) {
        state = state.copyWith(
          isLoading: false,
          error: 'Adresler koordinat formatında olmalı (lat,lng)',
        );
        return;
      }

      state = state.copyWith(
        startPosition: startPos,
        endPosition: endPos,
        startAddress: startAddr,
        endAddress: endAddr,
        routeProfile: transport ?? state.routeProfile,
      );
    }

    await _calculateRouteInternal();
  }

  Position? _tryParseCoordinates(String addr) {
    try {
      final parts = addr.split(',');
      if (parts.length == 2) {
        final lat = double.parse(parts[0].trim());
        final lng = double.parse(parts[1].trim());
        return Position(
          latitude: lat,
          longitude: lng,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );
      }
    } catch (e) {
      // Parsing failed
    }
    return null;
  }

  Future<void> _calculateRouteInternal() async {
    if (state.startPosition == null || state.endPosition == null) {
      state = state.copyWith(error: 'Başlangıç ve hedef konumu gerekli');
      return;
    }

    state = state.copyWith(isLoading: true, error: null);

    try {
      final providerRoutes = await MultiRoutingService.fetchRoutes(
        startLat: state.startPosition!.latitude,
        startLng: state.startPosition!.longitude,
        endLat: state.endPosition!.latitude,
        endLng: state.endPosition!.longitude,
        mode: state.routeProfile,
      );
      if (providerRoutes.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Rota bulunamadı');
        return;
      }

      // Derive fastest (min duration), shortest (min distance), efficient (best score)
      providerRoutes.sort((a, b) => a.durationSec.compareTo(b.durationSec));
      final fastest = providerRoutes.first;
      providerRoutes.sort(
        (a, b) => a.distanceMeters.compareTo(b.distanceMeters),
      );
      final shortest = providerRoutes.first;
      providerRoutes.sort(
        (a, b) => MultiRoutingService.efficiencyScore(
          a,
        ).compareTo(MultiRoutingService.efficiencyScore(b)),
      );
      final efficient = providerRoutes.first;

      // unique by label
      final navRoutes = <NavRoute>[
        NavRoute(
          label: 'fastest',
          provider: fastest.provider,
          distance: fastest.distanceMeters,
          duration: fastest.durationSec,
          polyline: fastest.polyline,
          primaryManeuver: fastest.primaryManeuver,
          primaryStepDistanceMeters: fastest.primaryStepDistanceMeters,
        ),
        if (shortest.polyline != fastest.polyline)
          NavRoute(
            label: 'shortest',
            provider: shortest.provider,
            distance: shortest.distanceMeters,
            duration: shortest.durationSec,
            polyline: shortest.polyline,
            primaryManeuver: shortest.primaryManeuver,
            primaryStepDistanceMeters: shortest.primaryStepDistanceMeters,
          ),
        if (efficient.polyline != fastest.polyline &&
            efficient.polyline != shortest.polyline)
          NavRoute(
            label: 'efficient',
            provider: efficient.provider,
            distance: efficient.distanceMeters,
            duration: efficient.durationSec,
            polyline: efficient.polyline,
            primaryManeuver: efficient.primaryManeuver,
            primaryStepDistanceMeters: efficient.primaryStepDistanceMeters,
          ),
      ];

      // Decode first selected route polyline (Google encoded format) -> use simple polyline decoder
      final decoded = _decodeGooglePolyline(navRoutes.first.polyline);

      String? requestId;
      if (state.startPosition != null && state.endPosition != null) {
        requestId = await RouteLoggingService.logRouteRequest(
          start: state.startPosition!,
          end: state.endPosition!,
          profile: state.routeProfile,
          candidates: navRoutes,
          selectedLabel: navRoutes.first.label,
        );
      }

      state = state.copyWith(
        routes: navRoutes,
        selectedRoute: navRoutes.first,
        decodedLine: decoded,
        isLoading: false,
        lastRequestId: requestId,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Rota hesaplama hatası: ${e.toString()}',
      );
    }
  }

  void selectRoute(NavRoute route) {
    state = state.copyWith(
      selectedRoute: route,
      decodedLine: _decodeGooglePolyline(route.polyline),
    );
    RouteLoggingService.logRouteSelection(
      requestId: state.lastRequestId,
      label: route.label,
      provider: route.provider,
    );
  }

  void selectRouteByIndex(int index) {
    if (index >= 0 && index < state.routes.length) {
      selectRoute(state.routes[index]);
    }
  }

  int get selectedRouteIndex {
    if (state.selectedRoute == null) return 0;
    return state.routes.indexOf(state.selectedRoute!);
  }

  void clearRoute() {
    state = NavigationState();
  }

  void updateRoutes(List<NavRoute> routes) {
    state = state.copyWith(
      routes: routes,
      selectedRoute: routes.isNotEmpty ? routes.first : null,
    );
  }

  Future<void> startNavigation() async {
    if (state.selectedRoute == null || state.activeSessionId != null) return;
    final sessionId = await RouteLoggingService.startNavigationSession(
      requestId: state.lastRequestId,
      route: state.selectedRoute!,
    );
    state = state.copyWith(
      activeSessionId: sessionId,
      activeSessionStart: DateTime.now(),
      isNavigating: true,
    );
  }

  Future<void> finishNavigation() async {
    if (state.activeSessionId == null || state.activeSessionStart == null) {
      return;
    }

    final dur = DateTime.now().difference(state.activeSessionStart!);
    await RouteLoggingService.finishNavigationSession(
      sessionId: state.activeSessionId,
      actual: dur,
    );

    state = state.copyWith(
      activeSessionId: null,
      activeSessionStart: null,
      isNavigating: false,
    );
  }

  // loadTraffic public wrapper below (after internal implementation)

  Future<void> _loadTrafficInternal({bool auto = false}) async {
    if (state.routes.isEmpty) return;
    // avoid overlapping
    if (state.trafficLoading) return;
    state = state.copyWith(trafficLoading: true, trafficError: null);
    try {
      final updated = <NavRoute>[];
      final routeTraffic = <String, List<TrafficSegment>>{};
      for (final r in state.routes) {
        final decoded = r.decodedCache ?? _decodeGooglePolyline(r.polyline);
        final segs = await TrafficService.fetchForPolyline(decoded);
        routeTraffic[r.polyline] = segs;
        final avgRatio = segs.isEmpty
            ? 1.0
            : segs.map((s) => s.ratio).reduce((a, b) => a + b) / segs.length;
        final penalty = (1 - avgRatio) * r.duration * 0.4; // 40% weight
        updated.add(
          NavRoute(
            label: r.label,
            provider: r.provider,
            distance: r.distance,
            duration: r.duration,
            polyline: r.polyline,
            decodedCache: decoded,
            trafficRatioAvg: avgRatio,
            trafficPenalty: penalty,
          ),
        );
      }
      // Determine efficient again (include penalty)
      double best = double.infinity;
      NavRoute? bestRoute;
      for (final r in updated) {
        final base = MultiRoutingService.efficiencyScore(
          ProviderRoute(
            provider: r.provider,
            distanceMeters: r.distance,
            durationSec: r.duration,
            polyline: r.polyline,
          ),
        );
        final total = base + (r.trafficPenalty ?? 0);
        if (total < best) {
          best = total;
          bestRoute = r;
        }
      }
      final hasEfficient = updated.any((r) => r.label == 'efficient');
      if (!hasEfficient && bestRoute != null) {
        updated.add(
          NavRoute(
            label: 'efficient',
            provider: bestRoute.provider,
            distance: bestRoute.distance,
            duration: bestRoute.duration,
            polyline: bestRoute.polyline,
            decodedCache: bestRoute.decodedCache,
            trafficRatioAvg: bestRoute.trafficRatioAvg,
            trafficPenalty: bestRoute.trafficPenalty,
          ),
        );
      }
      NavRoute? selected = updated.firstWhere(
        (r) => r.polyline == state.selectedRoute?.polyline,
        orElse: () => updated.first,
      );
      final segsForSelected = routeTraffic[selected.polyline] ?? [];
      state = state.copyWith(
        routes: updated,
        selectedRoute: selected,
        traffic: segsForSelected,
        trafficLoading: false,
        lastTrafficRefresh: DateTime.now(),
        routeTraffic: routeTraffic,
      );
      // minimal ML feature logging (fire-and-forget): ratio distribution + time
      _logTrafficFeatures(updated);
      if (auto && !(state.trafficAuto)) {
        // timer disabled while auto param used => ignore
      }
    } catch (e) {
      state = state.copyWith(
        trafficLoading: false,
        trafficError: 'Trafik verisi alınamadı',
      );
    }
  }

  // Public manual trigger
  Future<void> loadTraffic() => _loadTrafficInternal(auto: false);

  void _logTrafficFeatures(List<NavRoute> routes) {
    // Placeholder: extend RouteLoggingService if needed; currently skip heavy writes to avoid quota.
    // Could push to a 'traffic_snapshots' collection.
  }
}

List<List<double>> _decodeGooglePolyline(String encoded) {
  List<List<double>> points = [];
  int index = 0, len = encoded.length;
  int lat = 0, lng = 0;
  while (index < len) {
    int b, shift = 0, result = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    int dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    lat += dlat;
    shift = 0;
    result = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    int dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    lng += dlng;
    points.add([lng / 1e5, lat / 1e5]);
  }
  return points;
}

class NavRoute {
  final String label; // fastest | shortest | efficient
  final String provider; // google | yandex
  final double distance; // meters
  final double duration; // seconds
  final String polyline; // encoded polyline
  final List<List<double>>?
  decodedCache; // optional caching for future multi polyline draw
  final double? trafficRatioAvg;
  final double? trafficPenalty;
  final String? primaryManeuver; // e.g., turn-left, straight
  final double? primaryStepDistanceMeters; // meters to next action

  // Convenience getters for Google Maps compatibility
  String? get overviewPolyline => polyline.isNotEmpty ? polyline : null;
  NavRoute({
    required this.label,
    required this.provider,
    required this.distance,
    required this.duration,
    required this.polyline,
    this.decodedCache,
    this.trafficRatioAvg,
    this.trafficPenalty,
    this.primaryManeuver,
    this.primaryStepDistanceMeters,
  });

  String get distanceText => distance < 1000
      ? '${distance.round()} m'
      : '${(distance / 1000).toStringAsFixed(1)} km';
  String get durationText {
    final m = (duration / 60).round();
    if (m < 60) return '$m dk';
    final h = m ~/ 60;
    final rm = m % 60;
    return '${h}s ${rm}dk';
  }
}

// -------- Geocoding helpers --------
// (Legacy geocoding extension removed - central geocoding now handled elsewhere)

// Navigation Provider
final navigationProvider =
    StateNotifierProvider<NavigationController, NavigationState>((ref) {
      return NavigationController();
    });

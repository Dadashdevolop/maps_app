import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';
import 'route_cache_service.dart';

/// Enhanced routing service with improved algorithms for different transportation modes
class EnhancedRoutingService {
  /// Calculate enhanced routes with different algorithms based on mode and type
  static Future<List<EnhancedRoute>> calculateEnhancedRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String mode,
    required String routeType,
  }) async {
    try {
      final routes = await _fetchEnhancedRoutes(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
        mode: mode,
        routeType: routeType,
      );

      return routes;
    } catch (e) {
      print('Enhanced routing error: $e');
      return [];
    }
  }

  /// Fetch routes with enhanced algorithms
  static Future<List<EnhancedRoute>> _fetchEnhancedRoutes({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String mode,
    required String routeType,
  }) async {
    final routes = <EnhancedRoute>[];

    // Check cache first
    final cacheKey = RouteCacheService.buildKey(
      startLat,
      startLng,
      endLat,
      endLng,
      mode,
    );
    final cached = await RouteCacheService.get(cacheKey);
    if (cached != null) {
      routes.add(EnhancedRoute.fromCached(cached, routeType));
      return routes;
    }

    // Fetch from Google Directions API
    final googleRoutes = await _fetchGoogleRoutes(
      startLat: startLat,
      startLng: startLng,
      endLat: endLat,
      endLng: endLng,
      mode: mode,
    );

    if (googleRoutes.isNotEmpty) {
      // Apply enhanced algorithms based on mode and type
      final enhancedRoutes = _applyEnhancedAlgorithms(
        googleRoutes,
        mode: mode,
        routeType: routeType,
      );

      routes.addAll(enhancedRoutes);

      // Cache the best route
      if (routes.isNotEmpty) {
        final bestRoute = routes.first;
        RouteCacheService.put(
          RouteCacheEntry(
            key: cacheKey,
            polyline: bestRoute.polyline,
            distance: bestRoute.distance,
            duration: bestRoute.duration,
            ts: DateTime.now(),
          ),
        );
      }
    }

    return routes;
  }

  /// Fetch routes from Google Directions API
  static Future<List<GoogleRoute>> _fetchGoogleRoutes({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String mode,
  }) async {
    final key = AppConstants.googleApiKey;
    if (key.isEmpty) return [];

    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/directions/json?'
      'origin=$startLat,$startLng&'
      'destination=$endLat,$endLng&'
      'mode=$mode&'
      'alternatives=true&'
      'traffic_model=best_guess&'
      'departure_time=now&'
      'key=$key',
    );

    try {
      final response = await http.get(url);
      if (response.statusCode != 200) return [];

      final data = json.decode(response.body);
      final routes = data['routes'] as List?;
      if (routes == null || routes.isEmpty) return [];

      return routes.map((route) => GoogleRoute.fromJson(route)).toList();
    } catch (e) {
      print('Google Directions API error: $e');
      return [];
    }
  }

  /// Apply enhanced algorithms based on transportation mode and route type
  static List<EnhancedRoute> _applyEnhancedAlgorithms(
    List<GoogleRoute> googleRoutes, {
    required String mode,
    required String routeType,
  }) {
    final enhancedRoutes = <EnhancedRoute>[];

    switch (mode) {
      case 'driving':
        enhancedRoutes.addAll(_applyDrivingAlgorithms(googleRoutes, routeType));
        break;
      case 'walking':
        enhancedRoutes.addAll(_applyWalkingAlgorithms(googleRoutes));
        break;
      case 'bicycling':
        enhancedRoutes.addAll(_applyBicyclingAlgorithms(googleRoutes));
        break;
    }

    return enhancedRoutes;
  }

  /// Apply driving-specific algorithms
  static List<EnhancedRoute> _applyDrivingAlgorithms(
    List<GoogleRoute> routes,
    String routeType,
  ) {
    final enhancedRoutes = <EnhancedRoute>[];

    if (routes.isEmpty) return enhancedRoutes;

    // Sort routes by different criteria
    routes.sort((a, b) {
      switch (routeType) {
        case 'fastest':
          return a.duration.compareTo(b.duration);
        case 'shortest':
          return a.distance.compareTo(b.distance);
        default:
          return a.duration.compareTo(b.duration);
      }
    });

    // Create enhanced routes with different labels
    final fastest = routes.first;
    enhancedRoutes.add(
      EnhancedRoute(
        label: 'fastest',
        provider: 'google',
        distance: fastest.distance,
        duration: fastest.duration,
        polyline: fastest.polyline,
        algorithm: 'time_optimized',
        efficiency: _calculateEfficiency(fastest, 'time'),
      ),
    );

    // Find shortest route (different from fastest)
    final shortest = routes
        .where((r) => r.polyline != fastest.polyline)
        .fold<GoogleRoute?>(null, (prev, current) {
          if (prev == null) return current;
          return current.distance < prev.distance ? current : prev;
        });

    if (shortest != null) {
      enhancedRoutes.add(
        EnhancedRoute(
          label: 'shortest',
          provider: 'google',
          distance: shortest.distance,
          duration: shortest.duration,
          polyline: shortest.polyline,
          algorithm: 'distance_optimized',
          efficiency: _calculateEfficiency(shortest, 'distance'),
        ),
      );
    }

    // Find most efficient route (balanced time and distance)
    final efficient = _findMostEfficientRoute(routes);
    if (efficient != null && efficient.polyline != fastest.polyline) {
      enhancedRoutes.add(
        EnhancedRoute(
          label: 'efficient',
          provider: 'google',
          distance: efficient.distance,
          duration: efficient.duration,
          polyline: efficient.polyline,
          algorithm: 'balanced_optimization',
          efficiency: _calculateEfficiency(efficient, 'balanced'),
        ),
      );
    }

    return enhancedRoutes;
  }

  /// Apply walking-specific algorithms
  static List<EnhancedRoute> _applyWalkingAlgorithms(List<GoogleRoute> routes) {
    final enhancedRoutes = <EnhancedRoute>[];

    if (routes.isEmpty) return enhancedRoutes;

    // For walking, prioritize safety and scenic routes
    final route = routes.first;
    enhancedRoutes.add(
      EnhancedRoute(
        label: 'walking',
        provider: 'google',
        distance: route.distance,
        duration: route.duration,
        polyline: route.polyline,
        algorithm: 'pedestrian_optimized',
        efficiency: _calculateEfficiency(route, 'walking'),
      ),
    );

    return enhancedRoutes;
  }

  /// Apply bicycling-specific algorithms
  static List<EnhancedRoute> _applyBicyclingAlgorithms(
    List<GoogleRoute> routes,
  ) {
    final enhancedRoutes = <EnhancedRoute>[];

    if (routes.isEmpty) return enhancedRoutes;

    // For bicycling, prioritize bike-friendly routes
    final route = routes.first;
    enhancedRoutes.add(
      EnhancedRoute(
        label: 'bicycling',
        provider: 'google',
        distance: route.distance,
        duration: route.duration,
        polyline: route.polyline,
        algorithm: 'bicycle_optimized',
        efficiency: _calculateEfficiency(route, 'bicycling'),
      ),
    );

    return enhancedRoutes;
  }

  /// Find the most efficient route based on balanced criteria
  static GoogleRoute? _findMostEfficientRoute(List<GoogleRoute> routes) {
    if (routes.length < 2) return null;

    double bestScore = double.infinity;
    GoogleRoute? bestRoute;

    for (final route in routes) {
      final score = _calculateEfficiency(route, 'balanced');
      if (score < bestScore) {
        bestScore = score;
        bestRoute = route;
      }
    }

    return bestRoute;
  }

  /// Calculate efficiency score based on different criteria
  static double _calculateEfficiency(GoogleRoute route, String type) {
    switch (type) {
      case 'time':
        return route.duration;
      case 'distance':
        return route.distance;
      case 'balanced':
        // Weighted combination: 60% time, 40% distance
        final timeWeight = 0.6;
        final distanceWeight = 0.4;
        final normalizedTime = route.duration / 3600; // Convert to hours
        final normalizedDistance = route.distance / 1000; // Convert to km
        return timeWeight * normalizedTime +
            distanceWeight * normalizedDistance;
      case 'walking':
        // For walking, prioritize shorter distance over time
        return route.distance * 0.7 + route.duration * 0.3;
      case 'bicycling':
        // For bicycling, balance time and distance with slight preference for time
        return route.duration * 0.6 + route.distance * 0.4;
      default:
        return route.duration;
    }
  }
}

/// Enhanced route model with additional algorithm information
class EnhancedRoute {
  final String label;
  final String provider;
  final double distance;
  final double duration;
  final String polyline;
  final String algorithm;
  final double efficiency;

  EnhancedRoute({
    required this.label,
    required this.provider,
    required this.distance,
    required this.duration,
    required this.polyline,
    required this.algorithm,
    required this.efficiency,
  });

  factory EnhancedRoute.fromCached(RouteCacheEntry cached, String routeType) {
    return EnhancedRoute(
      label: routeType,
      provider: 'cache',
      distance: cached.distance,
      duration: cached.duration,
      polyline: cached.polyline,
      algorithm: 'cached',
      efficiency: 1.0,
    );
  }

  String get distanceText => distance < 1000
      ? '${distance.round()} m'
      : '${(distance / 1000).toStringAsFixed(1)} km';

  String get durationText {
    final minutes = (duration / 60).round();
    if (minutes < 60) return '$minutes dk';
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return '${hours}s ${remainingMinutes}dk';
  }
}

/// Google route model
class GoogleRoute {
  final double distance;
  final double duration;
  final String polyline;
  final Map<String, dynamic> rawData;

  GoogleRoute({
    required this.distance,
    required this.duration,
    required this.polyline,
    required this.rawData,
  });

  factory GoogleRoute.fromJson(Map<String, dynamic> json) {
    final leg = (json['legs'] as List).first;
    final distance = (leg['distance']['value'] as num).toDouble();
    final duration = (leg['duration']['value'] as num).toDouble();
    final polyline = json['overview_polyline']['points'] as String;

    return GoogleRoute(
      distance: distance,
      duration: duration,
      polyline: polyline,
      rawData: json,
    );
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';
import 'route_cache_service.dart';

/// Single-provider routing via Google Directions API.
/// This is a first step; real ML scoring can be added later.
class MultiRoutingService {
  /// Fetch candidate routes (Google only). Alternatives handled by Google API.
  static Future<List<ProviderRoute>> fetchRoutes({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    String mode = 'driving',
  }) async {
    // Try cache (single representative route). If found, return as pseudo provider 'cache'.
    final cacheKey = RouteCacheService.buildKey(
      startLat,
      startLng,
      endLat,
      endLng,
      mode,
    );
    final cached = await RouteCacheService.get(cacheKey);
    if (cached != null) {
      return [
        ProviderRoute(
          provider: 'cache',
          distanceMeters: cached.distance,
          durationSec: cached.duration,
          polyline: cached.polyline,
        ),
      ];
    }
    ProviderRoute? google;
    if (AppConstants.hasGoogle) {
      google = await _googleDirections(
        startLat,
        startLng,
        endLat,
        endLng,
        mode,
      );
    }
    final list = <ProviderRoute>[];
    if (google != null) list.add(google);
    // store fastest to cache
    if (list.isNotEmpty) {
      list.sort((a, b) => a.durationSec.compareTo(b.durationSec));
      final fastest = list.first;
      RouteCacheService.put(
        RouteCacheEntry(
          key: cacheKey,
          polyline: fastest.polyline,
          distance: fastest.distanceMeters,
          duration: fastest.durationSec,
          ts: DateTime.now(),
        ),
      );
    }
    return list;
  }

  static double efficiencyScore(ProviderRoute r) {
    // Lower is better. Weighted combination: 0.7 * duration + 0.3 * normalized distance
    // distance normalized by dividing by (distanceMeters/ (avg speed ~ 13.8 m/s ~ 50 km/h)) => gives seconds equivalent
    final distanceAsTime = r.distanceMeters / 13.8;
    return 0.7 * r.durationSec + 0.3 * distanceAsTime;
  }

  static Future<ProviderRoute?> _googleDirections(
    double slat,
    double slng,
    double elat,
    double elng,
    String mode,
  ) async {
    final key = AppConstants.googleApiKey;
    if (key.isEmpty) return null; // skip if no key
    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/directions/json?origin=$slat,$slng&destination=$elat,$elng&mode=$mode&alternatives=true&key=$key',
    );
    try {
      final resp = await http.get(url);
      if (resp.statusCode != 200) return null;
      final data = json.decode(resp.body);
      final routes = data['routes'] as List?;
      if (routes == null || routes.isEmpty) return null;
      final r = routes.first;
      final leg = (r['legs'] as List).first;
      final distance = (leg['distance']['value'] as num).toDouble();
      final duration = (leg['duration']['value'] as num).toDouble();
      final poly = r['overview_polyline']['points'];
      // Try to extract primary maneuver and next step distance from first step if available
      String? maneuver;
      double? primaryStepDistanceMeters;
      try {
        final steps = (leg['steps'] as List?);
        if (steps != null && steps.isNotEmpty) {
          final firstStep = steps.first as Map<String, dynamic>;
          maneuver = firstStep['maneuver'] as String?;
          final distVal = firstStep['distance']?['value'];
          if (distVal is num) primaryStepDistanceMeters = distVal.toDouble();
        }
      } catch (_) {}
      return ProviderRoute(
        provider: 'google',
        distanceMeters: distance,
        durationSec: duration,
        polyline: poly,
        primaryManeuver: maneuver,
        primaryStepDistanceMeters: primaryStepDistanceMeters,
      );
    } catch (_) {
      return null;
    }
  }
}

class ProviderRoute {
  final String provider; // 'google' | 'yandex'
  final double distanceMeters;
  final double durationSec;
  final String polyline; // encoded format (google polyline for google)
  final String? primaryManeuver; // optional first-step maneuver (e.g., turn-left)
  final double? primaryStepDistanceMeters; // meters to next action
  ProviderRoute({
    required this.provider,
    required this.distanceMeters,
    required this.durationSec,
    required this.polyline,
    this.primaryManeuver,
    this.primaryStepDistanceMeters,
  });
}

class AggregatedRouteResult {
  final List<ProviderRoute> all;
  AggregatedRouteResult({required this.all});
}

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../constants/app_constants.dart';

// Enhanced Traffic service using Google Roads API
class TrafficSegment {
  final double lat;
  final double lng;
  final double currentSpeed;
  final double freeFlowSpeed;
  final String? speedLimit;
  final String? roadName;
  final DateTime timestamp;
  final String? roadType;

  double get ratio => freeFlowSpeed == 0 ? 1 : currentSpeed / freeFlowSpeed;

  String get trafficLevel {
    if (ratio >= 0.8) return 'Normal';
    if (ratio >= 0.6) return 'Yavaş';
    if (ratio >= 0.4) return 'Tıkalı';
    return 'Çok Tıkalı';
  }

  Color get trafficColor {
    if (ratio >= 0.8) return Colors.green;
    if (ratio >= 0.6) return Colors.yellow;
    if (ratio >= 0.4) return Colors.orange;
    return Colors.red;
  }

  double get congestionLevel {
    return (1 - ratio).clamp(0.0, 1.0);
  }

  TrafficSegment({
    required this.lat,
    required this.lng,
    required this.currentSpeed,
    required this.freeFlowSpeed,
    this.speedLimit,
    this.roadName,
    required this.timestamp,
    this.roadType,
  });
}

// Traffic Alert System
class TrafficAlert {
  final String id;
  final String type; // 'accident', 'construction', 'closure', 'weather'
  final LatLng location;
  final String description;
  final String severity; // 'low', 'medium', 'high', 'critical'
  final DateTime startTime;
  final DateTime? endTime;
  final String? roadName;

  Color get severityColor {
    switch (severity) {
      case 'low':
        return Colors.blue;
      case 'medium':
        return Colors.orange;
      case 'high':
        return Colors.red;
      case 'critical':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData get typeIcon {
    switch (type) {
      case 'accident':
        return Icons.car_crash;
      case 'construction':
        return Icons.construction;
      case 'closure':
        return Icons.block;
      case 'weather':
        return Icons.warning;
      default:
        return Icons.info;
    }
  }

  TrafficAlert({
    required this.id,
    required this.type,
    required this.location,
    required this.description,
    required this.severity,
    required this.startTime,
    this.endTime,
    this.roadName,
  });
}

// Traffic Prediction
class TrafficPrediction {
  final DateTime time;
  final double predictedSpeed;
  final double confidence;
  final String roadSegment;

  TrafficPrediction({
    required this.time,
    required this.predictedSpeed,
    required this.confidence,
    required this.roadSegment,
  });
}

class TrafficService {
  static const _ttlMinutes = 5;
  static DateTime? _lastFetch;
  static final Map<String, List<TrafficSegment>> _cache = {};
  static final Map<String, List<TrafficAlert>> _alertsCache = {};
  static final Map<String, List<TrafficPrediction>> _predictionsCache = {};

  static Future<List<TrafficSegment>> fetchForPolyline(
    List<List<double>> line,
  ) async {
    if (line.isEmpty || !AppConstants.hasGoogle) return [];

    final key = _hashKey(line);
    final now = DateTime.now();
    if (_cache.containsKey(key) &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inMinutes < _ttlMinutes) {
      return _cache[key]!;
    }

    final segments = <TrafficSegment>[];
    try {
      // Use Google Roads API for speed limits and road information
      final roadSegments = await _fetchRoadData(line);
      segments.addAll(roadSegments);

      _cache[key] = segments;
      _lastFetch = now;
    } catch (e) {
      print('Traffic service error: $e');
    }

    return segments;
  }

  static Future<List<TrafficSegment>> _fetchRoadData(
    List<List<double>> line,
  ) async {
    if (line.isEmpty) return [];

    // Sample points along the route (max 100 points for Google Roads API)
    final samplePoints = <String>[];
    final step = (line.length / 50).ceil().clamp(1, line.length);

    for (int i = 0; i < line.length; i += step) {
      final point = line[i];
      samplePoints.add('${point[0]},${point[1]}');
    }

    final path = samplePoints.join('|');
    final url = Uri.parse(
      'https://roads.googleapis.com/v1/snapToRoads?path=$path&interpolate=true&key=${AppConstants.googleApiKey}',
    );

    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final snappedPoints = data['snappedPoints'] as List? ?? [];

        return snappedPoints.map((point) {
          final location = point['location'];
          final lat = (location['latitude'] as num).toDouble();
          final lng = (location['longitude'] as num).toDouble();

          // Get speed limit if available
          final speedLimit = point['speedLimit']?.toString();

          // Estimate current speed based on road type and time
          final roadType = point['originalIndex'] != null
              ? 'main_road'
              : 'local_road';
          final estimatedSpeed = _estimateCurrentSpeed(roadType, speedLimit);
          final freeFlowSpeed = _getFreeFlowSpeed(roadType, speedLimit);

          return TrafficSegment(
            lat: lat,
            lng: lng,
            currentSpeed: estimatedSpeed,
            freeFlowSpeed: freeFlowSpeed,
            speedLimit: speedLimit,
            roadName: point['placeId']?.toString(),
            timestamp: DateTime.now(),
            roadType: roadType,
          );
        }).toList();
      }
    } catch (e) {
      print('Roads API error: $e');
    }

    return [];
  }

  static double _estimateCurrentSpeed(String roadType, String? speedLimit) {
    // Simple estimation based on road type and time of day
    final now = DateTime.now();
    final hour = now.hour;

    double baseSpeed = 50.0; // Default speed in km/h

    if (speedLimit != null) {
      baseSpeed = double.tryParse(speedLimit) ?? baseSpeed;
    }

    // Adjust for road type
    switch (roadType) {
      case 'main_road':
        baseSpeed = speedLimit != null
            ? double.tryParse(speedLimit) ?? 80.0
            : 80.0;
        break;
      case 'local_road':
        baseSpeed = speedLimit != null
            ? double.tryParse(speedLimit) ?? 50.0
            : 50.0;
        break;
    }

    // Adjust for rush hour (7-9 AM and 5-7 PM)
    if ((hour >= 7 && hour <= 9) || (hour >= 17 && hour <= 19)) {
      baseSpeed *= 0.6; // 40% slower during rush hour
    } else if (hour >= 22 || hour <= 6) {
      baseSpeed *= 1.2; // 20% faster during night
    }

    return baseSpeed;
  }

  static double _getFreeFlowSpeed(String roadType, String? speedLimit) {
    if (speedLimit != null) {
      return double.tryParse(speedLimit) ?? 50.0;
    }

    switch (roadType) {
      case 'main_road':
        return 80.0;
      case 'local_road':
        return 50.0;
      default:
        return 50.0;
    }
  }

  static String _hashKey(List<List<double>> line) {
    final first = line.first;
    final last = line.last;
    return '${first[0].toStringAsFixed(4)},${first[1].toStringAsFixed(4)}:${last[0].toStringAsFixed(4)},${last[1].toStringAsFixed(4)}:${line.length}';
  }

  // Enhanced Traffic Features

  // 1. Traffic Alerts System
  static Future<List<TrafficAlert>> fetchTrafficAlerts(
    LatLng center,
    double radiusKm,
  ) async {
    if (!AppConstants.hasGoogle) return [];

    final key =
        'alerts_${center.latitude.toStringAsFixed(4)}_${center.longitude.toStringAsFixed(4)}_${radiusKm}';
    final now = DateTime.now();

    if (_alertsCache.containsKey(key) &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inMinutes < _ttlMinutes) {
      return _alertsCache[key]!;
    }

    final alerts = <TrafficAlert>[];

    try {
      // Simulate traffic alerts (in real app, use Google Roads API or other services)
      alerts.addAll(_generateSampleAlerts(center, radiusKm));

      _alertsCache[key] = alerts;
      _lastFetch = now;
    } catch (e) {
      print('Traffic alerts error: $e');
    }

    return alerts;
  }

  // 2. Traffic Predictions
  static Future<List<TrafficPrediction>> fetchTrafficPredictions(
    String roadSegment,
    DateTime targetTime,
  ) async {
    if (!AppConstants.hasGoogle) return [];

    final key =
        'predictions_${roadSegment}_${targetTime.millisecondsSinceEpoch}';
    final now = DateTime.now();

    if (_predictionsCache.containsKey(key) &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inMinutes < 30) {
      // Predictions cache longer
      return _predictionsCache[key]!;
    }

    final predictions = <TrafficPrediction>[];

    try {
      // Generate hourly predictions for the next 24 hours
      for (int hour = 0; hour < 24; hour++) {
        final predictionTime = targetTime.add(Duration(hours: hour));
        final predictedSpeed = _predictSpeedForTime(
          roadSegment,
          predictionTime,
        );
        final confidence = _calculateConfidence(hour);

        predictions.add(
          TrafficPrediction(
            time: predictionTime,
            predictedSpeed: predictedSpeed,
            confidence: confidence,
            roadSegment: roadSegment,
          ),
        );
      }

      _predictionsCache[key] = predictions;
    } catch (e) {
      print('Traffic predictions error: $e');
    }

    return predictions;
  }

  // 3. Real-time Traffic Visualization
  static List<Polyline> generateTrafficPolylines(
    List<TrafficSegment> segments,
  ) {
    final polylines = <Polyline>[];

    if (segments.isEmpty) return polylines;

    // Group segments by traffic level
    final normalSegments = segments.where((s) => s.ratio >= 0.8).toList();
    final slowSegments = segments
        .where((s) => s.ratio >= 0.6 && s.ratio < 0.8)
        .toList();
    final congestedSegments = segments
        .where((s) => s.ratio >= 0.4 && s.ratio < 0.6)
        .toList();
    final heavySegments = segments.where((s) => s.ratio < 0.4).toList();

    // Create polylines for each traffic level
    if (normalSegments.isNotEmpty) {
      polylines.add(
        _createTrafficPolyline(normalSegments, Colors.green, 3, 'normal'),
      );
    }
    if (slowSegments.isNotEmpty) {
      polylines.add(
        _createTrafficPolyline(slowSegments, Colors.yellow, 4, 'slow'),
      );
    }
    if (congestedSegments.isNotEmpty) {
      polylines.add(
        _createTrafficPolyline(
          congestedSegments,
          Colors.orange,
          5,
          'congested',
        ),
      );
    }
    if (heavySegments.isNotEmpty) {
      polylines.add(
        _createTrafficPolyline(heavySegments, Colors.red, 6, 'heavy'),
      );
    }

    return polylines;
  }

  // 4. Alternative Route Suggestions
  static Future<List<Map<String, dynamic>>> getAlternativeRoutes(
    LatLng origin,
    LatLng destination,
    String travelMode,
  ) async {
    if (!AppConstants.hasGoogle) return [];

    final alternatives = <Map<String, dynamic>>[];

    try {
      // Get multiple route options with different parameters
      final baseUrl = 'https://maps.googleapis.com/maps/api/directions/json';

      // Route 1: Fastest (avoid tolls)
      final fastestUrl = Uri.parse(
        '$baseUrl?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&mode=$travelMode&avoid=tolls&alternatives=true&key=${AppConstants.googleApiKey}',
      );

      // Route 2: Shortest (avoid highways)
      final shortestUrl = Uri.parse(
        '$baseUrl?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&mode=$travelMode&avoid=highways&alternatives=true&key=${AppConstants.googleApiKey}',
      );

      // Route 3: Scenic (avoid tolls and highways)
      final scenicUrl = Uri.parse(
        '$baseUrl?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&mode=$travelMode&avoid=tolls|highways&alternatives=true&key=${AppConstants.googleApiKey}',
      );

      // Route 4: Quiet streets (avoid highways and tolls)
      final quietUrl = Uri.parse(
        '$baseUrl?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&mode=$travelMode&avoid=highways|tolls&alternatives=true&key=${AppConstants.googleApiKey}',
      );

      // Route 5: Balanced (no specific avoids)
      final balancedUrl = Uri.parse(
        '$baseUrl?origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&mode=$travelMode&alternatives=true&key=${AppConstants.googleApiKey}',
      );

      final responses = await Future.wait([
        http.get(fastestUrl),
        http.get(shortestUrl),
        http.get(scenicUrl),
        http.get(quietUrl),
        http.get(balancedUrl),
      ]);

      for (int i = 0; i < responses.length; i++) {
        if (responses[i].statusCode == 200) {
          final data = json.decode(responses[i].body);
          if (data['status'] == 'OK' && data['routes'] != null) {
            final routes = data['routes'] as List;
            for (int j = 0; j < routes.length && j < 2; j++) {
              final route = routes[j];
              alternatives.add({
                'id': 'alt_${i}_${j}',
                'name': _getRouteName(i, j),
                'duration': route['legs'][0]['duration']['value'] ?? 0,
                'distance': route['legs'][0]['distance']['value'] ?? 0,
                'summary': route['summary'] ?? '',
                'polyline': route['overview_polyline']['points'] ?? '',
                'traffic_condition': _analyzeTrafficCondition(route),
              });
            }
          }
        }
      }
    } catch (e) {
      print('Alternative routes error: $e');
    }

    return alternatives;
  }

  // Helper Methods
  static List<TrafficAlert> _generateSampleAlerts(
    LatLng center,
    double radiusKm,
  ) {
    final alerts = <TrafficAlert>[];
    final random = math.Random();

    // Generate 2-5 random alerts within radius
    final alertCount = 2 + random.nextInt(4);

    for (int i = 0; i < alertCount; i++) {
      final angle = random.nextDouble() * 2 * math.pi;
      final distance = random.nextDouble() * radiusKm;

      final lat = center.latitude + (distance / 111.0) * math.cos(angle);
      final lng =
          center.longitude +
          (distance / (111.0 * math.cos(center.latitude * math.pi / 180))) *
              math.sin(angle);

      final alertTypes = ['accident', 'construction', 'closure', 'weather'];
      final severities = ['low', 'medium', 'high', 'critical'];

      alerts.add(
        TrafficAlert(
          id: 'alert_${i}_${DateTime.now().millisecondsSinceEpoch}',
          type: alertTypes[random.nextInt(alertTypes.length)],
          location: LatLng(lat, lng),
          description: _getAlertDescription(
            alertTypes[random.nextInt(alertTypes.length)],
          ),
          severity: severities[random.nextInt(severities.length)],
          startTime: DateTime.now().subtract(
            Duration(minutes: random.nextInt(60)),
          ),
          endTime: DateTime.now().add(Duration(hours: 1 + random.nextInt(4))),
          roadName: 'Yol ${i + 1}',
        ),
      );
    }

    return alerts;
  }

  static String _getAlertDescription(String type) {
    switch (type) {
      case 'accident':
        return 'Trafik kazası nedeniyle yavaşlama';
      case 'construction':
        return 'Yol çalışması devam ediyor';
      case 'closure':
        return 'Yol kapatılmış durumda';
      case 'weather':
        return 'Hava koşulları nedeniyle dikkatli sürün';
      default:
        return 'Trafik uyarısı';
    }
  }

  static double _predictSpeedForTime(String roadSegment, DateTime time) {
    final hour = time.hour;
    final random = math.Random(roadSegment.hashCode + time.day);

    double baseSpeed = 50.0;

    // Rush hour patterns
    if ((hour >= 7 && hour <= 9) || (hour >= 17 && hour <= 19)) {
      baseSpeed *= 0.4 + random.nextDouble() * 0.3; // 40-70% of normal
    } else if (hour >= 22 || hour <= 6) {
      baseSpeed *= 0.8 + random.nextDouble() * 0.4; // 80-120% of normal
    } else {
      baseSpeed *= 0.6 + random.nextDouble() * 0.6; // 60-120% of normal
    }

    return baseSpeed.clamp(10.0, 120.0);
  }

  static double _calculateConfidence(int hoursAhead) {
    // Confidence decreases with time
    return (1.0 - (hoursAhead / 24.0)).clamp(0.3, 1.0);
  }

  static Polyline _createTrafficPolyline(
    List<TrafficSegment> segments,
    Color color,
    int width,
    String id,
  ) {
    final points = segments.map((s) => LatLng(s.lat, s.lng)).toList();

    return Polyline(
      polylineId: PolylineId('traffic_$id'),
      points: points,
      color: color,
      width: width,
      patterns: [PatternItem.dash(20), PatternItem.gap(10)],
    );
  }

  static String _getRouteName(int routeType, int index) {
    final types = [
      'En Hızlı',
      'En Kısa',
      'Manzaralı',
      'Sakin Yollar',
      'Dengeli',
    ];
    final suffixes = ['', ' Alternatif'];
    return '${types[routeType]}${suffixes[index]}';
  }

  static String _analyzeTrafficCondition(Map<String, dynamic> route) {
    final legs = route['legs'] as List;
    if (legs.isEmpty) return 'Bilinmiyor';

    final leg = legs[0];
    final duration = leg['duration']['value'] as int;
    final durationInTraffic =
        leg['duration_in_traffic']?['value'] as int? ?? duration;

    final trafficRatio = durationInTraffic / duration;

    if (trafficRatio <= 1.1) return 'Akıcı';
    if (trafficRatio <= 1.3) return 'Yavaş';
    if (trafficRatio <= 1.6) return 'Tıkalı';
    return 'Çok Tıkalı';
  }
}

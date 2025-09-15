import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import '../constants/app_constants.dart';
import '../services/traffic_service.dart';
import '../widgets/traffic_report_dialog.dart';
import '../widgets/traffic_report_markers.dart';
import '../models/traffic_report_model.dart';
import '../services/traffic_report_service.dart';
import '../services/ai_route_optimizer.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

enum TravelMode { driving, walking, bicycling }

class PlaceSuggestion {
  final String description;
  final String placeId;
  PlaceSuggestion({required this.description, required this.placeId});
}

class ManeuverStep {
  final LatLng start;
  final String? maneuver;
  final int distanceMeters;
  final int durationSeconds;
  ManeuverStep({
    required this.start,
    required this.maneuver,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

class RouteOption {
  final String id;
  final List<LatLng> points;
  final int distanceMeters;
  final int durationSeconds;
  final String summary;
  final List<ManeuverStep> steps;

  RouteOption({
    required this.id,
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.summary,
    required this.steps,
  });

  // Convenience getters
  Duration get duration => Duration(seconds: durationSeconds);
  double get distance => distanceMeters.toDouble();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with TickerProviderStateMixin {
  // Controllers
  final TextEditingController _fromCtrl = TextEditingController();
  final TextEditingController _toCtrl = TextEditingController();

  // Map state
  GoogleMapController? _mapController;
  MapType _mapType = MapType.normal;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  final Set<Marker> _trafficReportMarkers = {};

  // Location
  Position? _currentPosition;
  LatLng? _origin;
  LatLng? _destination;

  // UI state
  bool _isSheetOpen = true;
  bool _isNavigating = false;
  bool _computing = false;
  bool _searching = false;

  // Suggestions
  final List<PlaceSuggestion> _fromSuggestions = [];
  final List<PlaceSuggestion> _toSuggestions = [];
  final Map<String, List<PlaceSuggestion>> _acCache = {};
  Timer? _acDebounce;

  // Routes
  final Map<String, List<RouteOption>> _routeCache = {};
  TravelMode _mode = TravelMode.driving;
  RouteOption? _fastest;
  RouteOption? _shortest;
  RouteOption? _selected;
  int _activeStepIndex = 0;
  StreamSubscription<Position>? _navSub;

  // Navigation state tracking
  bool _hasRouteChanged = false;
  LatLng? _originalDestination;
  Timer? _routeCheckTimer;

  // Traffic data
  final List<TrafficSegment> _trafficSegments = [];
  List<RouteOption> _alternativeRoutes = [];
  bool _showTrafficLayer = false;
  bool _showAlternativeRoutes = false;

  // Bee Algorithm data (removed from UI, kept for background processing)
  // List<BeeRoute> _beeRoutes = [];
  // bool _showBeeAlgorithm = false;
  // String? _currentSessionId;

  // Traffic Reports
  bool _showTrafficReports = false;
  TrafficReport? _selectedReport;

  // AI Route Optimization
  List<Map<String, dynamic>> _aiRouteSuggestions = [];
  bool _isAILoading = false;

  @override
  void initState() {
    super.initState();
    _ensureLocation();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _acDebounce?.cancel();
    _navSub?.cancel();
    _routeCheckTimer?.cancel();
    super.dispose();
  }

  // Autocomplete
  void _onQueryChanged(String v, {required bool forFrom}) {
    _acDebounce?.cancel();
    if (v.trim().length < 2) {
      setState(() {
        if (forFrom) {
          _fromSuggestions.clear();
        } else {
          _toSuggestions.clear();
        }
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    final key = '${forFrom ? 'from' : 'to'}:$v';
    if (_acCache.containsKey(key)) {
      setState(() {
        final list = _acCache[key]!;
        if (forFrom) {
          _fromSuggestions
            ..clear()
            ..addAll(list);
        } else {
          _toSuggestions
            ..clear()
            ..addAll(list);
        }
        _searching = false;
      });
      return;
    }
    _acDebounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final uri = Uri.https(
          'maps.googleapis.com',
          '/maps/api/place/autocomplete/json',
          {
            'input': v,
            'key': AppConstants.googleApiKey,
            'language': 'tr',
            'components': 'country:tr',
            'types': 'geocode|establishment',
          },
        );
        final res = await http.get(uri);
        final data = json.decode(res.body) as Map<String, dynamic>;
        final preds = (data['predictions'] as List?) ?? [];
        final list = preds
            .map(
              (e) => PlaceSuggestion(
                description: e['description'] ?? '',
                placeId: e['place_id'] ?? '',
              ),
            )
            .toList();
        _acCache[key] = list;
        if (!mounted) return;
        setState(() {
          if (forFrom) {
            _fromSuggestions
              ..clear()
              ..addAll(list);
          } else {
            _toSuggestions
              ..clear()
              ..addAll(list);
          }
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _searching = false);
      }
    });
  }

  Future<LatLng?> _resolvePlace(String placeId) async {
    final uri =
        Uri.https('maps.googleapis.com', '/maps/api/place/details/json', {
          'place_id': placeId,
          'key': AppConstants.googleApiKey,
          'fields': 'geometry/location,formatted_address',
          'language': 'tr',
        });
    final res = await http.get(uri);
    final data = json.decode(res.body) as Map<String, dynamic>;
    final loc = data['result']?['geometry']?['location'];
    if (loc == null) return null;
    return LatLng(
      (loc['lat'] as num).toDouble(),
      (loc['lng'] as num).toDouble(),
    );
  }

  // Directions
  Future<void> _calculateRoutes() async {
    if (_origin == null || _destination == null) return;
    final o = _origin!, d = _destination!;
    final modeStr = _mode == TravelMode.driving
        ? 'driving'
        : _mode == TravelMode.walking
        ? 'walking'
        : 'bicycling';

    final cacheKey =
        '${o.latitude},${o.longitude}|${d.latitude},${d.longitude}|$modeStr';
    if (_routeCache.containsKey(cacheKey)) {
      final routes = _routeCache[cacheKey]!;
      _assignRoutes(routes);
      return;
    }

    setState(() => _computing = true);

    print(
      'Calculating route from ${o.latitude},${o.longitude} to ${d.latitude},${d.longitude}',
    );
    print('Mode: $modeStr');
    print('API Key: ${AppConstants.googleApiKey.substring(0, 10)}...');

    final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
      'origin': '${o.latitude},${o.longitude}',
      'destination': '${d.latitude},${d.longitude}',
      'mode': modeStr,
      'alternatives': 'true',
      'language': 'tr',
      'units': 'metric',
      'key': AppConstants.googleApiKey,
      'departure_time': 'now',
      'traffic_model': 'best_guess',
      'avoid': modeStr == 'bicycling' ? 'highways|tolls' : 'tolls',
    });

    print('Requesting: ${uri.toString()}');

    try {
      final res = await http.get(uri);
      print('Response status: ${res.statusCode}');

      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        print('API Response: $data');

        if (data['status'] != 'OK') {
          print('API Error: ${data['status']} - ${data['error_message']}');
          _showErrorSnackBar('API Hatası: ${data['status']}');
          setState(() => _computing = false);
          return;
        }

        final routes = (data['routes'] as List?) ?? [];
        print('Found ${routes.length} routes');

        final parsed = <RouteOption>[];
        for (int i = 0; i < routes.length; i++) {
          final r = routes[i] as Map<String, dynamic>;
          final overview = r['overview_polyline']?['points'] as String?;
          final legs = (r['legs'] as List?) ?? [];
          if (overview == null || legs.isEmpty) continue;
          final leg = legs.first as Map<String, dynamic>;
          final dist = leg['distance']?['value'] as int? ?? 0;
          final dur = leg['duration']?['value'] as int? ?? 0;
          final stepsJson = (leg['steps'] as List?) ?? [];
          final steps = stepsJson.map((s) {
            final start = s['start_location'];
            return ManeuverStep(
              start: LatLng(
                (start['lat'] as num).toDouble(),
                (start['lng'] as num).toDouble(),
              ),
              maneuver: s['maneuver']?.toString(),
              distanceMeters: s['distance']?['value'] ?? 0,
              durationSeconds: s['duration']?['value'] ?? 0,
            );
          }).toList();
          parsed.add(
            RouteOption(
              id: 'r$i',
              points: _decodePolyline(overview),
              distanceMeters: dist,
              durationSeconds: dur,
              summary: r['summary']?.toString() ?? '',
              steps: steps,
            ),
          );
        }

        _routeCache[cacheKey] = parsed;
        _assignRoutes(parsed);

        // Load enhanced traffic data
        await _loadEnhancedTrafficData();
      } else {
        print('HTTP Error: ${res.statusCode}');
        _showErrorSnackBar('HTTP Hatası: ${res.statusCode}');
      }
    } catch (e) {
      print('Exception: $e');
      _showErrorSnackBar('Hata: $e');
    }

    setState(() => _computing = false);
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _assignRoutes(List<RouteOption> list) {
    if (list.isEmpty) {
      print('No routes to assign');
      return;
    }
    print('Assigning ${list.length} routes');
    list.sort((a, b) => a.durationSeconds.compareTo(b.durationSeconds));
    _fastest = list.first;
    _shortest = list.reduce(
      (minR, r) => r.distanceMeters < minR.distanceMeters ? r : minR,
    );
    _selected = _fastest;
    print(
      'Selected route: ${_selected!.id} with ${_selected!.points.length} points',
    );
    _renderRoutePolylines();
    _fitRouteBounds(_selected!.points);
    setState(() {});
  }

  // Map render helpers
  void _renderRoutePolylines() {
    print('Rendering polylines...');
    _polylines.clear();

    if (_selected != null) {
      print(
        'Selected route: ${_selected!.id} with ${_selected!.points.length} points',
      );
      _polylines.add(
        Polyline(
          polylineId: PolylineId(_selected!.id),
          points: _selected!.points,
          width: 8,
          color: Colors.blue,
          patterns: [],
        ),
      );
    }

    if (_fastest != null && _fastest != _selected) {
      print(
        'Fastest route: ${_fastest!.id} with ${_fastest!.points.length} points',
      );
      _polylines.add(
        Polyline(
          polylineId: PolylineId('${_fastest!.id}-ghost'),
          points: _fastest!.points,
          width: 4,
          color: Colors.green,
          patterns: [],
        ),
      );
    }

    if (_shortest != null && _shortest != _selected) {
      print(
        'Shortest route: ${_shortest!.id} with ${_shortest!.points.length} points',
      );
      _polylines.add(
        Polyline(
          polylineId: PolylineId('${_shortest!.id}-ghost'),
          points: _shortest!.points,
          width: 4,
          color: Colors.orange,
          patterns: [],
        ),
      );
    }

    print('Total polylines: ${_polylines.length}');
    setState(() {});
  }

  void _fitRouteBounds(List<LatLng> pts) {
    if (pts.isEmpty || _mapController == null) return;
    double minLat = pts.first.latitude, maxLat = pts.first.latitude;
    double minLng = pts.first.longitude, maxLng = pts.first.longitude;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    final bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 60));
  }

  // Steps arrow
  IconData _maneuverToIcon(String? m) {
    if (m == null) return Icons.straight;
    final s = m.toLowerCase();
    if (s.contains('right')) return Icons.turn_right;
    if (s.contains('left')) return Icons.turn_left;
    if (s.contains('uturn')) return Icons.u_turn_left;
    if (s.contains('merge')) return Icons.merge_type;
    if (s.contains('roundabout')) return Icons.roundabout_right;
    if (s.contains('slight')) return Icons.turn_slight_right;
    if (s.contains('ramp')) return Icons.ramp_right;
    return Icons.straight;
  }

  String _maneuverTextTr(String? m) {
    if (m == null) return 'Düz devam edin';
    final s = m.toLowerCase();
    if (s.contains('uturn')) return 'U dönüşü yapın';
    if (s.contains('slight_right')) return 'Hafif sağa dönün';
    if (s.contains('slight_left')) return 'Hafif sola dönün';
    if (s.contains('right')) return 'Sağa dönün';
    if (s.contains('left')) return 'Sola dönün';
    if (s.contains('merge')) return 'Yola katılın';
    if (s.contains('roundabout')) return 'Göbekli kavşağa girin';
    if (s.contains('ramp')) return 'Sapağa girin';
    return 'Düz devam edin';
  }

  int _nearestStepAhead(List<ManeuverStep> steps, LatLng me) {
    if (steps.isEmpty) return 0;
    int bestIdx = 0;
    double best = double.infinity;
    for (int i = 0; i < steps.length; i++) {
      final s = steps[i].start;
      final d = _haversine(me.latitude, me.longitude, s.latitude, s.longitude);
      if (d < best) {
        best = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  // UI actions
  Future<void> _useMyLocationAsOrigin() async {
    if (_currentPosition == null) {
      await _ensureLocation();
      if (_currentPosition == null) return;
    }
    final p = LatLng(_currentPosition!.latitude, _currentPosition!.longitude);
    _origin = p;
    _fromCtrl.text = 'Konumum';
    _markers.removeWhere((m) => m.markerId.value == 'origin');
    _markers.add(
      Marker(
        markerId: const MarkerId('origin'),
        position: p,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
    );
    _animateTo(p, zoom: 15);
    setState(() {});
  }

  Future<void> _selectSuggestion(
    PlaceSuggestion s, {
    required bool forFrom,
  }) async {
    final p = await _resolvePlace(s.placeId);
    if (p == null) return;
    if (forFrom) {
      _origin = p;
      _fromCtrl.text = s.description;
      _fromSuggestions.clear();
      _markers.removeWhere((m) => m.markerId.value == 'origin');
      _markers.add(
        Marker(
          markerId: const MarkerId('origin'),
          position: p,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
        ),
      );
    } else {
      _destination = p;
      _toCtrl.text = s.description;
      _toSuggestions.clear();
      _markers.removeWhere((m) => m.markerId.value == 'dest');
      _markers.add(
        Marker(
          markerId: const MarkerId('dest'),
          position: p,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );

      // Check if destination changed during navigation
      if (_isNavigating && _originalDestination != null) {
        final distance = _calculateDistance(p, _originalDestination!);
        if (distance > 50) {
          // More than 50 meters difference
          _hasRouteChanged = true;
        }
      }
    }
    _animateTo(p, zoom: 14);
    setState(() {});
    if (_origin != null && _destination != null) {
      _startRouteCompute();
    }
  }

  Future<void> _startRouteCompute() async {
    FocusScope.of(context).unfocus();
    await _calculateRoutes();
  }

  Future<void> _computeAndSelectFastest() async {
    await _startRouteCompute();
    if (_fastest != null) {
      setState(() {
        _selected = _fastest;
        _renderRoutePolylines();
        _fitRouteBounds(_selected!.points);
      });
    }
  }

  Future<void> _computeAndSelectShortest() async {
    await _startRouteCompute();
    if (_shortest != null) {
      setState(() {
        _selected = _shortest;
        _renderRoutePolylines();
        _fitRouteBounds(_selected!.points);
      });
    }
  }

  void _startNavigation() {
    if (_selected == null) return;
    _isNavigating = true;
    _isSheetOpen = false;
    _activeStepIndex = 0;
    _hasRouteChanged = false;
    _originalDestination = _destination;

    // Generate session ID for data collection (removed from UI)
    // _currentSessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';

    // Start data collection if using bee algorithm (removed from UI)
    // if (_showBeeAlgorithm) {
    //   final beeController = ref.read(beeAlgorithmProvider.notifier);
    //   beeController.startDataCollection(
    //     sessionId: _currentSessionId!,
    //     routeId: _selected!.id,
    //     routeContext: {
    //       'algorithm': 'bee_colony',
    //       'mode': _mode.name,
    //       'start_time': DateTime.now().toIso8601String(),
    //     },
    //   );
    // }

    _navSub?.cancel();
    _navSub =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 5,
          ),
        ).listen((pos) {
          _currentPosition = pos;
          final r = _selected!;
          if (r.steps.isNotEmpty) {
            final me = LatLng(pos.latitude, pos.longitude);
            final idx = _nearestStepAhead(r.steps, me);
            if (idx != _activeStepIndex) {
              _activeStepIndex = idx;
            }
          }
          if (mounted) setState(() {});
        });

    // Start route checking timer every 3 seconds
    _routeCheckTimer?.cancel();
    _routeCheckTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      _checkRouteDeviation();
    });

    setState(() {});
  }

  void _stopNavigation() {
    _isNavigating = false;
    _navSub?.cancel();
    _navSub = null;
    _routeCheckTimer?.cancel();
    _routeCheckTimer = null;
    _hasRouteChanged = false;
    _originalDestination = null;
    _isSheetOpen = true;

    // Stop data collection if using bee algorithm (removed from UI)
    // if (_showBeeAlgorithm) {
    //   final beeController = ref.read(beeAlgorithmProvider.notifier);
    //   beeController.stopDataCollection();
    // }

    // Show feedback dialog for bee algorithm routes (removed from UI)
    // if (_showBeeAlgorithm) {
    //   _showFeedbackDialog();
    // }

    setState(() {});
  }

  // Check if user has deviated from the route
  void _checkRouteDeviation() async {
    if (!_isNavigating || _selected == null || _currentPosition == null) return;

    final currentPos = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );
    final routePoints = _selected!.points;

    // Find the closest point on the route
    double minDistance = double.infinity;
    for (final point in routePoints) {
      final distance = _calculateDistance(currentPos, point);
      if (distance < minDistance) {
        minDistance = distance;
      }
    }

    // If user is more than 100 meters away from the route, recalculate
    if (minDistance > 100) {
      print(
        'User deviated from route by ${minDistance.toStringAsFixed(0)}m, recalculating...',
      );
      _showRouteChangedMessage();
      await _recalculateRouteFromCurrentPosition();
    }
  }

  // Show route changed message
  void _showRouteChangedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Rota değiştiriliyor...'),
        backgroundColor: Colors.orange,
        duration: Duration(seconds: 2),
      ),
    );
  }

  // Recalculate route from current position
  Future<void> _recalculateRouteFromCurrentPosition() async {
    if (_currentPosition == null || _destination == null) return;

    final currentPos = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );
    _origin = currentPos;

    // Clear current route
    _selected = null;
    _fastest = null;
    _shortest = null;
    _polylines.clear();

    // Recalculate route
    await _calculateRoutes();

    if (_selected != null) {
      _renderRoutePolylines();
      _fitRouteBounds(_selected!.points);
      setState(() {});
    }
  }

  // Calculate distance between two points
  double _calculateDistance(LatLng point1, LatLng point2) {
    const double earthRadius = 6371000; // Earth's radius in meters
    final lat1Rad = point1.latitude * math.pi / 180;
    final lat2Rad = point2.latitude * math.pi / 180;
    final deltaLatRad = (point2.latitude - point1.latitude) * math.pi / 180;
    final deltaLngRad = (point2.longitude - point1.longitude) * math.pi / 180;

    final a =
        math.sin(deltaLatRad / 2) * math.sin(deltaLatRad / 2) +
        math.cos(lat1Rad) *
            math.cos(lat2Rad) *
            math.sin(deltaLngRad / 2) *
            math.sin(deltaLngRad / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));

    return earthRadius * c;
  }

  // Get navigation button text based on state
  String _getNavigationButtonText() {
    if (_isNavigating) {
      return 'Rotayı Durdur';
    } else if (_hasRouteChanged && _isSheetOpen) {
      return 'Rota Değiştir';
    } else if (_selected != null) {
      return 'Rotayı Başlat';
    } else {
      return 'Rota Hesapla';
    }
  }

  // Get navigation button color based on state
  Color _getNavigationButtonColor() {
    if (_isNavigating) {
      return Colors.red;
    } else if (_hasRouteChanged && _isSheetOpen) {
      return Colors.orange;
    } else {
      return Colors.deepPurpleAccent;
    }
  }

  // Get navigation button action based on state
  VoidCallback? _getNavigationButtonAction() {
    if (_isNavigating) {
      return _stopNavigation;
    } else if (_hasRouteChanged && _isSheetOpen) {
      return _recalculateRoute;
    } else if (_selected != null) {
      return _startNavigation;
    } else {
      return null;
    }
  }

  // Recalculate route when destination changed
  Future<void> _recalculateRoute() async {
    if (_origin == null || _destination == null) return;

    _hasRouteChanged = false;
    _originalDestination = _destination;

    // Clear current route
    _selected = null;
    _fastest = null;
    _shortest = null;
    _polylines.clear();

    // Recalculate route
    await _calculateRoutes();

    if (_selected != null) {
      _renderRoutePolylines();
      _fitRouteBounds(_selected!.points);
      setState(() {});
    }
  }

  Future<void> _ensureLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      if (permission == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      _currentPosition = pos;
      setState(() {});
    } catch (_) {}
  }

  void _animateTo(LatLng p, {double zoom = 14}) {
    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: p, zoom: zoom)),
    );
  }

  // Map buttons
  Widget _mapTypeFab() {
    return FloatingActionButton(
      heroTag: 'mapType',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: () {
        setState(() {
          _mapType = _mapType == MapType.normal
              ? MapType.hybrid
              : _mapType == MapType.hybrid
              ? MapType.terrain
              : MapType.normal;
        });
      },
      child: const Icon(Icons.layers, color: Colors.white),
    );
  }

  Widget _myLocationFab() {
    return FloatingActionButton.small(
      heroTag: 'myLoc',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: () {
        if (_currentPosition != null) {
          final p = LatLng(
            _currentPosition!.latitude,
            _currentPosition!.longitude,
          );
          _animateTo(p, zoom: 16);
        } else {
          _ensureLocation();
        }
      },
      child: const Icon(Icons.my_location, color: Colors.white, size: 18),
    );
  }

  // Glass card bottom sheet (collapsible)
  Widget _bottomSheet() {
    final collapsed = !_isSheetOpen;
    return Positioned(
      left: 16,
      right: 16,
      bottom: _isNavigating
          ? 100
          : 16, // Move up when navigating to avoid collision
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: EdgeInsets.all(collapsed ? 10 : 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.black.withOpacity(0.45),
              Colors.black.withOpacity(0.25),
            ],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.6,
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Drag handle / title
                      GestureDetector(
                        onTap: () =>
                            setState(() => _isSheetOpen = !_isSheetOpen),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 4,
                              margin: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                collapsed
                                    ? (_toCtrl.text.isEmpty
                                          ? 'Nereye gitmek istiyorsunuz?'
                                          : _toCtrl.text)
                                    : 'Rota Planla',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: 'Arial',
                                ),
                              ),
                            ),
                            Icon(
                              collapsed ? Icons.expand_less : Icons.expand_more,
                              color: Colors.white70,
                            ),
                          ],
                        ),
                      ),
                      if (!collapsed) ...[
                        const SizedBox(height: 8),
                        _glassTextField(
                          controller: _fromCtrl,
                          hint: 'Nereden',
                          onChanged: (v) => _onQueryChanged(v, forFrom: true),
                          suffix: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.my_location,
                                  color: Colors.white70,
                                ),
                                onPressed: _useMyLocationAsOrigin,
                              ),
                              const SizedBox(width: 4),
                            ],
                          ),
                        ),
                        if (_fromSuggestions.isNotEmpty)
                          _suggestionsList(_fromSuggestions, forFrom: true),
                        const SizedBox(height: 10),
                        _glassTextField(
                          controller: _toCtrl,
                          hint: 'Nereye',
                          onChanged: (v) => _onQueryChanged(v, forFrom: false),
                          suffix: const SizedBox(),
                        ),
                        if (_toSuggestions.isNotEmpty)
                          _suggestionsList(_toSuggestions, forFrom: false),
                        if (_searching)
                          const Padding(
                            padding: EdgeInsets.only(top: 8.0),
                            child: LinearProgressIndicator(minHeight: 3),
                          ),
                        const SizedBox(height: 10),
                        // Modes row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _modeChip(
                              icon: Icons.directions_car,
                              label: 'Araba',
                              mode: TravelMode.driving,
                            ),
                            _modeChip(
                              icon: Icons.directions_walk,
                              label: 'Yaya',
                              mode: TravelMode.walking,
                            ),
                            _modeChip(
                              icon: Icons.directions_bike,
                              label: 'Bisiklet',
                              mode: TravelMode.bicycling,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Compute buttons under modes
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _computing
                                  ? null
                                  : _computeAndSelectFastest,
                              icon: const Icon(
                                Icons.flash_on,
                                size: 18,
                                color: Colors.white,
                              ),
                              label: Text(
                                _computing ? 'Hesaplanıyor...' : 'En Hızlı Yol',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _computing
                                  ? null
                                  : _computeAndSelectShortest,
                              icon: const Icon(
                                Icons.straighten,
                                size: 18,
                                color: Colors.white,
                              ),
                              label: Text(
                                _computing ? 'Hesaplanıyor...' : 'En Kısa Yol',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Alternative routes section
                        if (_alternativeRoutes.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.95),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.alt_route,
                                      color: Color(0xFF2196F3),
                                      size: 24,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Alternatif Rotalar',
                                      style: GoogleFonts.roboto(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      onPressed: _toggleAlternativeRoutes,
                                      icon: Icon(
                                        _showAlternativeRoutes
                                            ? Icons.keyboard_arrow_up
                                            : Icons.keyboard_arrow_down,
                                        color: const Color(0xFF2196F3),
                                      ),
                                    ),
                                  ],
                                ),
                                if (_showAlternativeRoutes) ...[
                                  const SizedBox(height: 12),
                                  ...List.generate(math.min(_alternativeRoutes.length, 5), (
                                    index,
                                  ) {
                                    final route = _alternativeRoutes[index];
                                    final isSelected = _selected == route;

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: Material(
                                        color: isSelected
                                            ? const Color(
                                                0xFF2196F3,
                                              ).withOpacity(0.1)
                                            : Colors.grey.withOpacity(0.05),
                                        borderRadius: BorderRadius.circular(12),
                                        child: InkWell(
                                          onTap: () => _selectRoute(route),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(
                                                    color: isSelected
                                                        ? const Color(
                                                            0xFF2196F3,
                                                          )
                                                        : Colors.grey.shade300,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Center(
                                                    child: Text(
                                                      '${index + 1}',
                                                      style: TextStyle(
                                                        color: isSelected
                                                            ? Colors.white
                                                            : Colors
                                                                  .grey
                                                                  .shade600,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 16,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        route.summary,
                                                        style:
                                                            GoogleFonts.roboto(
                                                              fontSize: 14,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: Colors
                                                                  .black87,
                                                            ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            Icons.schedule,
                                                            size: 12,
                                                            color: Colors
                                                                .grey
                                                                .shade600,
                                                          ),
                                                          const SizedBox(
                                                            width: 2,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              '${(route.duration.inMinutes)} dk',
                                                              style: GoogleFonts.roboto(
                                                                fontSize: 10,
                                                                color: Colors
                                                                    .grey
                                                                    .shade600,
                                                              ),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Icon(
                                                            Icons.straighten,
                                                            size: 12,
                                                            color: Colors
                                                                .grey
                                                                .shade600,
                                                          ),
                                                          const SizedBox(
                                                            width: 2,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              '${(route.distance / 1000).toStringAsFixed(1)} km',
                                                              style: GoogleFonts.roboto(
                                                                fontSize: 10,
                                                                color: Colors
                                                                    .grey
                                                                    .shade600,
                                                              ),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (isSelected)
                                                  const Icon(
                                                    Icons.check_circle,
                                                    color: Color(0xFF2196F3),
                                                    size: 20,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (_alternativeRoutes.isNotEmpty)
                          const SizedBox(height: 8),
                        // Start navigation at bottom
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _getNavigationButtonAction(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _getNavigationButtonColor(),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              _getNavigationButtonText(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'Arial',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeChip({
    required IconData icon,
    required String label,
    required TravelMode mode,
  }) {
    final on = _mode == mode;
    return InkWell(
      onTap: () {
        setState(() => _mode = mode);
        if (_origin != null && _destination != null) {
          _startRouteCompute();
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _chipBg(on),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, color: _chipFg(on), size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: _chipFg(on),
                fontWeight: FontWeight.w600,
                fontFamily: 'Arial',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Chip helpers
  Color _chipBg(bool on) => on ? Colors.white : Colors.white.withOpacity(0.08);
  Color _chipFg(bool on) => on ? Colors.black : Colors.white;

  Widget _glassTextField({
    required TextEditingController controller,
    required String hint,
    required Widget suffix,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(color: Colors.white, fontFamily: 'Arial'),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  color: Colors.white70,
                  fontFamily: 'Arial',
                ),
                border: InputBorder.none,
              ),
            ),
          ),
          suffix,
        ],
      ),
    );
  }

  Widget _suggestionsList(List<PlaceSuggestion> list, {required bool forFrom}) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      constraints: const BoxConstraints(maxHeight: 180),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemBuilder: (_, i) {
          final s = list[i];
          return ListTile(
            dense: true,
            leading: const Icon(Icons.location_on, color: Colors.white70),
            title: Text(
              s.description,
              style: const TextStyle(color: Colors.white, fontFamily: 'Arial'),
            ),
            onTap: () => _selectSuggestion(s, forFrom: forFrom),
          );
        },
        separatorBuilder: (_, __) =>
            Divider(color: Colors.white.withOpacity(0.12), height: 1),
        itemCount: list.length,
      ),
    );
  }

  // Mini navigation pill (bottom). Tapping reopens big sheet while navigating.
  Widget _miniNavPill() {
    if (!_isNavigating || _selected == null) return const SizedBox.shrink();
    final r = _selected!;
    final km = (r.distanceMeters / 1000).toStringAsFixed(1);
    final min = (r.durationSeconds / 60).round();
    final step = (r.steps.isNotEmpty && _activeStepIndex < r.steps.length)
        ? r.steps[_activeStepIndex]
        : null;
    final icon = _maneuverToIcon(step?.maneuver);
    final nextInMeters = step?.distanceMeters ?? 0;
    final nextLabel = _maneuverTextTr(step?.maneuver);
    String nextText;
    if (nextInMeters >= 1000) {
      nextText = '${(nextInMeters / 1000).toStringAsFixed(1)} km sonra';
    } else {
      nextText = '$nextInMeters mt sonra';
    }
    return Positioned(
      left: 16,
      right: 16,
      bottom: 16, // Keep at bottom
      child: GestureDetector(
        onTap: () => setState(() => _isSheetOpen = true),
        onLongPress: _stopNavigation,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0xFF7C3AED), Color(0xFF06B6D4)],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KALAN: $km KM',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Arial',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tahmini varış $min dakika',
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Arial',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nextLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Arial',
                      ),
                    ),
                    _buildTrafficInfo(),
                  ],
                ),
              ),
              Text(
                nextText,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Arial',
                ),
              ),
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white.withOpacity(0.3),
                child: Icon(icon, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Polyline decoder with error handling
  List<LatLng> _decodePolyline(String encoded) {
    if (encoded.isEmpty) {
      print('Empty polyline string');
      return [];
    }

    List<LatLng> poly = [];
    int index = 0, len = encoded.length;
    int lat = 0, lng = 0;

    try {
      while (index < len) {
        int b, shift = 0, result = 0;
        do {
          if (index >= len) break;
          b = encoded.codeUnitAt(index++) - 63;
          result |= (b & 0x1f) << shift;
          shift += 5;
        } while (b >= 0x20);
        int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
        lat += dlat;

        shift = 0;
        result = 0;
        do {
          if (index >= len) break;
          b = encoded.codeUnitAt(index++) - 63;
          result |= (b & 0x1f) << shift;
          shift += 5;
        } while (b >= 0x20);
        int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
        lng += dlng;

        poly.add(LatLng(lat / 1e5, lng / 1e5));
      }
    } catch (e) {
      print('Polyline decode error: $e');
      return [];
    }

    print('Decoded polyline with ${poly.length} points');
    return poly;
  }

  // Haversine km
  // ignore: unused_element
  double _haversine(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  double _deg2rad(double d) => d * (math.pi / 180.0);

  // Traffic service methods
  Future<void> _loadEnhancedTrafficData() async {
    if (_origin == null || _destination == null) return;

    try {
      // Load traffic alerts (removed - not used in UI)
      // _trafficAlerts = await TrafficService.fetchTrafficAlerts(
      //   _origin!,
      //   10.0, // 10km radius
      // );

      // Load alternative routes
      final altRoutes = await TrafficService.getAlternativeRoutes(
        _origin!,
        _destination!,
        _mode.name,
      );

      // Convert to RouteOption list
      _alternativeRoutes = altRoutes.map((route) {
        return RouteOption(
          id: route['id'] ?? 'alt_${_alternativeRoutes.length}',
          points: _decodePolyline(route['polyline'] ?? ''),
          distanceMeters: route['distance'] ?? 0,
          durationSeconds: route['duration'] ?? 0,
          summary: route['summary'] ?? '',
          steps: [],
        );
      }).toList();

      setState(() {});
    } catch (e) {
      print('Traffic data loading error: $e');
    }
  }

  void _toggleAlternativeRoutes() {
    setState(() {
      _showAlternativeRoutes = !_showAlternativeRoutes;
    });
    _showAlternativeRoutesDialog();
  }

  void _selectRoute(RouteOption route) {
    setState(() {
      _selected = route;
      _renderRoutePolylines();
      _fitRouteBounds(route.points);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${route.summary} seçildi',
          style: const TextStyle(fontFamily: 'Arial'),
        ),
        backgroundColor: const Color(0xFF2196F3),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showAlternativeRoutesDialog() {
    if (_alternativeRoutes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alternatif rota bulunamadı'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.alt_route, color: Color(0xFF2196F3), size: 28),
            const SizedBox(width: 12),
            Text(
              'Alternatif Rotalar',
              style: GoogleFonts.roboto(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          height: 400, // Sabit yükseklik
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: math.min(
              _alternativeRoutes.length,
              5,
            ), // Maksimum 5 rota
            itemBuilder: (context, index) {
              final route = _alternativeRoutes[index];
              final distance = (route.distanceMeters / 1000).toStringAsFixed(1);
              final duration = (route.durationSeconds / 60).round();

              // Route type based on index - daha çeşitli türler
              String routeType = '';
              Color routeColor = Colors.blue;
              IconData routeIcon = Icons.route;

              if (index == 0) {
                routeType = 'En Hızlı';
                routeColor = Colors.green;
                routeIcon = Icons.flash_on;
              } else if (index == 1) {
                routeType = 'En Kısa';
                routeColor = Colors.orange;
                routeIcon = Icons.straighten;
              } else if (index == 2) {
                routeType = 'Manzaralı';
                routeColor = Colors.purple;
                routeIcon = Icons.landscape;
              } else if (index == 3) {
                routeType = 'Sakin Yollar';
                routeColor = Colors.teal;
                routeIcon = Icons.directions;
              } else if (index == 4) {
                routeType = 'Otoyol';
                routeColor = Colors.indigo;
                routeIcon = Icons.directions_car;
              } else {
                routeType = 'Alternatif ${index + 1}';
                routeColor = Colors.grey;
                routeIcon = Icons.route;
              }

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectRoute(route);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: routeColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: routeColor.withOpacity(0.3),
                                width: 1,
                              ),
                            ),
                            child: Icon(routeIcon, color: routeColor, size: 20),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  routeType,
                                  style: GoogleFonts.roboto(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.schedule,
                                      size: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        '$duration dk',
                                        style: GoogleFonts.roboto(
                                          fontSize: 10,
                                          color: Colors.grey.shade600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.straighten,
                                      size: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        '$distance km',
                                        style: GoogleFonts.roboto(
                                          fontSize: 10,
                                          color: Colors.grey.shade600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                if (route.summary.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    route.summary,
                                    style: GoogleFonts.roboto(
                                      fontSize: 10,
                                      color: Colors.grey.shade600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios,
                            size: 14,
                            color: Colors.grey.shade400,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kapat', style: TextStyle(fontFamily: 'Arial')),
          ),
        ],
      ),
    );
  }

  // App title header
  Widget _appTitleHeader() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 16,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.7),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: Text(
          'TECHNO FIRST',
          style: GoogleFonts.kodeMono(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  // Traffic controls FAB
  Widget _trafficControlsFab() {
    return FloatingActionButton.small(
      heroTag: 'traffic',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: _toggleTrafficReports,
      child: Icon(
        _showTrafficReports ? Icons.traffic : Icons.traffic_outlined,
        color: _showTrafficReports ? Colors.red : Colors.white,
        size: 18,
      ),
    );
  }

  // Traffic Report FAB
  Widget _trafficReportFab() {
    return FloatingActionButton.small(
      heroTag: 'trafficReport',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: _showTrafficReportDialog,
      child: const Icon(Icons.report_problem, color: Colors.red, size: 18),
    );
  }

  // AI Optimization FAB
  Widget _aiOptimizationFab() {
    return FloatingActionButton.small(
      heroTag: 'aiOptimization',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: _isAILoading ? null : _startAIOptimization,
      child: _isAILoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : const Icon(Icons.psychology, color: Colors.blue, size: 18),
    );
  }

  // Alternative routes FAB
  Widget _alternativeRoutesFab() {
    return FloatingActionButton.small(
      heroTag: 'altRoutes',
      backgroundColor: Colors.black.withOpacity(0.7),
      onPressed: _toggleAlternativeRoutes,
      child: Icon(
        Icons.route,
        color: _showAlternativeRoutes ? Colors.blue : Colors.white,
        size: 18,
      ),
    );
  }

  /// Trafik raporu verme dialog'unu göster
  void _showTrafficReportDialog() {
    if (_currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Konum bilgisi alınamadı'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => TrafficReportDialog(
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
      ),
    );
  }

  /// Trafik raporlarını göster/gizle
  void _toggleTrafficReports() {
    setState(() {
      _showTrafficReports = !_showTrafficReports;
    });

    if (_showTrafficReports) {
      _loadTrafficReports();
    } else {
      _trafficReportMarkers.clear();
    }
  }

  /// Trafik raporlarını yükle
  Future<void> _loadTrafficReports() async {
    if (_currentPosition == null) return;

    try {
      final reports = await TrafficReportService.getActiveReportsInArea(
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        radiusKm: 5.0,
      );

      _trafficReportMarkers.clear();
      for (final report in reports) {
        _trafficReportMarkers.add(
          Marker(
            markerId: MarkerId('traffic_report_${report.id}'),
            position: LatLng(report.latitude, report.longitude),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              _getSeverityHue(report.severityColor),
            ),
            infoWindow: InfoWindow(
              title: report.reportTypeText,
              snippet:
                  '${report.severityText} - ${_formatTimeAgo(report.timestamp)}',
            ),
            onTap: () => _onReportSelected(report),
          ),
        );
      }

      setState(() {});
    } catch (e) {
      print('Trafik raporları yüklenirken hata: $e');
    }
  }

  /// Şiddet seviyesine göre marker rengi
  double _getSeverityHue(String colorName) {
    switch (colorName) {
      case 'green':
        return BitmapDescriptor.hueGreen;
      case 'orange':
        return BitmapDescriptor.hueOrange;
      case 'red':
        return BitmapDescriptor.hueRed;
      case 'darkred':
        return BitmapDescriptor.hueRed;
      default:
        return BitmapDescriptor.hueBlue;
    }
  }

  /// Zaman formatı
  String _formatTimeAgo(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Az önce';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes} dk önce';
    } else if (difference.inDays < 1) {
      return '${difference.inHours} sa önce';
    } else {
      return '${difference.inDays} gün önce';
    }
  }

  /// Trafik raporu seçildiğinde
  void _onReportSelected(TrafficReport report) {
    setState(() {
      _selectedReport = report;
    });

    // Haritayı rapor konumuna odakla
    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(report.latitude, report.longitude),
        15.0,
      ),
    );
  }

  /// Rapor popup'ını kapat
  void _closeReportPopup() {
    setState(() {
      _selectedReport = null;
    });
  }

  /// AI rota optimizasyonu başlat
  Future<void> _startAIOptimization() async {
    if (_origin == null || _destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lütfen başlangıç ve bitiş noktalarını seçin'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isAILoading = true;
    });

    try {
      // AI ile rota önerilerini al
      final suggestions = await AIRouteOptimizer.getRouteSuggestions(
        startLat: _origin!.latitude,
        startLng: _origin!.longitude,
        endLat: _destination!.latitude,
        endLng: _destination!.longitude,
      );

      setState(() {
        _aiRouteSuggestions = suggestions;
        _isAILoading = false;
      });

      // AI önerilerini göster
      _showAISuggestionsDialog();
    } catch (e) {
      setState(() {
        _isAILoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('AI optimizasyon hatası: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// AI önerilerini göster
  void _showAISuggestionsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.psychology, color: Colors.blue),
            SizedBox(width: 8),
            Text('AI Rota Önerileri'),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _aiRouteSuggestions.length,
            itemBuilder: (context, index) {
              final suggestion = _aiRouteSuggestions[index];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(suggestion['color']),
                    child: Text(
                      suggestion['icon'],
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                  title: Text(suggestion['name']),
                  subtitle: Text(suggestion['description']),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.trending_up, color: Colors.green, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        '${(suggestion['confidence'] * 100).toInt()}%',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  onTap: () {
                    Navigator.of(context).pop();
                    _selectAIRoute(suggestion);
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  /// AI rotasını seç
  void _selectAIRoute(Map<String, dynamic> suggestion) {
    setState(() {
      // AI route selected
    });

    // Seçilen rotayı haritada göster
    final route = suggestion['route'] as Map<String, dynamic>;
    _renderAIRoute(route);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${suggestion['name']} rotası seçildi'),
        backgroundColor: Colors.green,
      ),
    );
  }

  /// AI rotasını haritada göster
  void _renderAIRoute(Map<String, dynamic> route) {
    // Google Maps Directions API'den gelen rotayı işle
    if (route['routes'] != null && route['routes'].isNotEmpty) {
      final routeData = route['routes'][0];
      final legs = routeData['legs'] as List;

      if (legs.isNotEmpty) {
        final leg = legs[0];
        final steps = leg['steps'] as List;

        // Rota noktalarını çıkar
        final List<LatLng> routePoints = [];
        for (final step in steps) {
          final startLocation = step['start_location'];
          final endLocation = step['end_location'];

          routePoints.add(LatLng(startLocation['lat'], startLocation['lng']));
          routePoints.add(LatLng(endLocation['lat'], endLocation['lng']));
        }

        // Polyline oluştur
        final polyline = Polyline(
          polylineId: const PolylineId('ai_route'),
          points: routePoints,
          color: Colors.blue,
          width: 5,
          patterns: [PatternItem.dash(20), PatternItem.gap(10)],
        );

        setState(() {
          _polylines.add(polyline);
        });
      }
    }
  }

  // Build traffic info for mini nav pill
  Widget _buildTrafficInfo() {
    if (!_showTrafficLayer || _trafficSegments.isEmpty) {
      return const SizedBox.shrink();
    }

    final avgSpeed =
        _trafficSegments.fold<double>(0, (sum, seg) => sum + seg.currentSpeed) /
        _trafficSegments.length;
    final congestionLevel = avgSpeed < 20
        ? 'Yoğun'
        : avgSpeed < 40
        ? 'Orta'
        : 'Hafif';

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.traffic,
            color: congestionLevel == 'Yoğun'
                ? Colors.red
                : congestionLevel == 'Orta'
                ? Colors.orange
                : Colors.green,
            size: 12,
          ),
          const SizedBox(width: 4),
          Text(
            'Trafik: $congestionLevel',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: 'Arial',
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = _currentPosition == null
        ? const LatLng(39.92077, 32.85411) // Ankara fallback
        : LatLng(_currentPosition!.latitude, _currentPosition!.longitude);

    return GestureDetector(
      onTap: () {
        // Tap to show card back if navigating
        if (_isNavigating == false && !_isSheetOpen) {
          setState(() => _isSheetOpen = true);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Map
            GoogleMap(
              initialCameraPosition: CameraPosition(target: start, zoom: 13),
              mapType: _mapType,
              myLocationEnabled: true,
              myLocationButtonEnabled: false,
              compassEnabled: true,
              trafficEnabled: true,
              buildingsEnabled: false,
              tiltGesturesEnabled: false,
              zoomControlsEnabled: false,
              markers: {..._markers, ..._trafficReportMarkers},
              polylines: _polylines,
              onMapCreated: (c) => _mapController = c,
              onTap: (_) {
                // Collapse suggestions when tapping map
                FocusScope.of(context).unfocus();
                if (_isSheetOpen) setState(() => _isSheetOpen = false);
              },
            ),

            // App title header
            _appTitleHeader(),

            // Mini navigation pill while navigating (bottom)
            _miniNavPill(),

            // Bottom glass sheet
            _bottomSheet(),

            // Traffic Report Popup
            if (_selectedReport != null)
              Positioned(
                top: 100,
                left: 16,
                right: 16,
                child: TrafficReportPopup(
                  report: _selectedReport!,
                  onClose: _closeReportPopup,
                ),
              ),

            // Top-right controls: myLocation above map-type
            Positioned(
              right: 16,
              top: MediaQuery.of(context).padding.top + 80,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _myLocationFab(),
                  const SizedBox(height: 10),
                  _mapTypeFab(),
                  const SizedBox(height: 10),
                  _trafficControlsFab(),
                  const SizedBox(height: 10),
                  _trafficReportFab(),
                  const SizedBox(height: 10),
                  _aiOptimizationFab(),
                  const SizedBox(height: 10),
                  _alternativeRoutesFab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

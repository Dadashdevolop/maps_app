import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../providers/navigation_provider.dart';

/// Simple Firestore based logger to collect data for future ML model.
/// Stores: start/end coords, profile, candidates (distance/duration/provider/label),
/// selected label, timestamp. Subsequent selections logged separately.
class RouteLoggingService {
  static final _db = FirebaseFirestore.instance;

  /// Logs a route calculation request and returns created document id.
  static Future<String?> logRouteRequest({
    required Position start,
    required Position end,
    required String profile,
    required List<NavRoute> candidates,
    required String selectedLabel,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return null;
      final doc = await _db.collection('route_requests').add({
        'ts': FieldValue.serverTimestamp(),
        'userId': uid,
        'start': {'lat': start.latitude, 'lng': start.longitude},
        'end': {'lat': end.latitude, 'lng': end.longitude},
        'profile': profile,
        'candidates': candidates
            .map(
              (r) => {
                'label': r.label,
                'provider': r.provider,
                'distance_m': r.distance,
                'duration_s': r.duration,
              },
            )
            .toList(),
        'selectedLabel': selectedLabel,
      });
      return doc.id;
    } catch (_) {
      return null;
    }
  }

  /// Logs a route selection change referencing a previous request.
  static Future<void> logRouteSelection({
    required String? requestId,
    required String label,
    required String provider,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await _db.collection('route_selections').add({
        'ts': FieldValue.serverTimestamp(),
        'userId': uid,
        'requestId': requestId,
        'label': label,
        'provider': provider,
      });
    } catch (_) {
      // swallow
    }
  }

  // ---- Navigation session logging ----
  static Future<String?> startNavigationSession({
    required String? requestId,
    required NavRoute route,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return null;
      final doc = await _db.collection('route_sessions').add({
        'userId': uid,
        'requestId': requestId,
        'routeLabel': route.label,
        'provider': route.provider,
        'predictedDuration_s': route.duration,
        'startTs': FieldValue.serverTimestamp(),
      });
      return doc.id;
    } catch (_) {
      return null;
    }
  }

  static Future<void> finishNavigationSession({
    required String? sessionId,
    required Duration actual,
  }) async {
    if (sessionId == null) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await _db.collection('route_sessions').doc(sessionId).update({
        'finishTs': FieldValue.serverTimestamp(),
        'actualDuration_s': actual.inSeconds,
        'userId': uid,
      });
    } catch (_) {}
  }
}

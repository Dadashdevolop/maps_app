import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/traffic_report_model.dart';
import '../services/traffic_report_service.dart';

/// Trafik Rota Overlay Widget'ı
///
/// Rota üzerindeki trafik raporlarını kırmızı çizgilerle gösterir
class TrafficRouteOverlay extends StatefulWidget {
  final List<LatLng> routePoints;
  final double radiusKm;

  const TrafficRouteOverlay({
    super.key,
    required this.routePoints,
    this.radiusKm = 0.1, // 100 metre
  });

  @override
  State<TrafficRouteOverlay> createState() => _TrafficRouteOverlayState();
}

class _TrafficRouteOverlayState extends State<TrafficRouteOverlay> {
  List<TrafficReport> _reports = [];
  List<Polyline> _affectedSegments = [];

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    if (widget.routePoints.isEmpty) return;

    // Rota boyunca tüm raporları topla
    final allReports = <TrafficReport>[];

    for (final point in widget.routePoints) {
      final reports = await TrafficReportService.getActiveReportsInArea(
        latitude: point.latitude,
        longitude: point.longitude,
        radiusKm: widget.radiusKm,
      );
      allReports.addAll(reports);
    }

    // Duplicate raporları kaldır
    final uniqueReports = <String, TrafficReport>{};
    for (final report in allReports) {
      uniqueReports[report.id] = report;
    }

    if (mounted) {
      setState(() {
        _reports = uniqueReports.values.toList();
        _calculateAffectedSegments();
      });
    }
  }

  void _calculateAffectedSegments() {
    _affectedSegments.clear();

    for (final report in _reports) {
      final reportPoint = LatLng(report.latitude, report.longitude);

      // Rota üzerinde bu rapora en yakın noktaları bul
      for (int i = 0; i < widget.routePoints.length - 1; i++) {
        final startPoint = widget.routePoints[i];
        final endPoint = widget.routePoints[i + 1];

        // Rapor noktası bu segment'e yakın mı?
        if (_isPointNearSegment(reportPoint, startPoint, endPoint)) {
          _affectedSegments.add(
            Polyline(
              points: [startPoint, endPoint],
              color: _getSeverityColor(report.severityColor),
              strokeWidth: 8.0,
              strokeCap: StrokeCap.round,
            ),
          );
        }
      }
    }
  }

  bool _isPointNearSegment(LatLng point, LatLng start, LatLng end) {
    // Nokta-segment mesafesi hesapla
    final distance = _pointToLineDistance(point, start, end);
    return distance <= widget.radiusKm;
  }

  double _pointToLineDistance(LatLng point, LatLng start, LatLng end) {
    // Basit mesafe hesaplama (gerçek uygulamada daha karmaşık algoritma kullanılabilir)
    final distanceToStart = _calculateDistance(point, start);
    final distanceToEnd = _calculateDistance(point, end);
    final segmentLength = _calculateDistance(start, end);

    // Eğer nokta segment'in dışındaysa, en yakın uç noktaya olan mesafeyi döndür
    if (distanceToStart > segmentLength || distanceToEnd > segmentLength) {
      return distanceToStart < distanceToEnd ? distanceToStart : distanceToEnd;
    }

    // Nokta segment içindeyse, segment'e olan dik mesafeyi hesapla
    final A = point.latitude - start.latitude;
    final B = point.longitude - start.longitude;
    final C = end.latitude - start.latitude;
    final D = end.longitude - start.longitude;

    final dot = A * C + B * D;
    final lenSq = C * C + D * D;

    if (lenSq == 0) return distanceToStart;

    final param = dot / lenSq;

    final xx = start.latitude + param * C;
    final yy = start.longitude + param * D;

    return _calculateDistance(point, LatLng(xx, yy));
  }

  double _calculateDistance(LatLng point1, LatLng point2) {
    const double earthRadius = 6371.0; // km
    final dLat = _deg2rad(point2.latitude - point1.latitude);
    final dLng = _deg2rad(point2.longitude - point1.longitude);
    final a =
        (dLat / 2) * (dLat / 2) +
        (point1.latitude * 3.14159 / 180) *
            (point2.latitude * 3.14159 / 180) *
            (dLng / 2) *
            (dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _deg2rad(double deg) => deg * (3.14159 / 180.0);

  Color _getSeverityColor(String colorName) {
    switch (colorName) {
      case 'green':
        return Colors.green.withOpacity(0.7);
      case 'orange':
        return Colors.orange.withOpacity(0.7);
      case 'red':
        return Colors.red.withOpacity(0.7);
      case 'darkred':
        return Colors.red.shade800.withOpacity(0.7);
      default:
        return Colors.grey.withOpacity(0.7);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TrafficReport>>(
      stream: TrafficReportService.listenToReportsInArea(
        latitude: widget.routePoints.isNotEmpty
            ? widget.routePoints.first.latitude
            : 0,
        longitude: widget.routePoints.isNotEmpty
            ? widget.routePoints.first.longitude
            : 0,
        radiusKm: 5.0, // Geniş alan
      ),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          _reports = snapshot.data!;
          _calculateAffectedSegments();
        }

        return PolylineLayer(polylines: _affectedSegments);
      },
    );
  }
}

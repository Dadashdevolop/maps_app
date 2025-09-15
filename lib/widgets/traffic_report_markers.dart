import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/traffic_report_model.dart';
import '../services/traffic_report_service.dart';

/// Trafik Rapor Markers Widget'ı
///
/// Harita üzerinde trafik raporlarını gösterir
class TrafficReportMarkers extends StatefulWidget {
  final double latitude;
  final double longitude;
  final double radiusKm;
  final Function(TrafficReport)? onReportTap;

  const TrafficReportMarkers({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    this.onReportTap,
  });

  @override
  State<TrafficReportMarkers> createState() => _TrafficReportMarkersState();
}

class _TrafficReportMarkersState extends State<TrafficReportMarkers> {
  List<TrafficReport> _reports = [];

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    final reports = await TrafficReportService.getActiveReportsInArea(
      latitude: widget.latitude,
      longitude: widget.longitude,
      radiusKm: widget.radiusKm,
    );

    if (mounted) {
      setState(() {
        _reports = reports;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TrafficReport>>(
      stream: TrafficReportService.listenToReportsInArea(
        latitude: widget.latitude,
        longitude: widget.longitude,
        radiusKm: widget.radiusKm,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          _reports = snapshot.data!;
        }

        return MarkerLayer(
          markers: _reports
              .map((report) => _buildReportMarker(report))
              .toList(),
        );
      },
    );
  }

  Marker _buildReportMarker(TrafficReport report) {
    return Marker(
      point: LatLng(report.latitude, report.longitude),
      width: 40,
      height: 40,
      child: GestureDetector(
        onTap: () => widget.onReportTap?.call(report),
        child: Container(
          decoration: BoxDecoration(
            color: _getSeverityColor(report.severityColor),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Text(
              report.reportTypeIcon,
              style: const TextStyle(fontSize: 20),
            ),
          ),
        ),
      ),
    );
  }

  Color _getSeverityColor(String colorName) {
    switch (colorName) {
      case 'green':
        return Colors.green;
      case 'orange':
        return Colors.orange;
      case 'red':
        return Colors.red;
      case 'darkred':
        return Colors.red.shade800;
      default:
        return Colors.grey;
    }
  }
}

/// Trafik Rapor Detay Popup'ı
class TrafficReportPopup extends StatelessWidget {
  final TrafficReport report;
  final VoidCallback? onClose;

  const TrafficReportPopup({super.key, required this.report, this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Başlık
          Row(
            children: [
              Text(report.reportTypeIcon, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.reportTypeText,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _getSeverityColor(report.severityColor),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          report.severityText,
                          style: TextStyle(
                            color: _getSeverityColor(report.severityColor),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
            ],
          ),
          const SizedBox(height: 12),

          // Açıklama
          Text(report.description, style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 12),

          // Alt bilgiler
          Row(
            children: [
              Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
              const SizedBox(width: 4),
              Text(
                _formatTimeAgo(report.timestamp),
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const Spacer(),
              Row(
                children: [
                  IconButton(
                    onPressed: () => _voteOnReport(context, report.id, true),
                    icon: const Icon(Icons.thumb_up, size: 16),
                    color: Colors.green,
                  ),
                  Text(
                    '${report.upvotes}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => _voteOnReport(context, report.id, false),
                    icon: const Icon(Icons.thumb_down, size: 16),
                    color: Colors.red,
                  ),
                  Text(
                    '${report.downvotes}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _voteOnReport(
    BuildContext context,
    String reportId,
    bool isUpvote,
  ) async {
    try {
      await TrafficReportService.voteOnReport(
        reportId: reportId,
        isUpvote: isUpvote,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Oylama hatası: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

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

  Color _getSeverityColor(String colorName) {
    switch (colorName) {
      case 'green':
        return Colors.green;
      case 'orange':
        return Colors.orange;
      case 'red':
        return Colors.red;
      case 'darkred':
        return Colors.red.shade800;
      default:
        return Colors.grey;
    }
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

/// Trafik Raporu Modeli
class TrafficReport {
  final String id;
  final String userId;
  final double latitude;
  final double longitude;
  final String
  reportType; // 'kaza', 'yol_calismasi', 'trafik_tikali', 'etkinlik', 'hava_durumu', 'diger'
  final String severity; // 'dusuk', 'orta', 'yuksek', 'kritik'
  final String description;
  final String? imageUrl;
  final DateTime timestamp;
  final DateTime? resolvedAt;
  final bool isActive;
  final int upvotes;
  final int downvotes;
  final Map<String, dynamic>? metadata;

  TrafficReport({
    required this.id,
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.reportType,
    required this.severity,
    required this.description,
    this.imageUrl,
    required this.timestamp,
    this.resolvedAt,
    this.isActive = true,
    this.upvotes = 0,
    this.downvotes = 0,
    this.metadata,
  });

  factory TrafficReport.fromMap(Map<String, dynamic> map) {
    return TrafficReport(
      id: map['id'] ?? '',
      userId: map['userId'] ?? '',
      latitude: (map['latitude'] ?? 0.0).toDouble(),
      longitude: (map['longitude'] ?? 0.0).toDouble(),
      reportType: map['reportType'] ?? '',
      severity: map['severity'] ?? 'orta',
      description: map['description'] ?? '',
      imageUrl: map['imageUrl'],
      timestamp: (map['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      resolvedAt: (map['resolvedAt'] as Timestamp?)?.toDate(),
      isActive: map['isActive'] ?? true,
      upvotes: map['upvotes'] ?? 0,
      downvotes: map['downvotes'] ?? 0,
      metadata: map['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'latitude': latitude,
      'longitude': longitude,
      'reportType': reportType,
      'severity': severity,
      'description': description,
      'imageUrl': imageUrl,
      'timestamp': Timestamp.fromDate(timestamp),
      'resolvedAt': resolvedAt != null ? Timestamp.fromDate(resolvedAt!) : null,
      'isActive': isActive,
      'upvotes': upvotes,
      'downvotes': downvotes,
      'metadata': metadata,
    };
  }

  factory TrafficReport.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    data['id'] = doc.id;
    return TrafficReport.fromMap(data);
  }

  /// Rapor türü metin formatı
  String get reportTypeText {
    switch (reportType) {
      case 'kaza':
        return 'Trafik Kazası';
      case 'yol_calismasi':
        return 'Yol Çalışması';
      case 'trafik_tikali':
        return 'Trafik Tıkalı';
      case 'etkinlik':
        return 'Etkinlik';
      case 'hava_durumu':
        return 'Hava Durumu';
      case 'diger':
        return 'Diğer';
      default:
        return 'Bilinmeyen';
    }
  }

  /// Şiddet seviyesi metin formatı
  String get severityText {
    switch (severity) {
      case 'dusuk':
        return 'Düşük';
      case 'orta':
        return 'Orta';
      case 'yuksek':
        return 'Yüksek';
      case 'kritik':
        return 'Kritik';
      default:
        return 'Orta';
    }
  }

  /// Şiddet seviyesi rengi
  String get severityColor {
    switch (severity) {
      case 'dusuk':
        return 'green';
      case 'orta':
        return 'orange';
      case 'yuksek':
        return 'red';
      case 'kritik':
        return 'darkred';
      default:
        return 'orange';
    }
  }

  /// Rapor türü ikonu
  String get reportTypeIcon {
    switch (reportType) {
      case 'kaza':
        return '🚗💥';
      case 'yol_calismasi':
        return '🚧';
      case 'trafik_tikali':
        return '🚦';
      case 'etkinlik':
        return '🎪';
      case 'hava_durumu':
        return '🌧️';
      case 'diger':
        return '⚠️';
      default:
        return '❓';
    }
  }

  /// Güvenilirlik skoru (0-1 arası)
  double get reliabilityScore {
    if (upvotes + downvotes == 0) return 0.5;
    return upvotes / (upvotes + downvotes);
  }

  /// Rapor yaşı (saat cinsinden)
  double get ageInHours {
    return DateTime.now().difference(timestamp).inHours.toDouble();
  }

  /// Rapor durumu
  String get statusText {
    if (!isActive) return 'Çözüldü';
    if (ageInHours > 24) return 'Eski';
    if (ageInHours > 6) return 'Orta';
    return 'Yeni';
  }

  TrafficReport copyWith({
    String? id,
    String? userId,
    double? latitude,
    double? longitude,
    String? reportType,
    String? severity,
    String? description,
    String? imageUrl,
    DateTime? timestamp,
    DateTime? resolvedAt,
    bool? isActive,
    int? upvotes,
    int? downvotes,
    Map<String, dynamic>? metadata,
  }) {
    return TrafficReport(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      reportType: reportType ?? this.reportType,
      severity: severity ?? this.severity,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      timestamp: timestamp ?? this.timestamp,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      isActive: isActive ?? this.isActive,
      upvotes: upvotes ?? this.upvotes,
      downvotes: downvotes ?? this.downvotes,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Rapor Türü Enum
enum ReportType {
  kaza('kaza', 'Trafik Kazası', '🚗💥'),
  yolCalismasi('yol_calismasi', 'Yol Çalışması', '🚧'),
  trafikTikali('trafik_tikali', 'Trafik Tıkalı', '🚦'),
  etkinlik('etkinlik', 'Etkinlik', '🎪'),
  havaDurumu('hava_durumu', 'Hava Durumu', '🌧️'),
  diger('diger', 'Diğer', '⚠️');

  const ReportType(this.value, this.label, this.icon);
  final String value;
  final String label;
  final String icon;
}

/// Şiddet Seviyesi Enum
enum SeverityLevel {
  dusuk('dusuk', 'Düşük', 'green'),
  orta('orta', 'Orta', 'orange'),
  yuksek('yuksek', 'Yüksek', 'red'),
  kritik('kritik', 'Kritik', 'darkred');

  const SeverityLevel(this.value, this.label, this.color);
  final String value;
  final String label;
  final String color;
}

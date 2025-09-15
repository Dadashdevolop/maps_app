import 'package:cloud_firestore/cloud_firestore.dart';

/// Arı algoritması ile optimize edilmiş rota modeli
class BeeRoute {
  final String id;
  final double distance; // metre cinsinden
  final double duration; // saniye cinsinden
  final double fitness; // algoritma fitness değeri
  final String algorithm; // kullanılan algoritma
  final double confidence; // güven skoru (0-1)
  final Map<String, dynamic>? metadata; // ek veriler

  BeeRoute({
    required this.id,
    required this.distance,
    required this.duration,
    required this.fitness,
    required this.algorithm,
    required this.confidence,
    this.metadata,
  });

  factory BeeRoute.fromMap(Map<String, dynamic> map) {
    return BeeRoute(
      id: map['id'] ?? '',
      distance: (map['distance'] ?? 0.0).toDouble(),
      duration: (map['duration'] ?? 0.0).toDouble(),
      fitness: (map['fitness'] ?? 0.0).toDouble(),
      algorithm: map['algorithm'] ?? 'bee_colony',
      confidence: (map['confidence'] ?? 0.0).toDouble(),
      metadata: map['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'distance': distance,
      'duration': duration,
      'fitness': fitness,
      'algorithm': algorithm,
      'confidence': confidence,
      'metadata': metadata,
    };
  }

  factory BeeRoute.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return BeeRoute.fromMap(data);
  }

  /// Mesafe metin formatı
  String get distanceText {
    if (distance < 1000) {
      return '${distance.round()} m';
    }
    return '${(distance / 1000).toStringAsFixed(1)} km';
  }

  /// Süre metin formatı
  String get durationText {
    final minutes = (duration / 60).round();
    if (minutes < 60) {
      return '$minutes dk';
    }
    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;
    return '${hours}s ${remainingMinutes}dk';
  }

  /// Güven skoru metin formatı
  String get confidenceText {
    final percentage = (confidence * 100).round();
    return '%$percentage güven';
  }

  /// Fitness skoru metin formatı
  String get fitnessText {
    return '${fitness.toStringAsFixed(2)} puan';
  }

  BeeRoute copyWith({
    String? id,
    double? distance,
    double? duration,
    double? fitness,
    String? algorithm,
    double? confidence,
    Map<String, dynamic>? metadata,
  }) {
    return BeeRoute(
      id: id ?? this.id,
      distance: distance ?? this.distance,
      duration: duration ?? this.duration,
      fitness: fitness ?? this.fitness,
      algorithm: algorithm ?? this.algorithm,
      confidence: confidence ?? this.confidence,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Kullanıcı rota geçmişi modeli
class UserRouteHistory {
  final String id;
  final String userId;
  final Map<String, dynamic> routeData;
  final double userSatisfaction; // 0-1 arası
  final String selectedRouteId;
  final DateTime timestamp;
  final Map<String, dynamic>? context;

  UserRouteHistory({
    required this.id,
    required this.userId,
    required this.routeData,
    required this.userSatisfaction,
    required this.selectedRouteId,
    required this.timestamp,
    this.context,
  });

  factory UserRouteHistory.fromMap(Map<String, dynamic> map) {
    return UserRouteHistory(
      id: map['id'] ?? '',
      userId: map['userId'] ?? '',
      routeData: map['routeData'] as Map<String, dynamic>? ?? {},
      userSatisfaction: (map['userSatisfaction'] ?? 0.0).toDouble(),
      selectedRouteId: map['selectedRouteId'] ?? '',
      timestamp: (map['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      context: map['context'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'routeData': routeData,
      'userSatisfaction': userSatisfaction,
      'selectedRouteId': selectedRouteId,
      'timestamp': Timestamp.fromDate(timestamp),
      'context': context,
    };
  }

  factory UserRouteHistory.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    data['id'] = doc.id;
    return UserRouteHistory.fromMap(data);
  }
}

/// Kullanıcı geri bildirimi modeli
class UserFeedback {
  final String id;
  final String userId;
  final String routeId;
  final double satisfaction; // 0-1 arası
  final String feedback;
  final Map<String, dynamic> context;
  final DateTime timestamp;

  UserFeedback({
    required this.id,
    required this.userId,
    required this.routeId,
    required this.satisfaction,
    required this.feedback,
    required this.context,
    required this.timestamp,
  });

  factory UserFeedback.fromMap(Map<String, dynamic> map) {
    return UserFeedback(
      id: map['id'] ?? '',
      userId: map['userId'] ?? '',
      routeId: map['routeId'] ?? '',
      satisfaction: (map['satisfaction'] ?? 0.0).toDouble(),
      feedback: map['feedback'] ?? '',
      context: map['context'] as Map<String, dynamic>? ?? {},
      timestamp: (map['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'routeId': routeId,
      'satisfaction': satisfaction,
      'feedback': feedback,
      'context': context,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }

  factory UserFeedback.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    data['id'] = doc.id;
    return UserFeedback.fromMap(data);
  }

  /// Memnuniyet seviyesi metin formatı
  String get satisfactionText {
    if (satisfaction >= 0.8) return 'Çok Memnun';
    if (satisfaction >= 0.6) return 'Memnun';
    if (satisfaction >= 0.4) return 'Orta';
    if (satisfaction >= 0.2) return 'Memnun Değil';
    return 'Hiç Memnun Değil';
  }

  /// Memnuniyet rengi
  String get satisfactionColor {
    if (satisfaction >= 0.8) return 'green';
    if (satisfaction >= 0.6) return 'lightgreen';
    if (satisfaction >= 0.4) return 'orange';
    if (satisfaction >= 0.2) return 'red';
    return 'darkred';
  }
}

/// Model performans metrikleri
class ModelPerformanceMetrics {
  final int totalFeedbacks;
  final double averageSatisfaction;
  final double positiveFeedbackRate;
  final double accuracy;
  final DateTime lastUpdated;
  final Map<String, dynamic> additionalMetrics;

  ModelPerformanceMetrics({
    required this.totalFeedbacks,
    required this.averageSatisfaction,
    required this.positiveFeedbackRate,
    required this.accuracy,
    required this.lastUpdated,
    this.additionalMetrics = const {},
  });

  factory ModelPerformanceMetrics.fromMap(Map<String, dynamic> map) {
    return ModelPerformanceMetrics(
      totalFeedbacks: map['total_feedbacks'] ?? 0,
      averageSatisfaction: (map['average_satisfaction'] ?? 0.0).toDouble(),
      positiveFeedbackRate: (map['positive_feedback_rate'] ?? 0.0).toDouble(),
      accuracy: (map['accuracy'] ?? 0.0).toDouble(),
      lastUpdated: DateTime.parse(
        map['last_updated'] ?? DateTime.now().toIso8601String(),
      ),
      additionalMetrics:
          map['additional_metrics'] as Map<String, dynamic>? ?? {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'total_feedbacks': totalFeedbacks,
      'average_satisfaction': averageSatisfaction,
      'positive_feedback_rate': positiveFeedbackRate,
      'accuracy': accuracy,
      'last_updated': lastUpdated.toIso8601String(),
      'additional_metrics': additionalMetrics,
    };
  }

  /// Performans durumu
  String get performanceStatus {
    if (averageSatisfaction >= 0.8 && positiveFeedbackRate >= 0.8) {
      return 'Mükemmel';
    } else if (averageSatisfaction >= 0.6 && positiveFeedbackRate >= 0.6) {
      return 'İyi';
    } else if (averageSatisfaction >= 0.4 && positiveFeedbackRate >= 0.4) {
      return 'Orta';
    } else {
      return 'Geliştirilmeli';
    }
  }
}

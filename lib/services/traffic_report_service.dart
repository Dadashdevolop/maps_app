import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/traffic_report_model.dart';

/// Trafik Rapor Servisi
///
/// Bu servis, kullanıcıların trafik raporlarını yönetir ve
/// arı algoritması için veri sağlar.
class TrafficReportService {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  /// Yeni trafik raporu oluştur
  static Future<String> createTrafficReport({
    required double latitude,
    required double longitude,
    required ReportType reportType,
    required SeverityLevel severity,
    required String description,
    String? imageUrl,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Kullanıcı giriş yapmamış');

      final reportId = _db.collection('traffic_reports').doc().id;

      final report = TrafficReport(
        id: reportId,
        userId: user.uid,
        latitude: latitude,
        longitude: longitude,
        reportType: reportType.value,
        severity: severity.value,
        description: description,
        imageUrl: imageUrl,
        timestamp: DateTime.now(),
        isActive: true,
        upvotes: 0,
        downvotes: 0,
        metadata: metadata,
      );

      await _db.collection('traffic_reports').doc(reportId).set(report.toMap());

      // Arı algoritması için veri güncellemesi tetikle
      await _updateTrafficDataForBeeAlgorithm(report);

      print('✅ Trafik raporu oluşturuldu: $reportId');
      return reportId;
    } catch (e) {
      print('❌ Trafik raporu oluşturma hatası: $e');
      rethrow;
    }
  }

  /// Belirli bir bölgedeki aktif raporları al
  static Future<List<TrafficReport>> getActiveReportsInArea({
    required double latitude,
    required double longitude,
    required double radiusKm,
    int limit = 50,
  }) async {
    try {
      // Basit mesafe hesaplama için geçici çözüm
      // Gerçek uygulamada GeoFirestore kullanılmalı
      final snapshot = await _db
          .collection('traffic_reports')
          .where('isActive', isEqualTo: true)
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .get();

      final reports = snapshot.docs
          .map((doc) => TrafficReport.fromFirestore(doc))
          .toList();

      // Mesafeye göre filtrele
      return reports.where((report) {
        final distance = _calculateDistance(
          latitude,
          longitude,
          report.latitude,
          report.longitude,
        );
        return distance <= radiusKm;
      }).toList();
    } catch (e) {
      print('❌ Rapor alma hatası: $e');
      return [];
    }
  }

  /// Raporu oylayın (upvote/downvote)
  static Future<void> voteOnReport({
    required String reportId,
    required bool isUpvote,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Kullanıcı giriş yapmamış');

      final reportRef = _db.collection('traffic_reports').doc(reportId);

      await _db.runTransaction((transaction) async {
        final snapshot = await transaction.get(reportRef);
        if (!snapshot.exists) throw Exception('Rapor bulunamadı');

        final report = TrafficReport.fromFirestore(snapshot);
        final newUpvotes = isUpvote ? report.upvotes + 1 : report.upvotes;
        final newDownvotes = isUpvote ? report.downvotes : report.downvotes + 1;

        transaction.update(reportRef, {
          'upvotes': newUpvotes,
          'downvotes': newDownvotes,
        });
      });

      print('✅ Rapor oylandı: $reportId');
    } catch (e) {
      print('❌ Rapor oylama hatası: $e');
      rethrow;
    }
  }

  /// Raporu çözüldü olarak işaretle
  static Future<void> resolveReport(String reportId) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Kullanıcı giriş yapmamış');

      await _db.collection('traffic_reports').doc(reportId).update({
        'isActive': false,
        'resolvedAt': FieldValue.serverTimestamp(),
      });

      print('✅ Rapor çözüldü: $reportId');
    } catch (e) {
      print('❌ Rapor çözme hatası: $e');
      rethrow;
    }
  }

  /// Kullanıcının raporlarını al
  static Future<List<TrafficReport>> getUserReports({int limit = 20}) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Kullanıcı giriş yapmamış');

      final snapshot = await _db
          .collection('traffic_reports')
          .where('userId', isEqualTo: user.uid)
          .orderBy('timestamp', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => TrafficReport.fromFirestore(doc))
          .toList();
    } catch (e) {
      print('❌ Kullanıcı raporları alma hatası: $e');
      return [];
    }
  }

  /// Rapor istatistiklerini al
  static Future<Map<String, dynamic>> getReportStatistics() async {
    try {
      final now = DateTime.now();
      final last24Hours = now.subtract(const Duration(hours: 24));
      final last7Days = now.subtract(const Duration(days: 7));

      // Son 24 saatteki raporlar
      final last24hSnapshot = await _db
          .collection('traffic_reports')
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(last24Hours),
          )
          .get();

      // Son 7 gündeki raporlar
      final last7dSnapshot = await _db
          .collection('traffic_reports')
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(last7Days),
          )
          .get();

      // Aktif raporlar
      final activeSnapshot = await _db
          .collection('traffic_reports')
          .where('isActive', isEqualTo: true)
          .get();

      // Rapor türlerine göre dağılım
      final reportTypes = <String, int>{};
      for (final doc in last7dSnapshot.docs) {
        final report = TrafficReport.fromFirestore(doc);
        reportTypes[report.reportType] =
            (reportTypes[report.reportType] ?? 0) + 1;
      }

      return {
        'last24Hours': last24hSnapshot.docs.length,
        'last7Days': last7dSnapshot.docs.length,
        'activeReports': activeSnapshot.docs.length,
        'reportTypes': reportTypes,
        'lastUpdated': now.toIso8601String(),
      };
    } catch (e) {
      print('❌ İstatistik alma hatası: $e');
      return {'error': e.toString()};
    }
  }

  /// Arı algoritması için trafik verilerini güncelle
  static Future<void> _updateTrafficDataForBeeAlgorithm(
    TrafficReport report,
  ) async {
    try {
      // Raporu arı algoritması için özel koleksiyona kaydet
      await _db.collection('bee_algorithm_traffic_data').add({
        'reportId': report.id,
        'latitude': report.latitude,
        'longitude': report.longitude,
        'reportType': report.reportType,
        'severity': report.severity,
        'impactScore': _calculateImpactScore(report),
        'timestamp': FieldValue.serverTimestamp(),
        'source': 'user_report',
      });

      print('✅ Arı algoritması trafik verisi güncellendi');
    } catch (e) {
      print('❌ Arı algoritması veri güncelleme hatası: $e');
    }
  }

  /// Rapor etki skorunu hesapla (0-1 arası)
  static double _calculateImpactScore(TrafficReport report) {
    double baseScore = 0.5;

    // Rapor türüne göre etki
    switch (report.reportType) {
      case 'kaza':
        baseScore = 0.9;
        break;
      case 'yol_calismasi':
        baseScore = 0.7;
        break;
      case 'trafik_tikali':
        baseScore = 0.6;
        break;
      case 'etkinlik':
        baseScore = 0.4;
        break;
      case 'hava_durumu':
        baseScore = 0.3;
        break;
      case 'diger':
        baseScore = 0.2;
        break;
    }

    // Şiddet seviyesine göre çarpan
    switch (report.severity) {
      case 'dusuk':
        baseScore *= 0.5;
        break;
      case 'orta':
        baseScore *= 0.75;
        break;
      case 'yuksek':
        baseScore *= 1.0;
        break;
      case 'kritik':
        baseScore *= 1.5;
        break;
    }

    // Rapor yaşına göre azaltma
    final ageInHours = DateTime.now().difference(report.timestamp).inHours;
    if (ageInHours > 24) {
      baseScore *= 0.5;
    } else if (ageInHours > 6) {
      baseScore *= 0.8;
    }

    return baseScore.clamp(0.0, 1.0);
  }

  /// İki nokta arası mesafe hesapla (km)
  static double _calculateDistance(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadius = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLng = _deg2rad(lng2 - lng1);
    final a =
        (dLat / 2) * (dLat / 2) +
        (lat1 * 3.14159 / 180) *
            (lat2 * 3.14159 / 180) *
            (dLng / 2) *
            (dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _deg2rad(double deg) => deg * (3.14159 / 180.0);

  /// Gerçek zamanlı rapor dinleyicisi
  static Stream<List<TrafficReport>> listenToReportsInArea({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) {
    return _db
        .collection('traffic_reports')
        .where('isActive', isEqualTo: true)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
          final reports = snapshot.docs
              .map((doc) => TrafficReport.fromFirestore(doc))
              .toList();

          // Mesafeye göre filtrele
          return reports.where((report) {
            final distance = _calculateDistance(
              latitude,
              longitude,
              report.latitude,
              report.longitude,
            );
            return distance <= radiusKm;
          }).toList();
        });
  }
}

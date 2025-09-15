# 🚨 Trafik Rapor Sistemi

Bu dokümantasyon, Maps App uygulamasının kullanıcı tabanlı trafik rapor sistemini açıklar.

## 📋 **Sistem Özellikleri**

### **1. Gerçek Zamanlı Rapor Verme**
- **Konum Tabanlı**: Kullanıcının mevcut konumuna göre rapor
- **Çoklu Rapor Türü**: 6 farklı trafik durumu kategorisi
- **Şiddet Seviyesi**: 4 farklı etki seviyesi
- **Açıklama**: Detaylı rapor açıklaması

### **2. Rapor Türleri**
```dart
enum ReportType {
  kaza('kaza', 'Trafik Kazası', '🚗💥'),
  yolCalismasi('yol_calismasi', 'Yol Çalışması', '🚧'),
  trafikTikali('trafik_tikali', 'Trafik Tıkalı', '🚦'),
  etkinlik('etkinlik', 'Etkinlik', '🎪'),
  havaDurumu('hava_durumu', 'Hava Durumu', '🌧️'),
  diger('diger', 'Diğer', '⚠️');
}
```

### **3. Şiddet Seviyeleri**
```dart
enum SeverityLevel {
  dusuk('dusuk', 'Düşük', 'green'),
  orta('orta', 'Orta', 'orange'),
  yuksek('yuksek', 'Yüksek', 'red'),
  kritik('kritik', 'Kritik', 'darkred');
}
```

## 🏗️ **Sistem Mimarisi**

### **1. Veri Modelleri**
```dart
class TrafficReport {
  final String id;
  final String userId;
  final double latitude;
  final double longitude;
  final String reportType;
  final String severity;
  final String description;
  final DateTime timestamp;
  final bool isActive;
  final int upvotes;
  final int downvotes;
  final double reliabilityScore;
}
```

### **2. Servis Katmanı**
- **TrafficReportService**: Rapor CRUD işlemleri
- **Rapor Doğrulama**: Konum ve veri doğrulama
- **Etki Hesaplama**: Rapor etki skoru hesaplama
- **Güvenilirlik**: Upvote/downvote sistemi

### **3. UI Bileşenleri**
- **TrafficReportDialog**: Rapor verme dialog'u
- **TrafficReportsList**: Rapor listesi widget'ı
- **Rapor Kartları**: Görsel rapor gösterimi

## 🔄 **Veri Akışı**

### **1. Rapor Oluşturma**
```
Kullanıcı → Dialog → Validation → Firebase → Arı Algoritması
```

### **2. Rapor Görüntüleme**
```
Firebase → Stream → UI → Real-time Updates
```

### **3. Rapor Doğrulama**
```
Upvote/Downvote → Güvenilirlik Skoru → Algoritma Ağırlığı
```

## 🤖 **Arı Algoritması Entegrasyonu**

### **1. Rapor Etki Hesaplama**
```dart
double _calculateUserReportsImpact(List<dynamic> userReports) {
  // Rapor türü ağırlığı
  // Şiddet seviyesi çarpanı
  // Güvenilirlik skoru
  // Zaman faktörü
}
```

### **2. Fitness Fonksiyonu Güncellemesi**
```dart
// Kullanıcı raporları etkisi
final userReportsImpact = trafficData['user_reports_impact'] ?? 0.0;
score -= userReportsImpact * 0.5; // %50 ağırlık
```

### **3. Rapor Ağırlıkları**
- **Trafik Kazası**: %90 etki
- **Yol Çalışması**: %70 etki
- **Trafik Tıkalı**: %60 etki
- **Etkinlik**: %40 etki
- **Hava Durumu**: %30 etki
- **Diğer**: %20 etki

## 📊 **Firebase Koleksiyonları**

### **1. traffic_reports**
```javascript
{
  id: "report_id",
  userId: "user_id",
  latitude: 41.0082,
  longitude: 28.9784,
  reportType: "kaza",
  severity: "yuksek",
  description: "Araç kazası",
  timestamp: "2024-01-01T10:00:00Z",
  isActive: true,
  upvotes: 5,
  downvotes: 1,
  metadata: {}
}
```

### **2. bee_algorithm_traffic_data**
```javascript
{
  reportId: "report_id",
  latitude: 41.0082,
  longitude: 28.9784,
  reportType: "kaza",
  severity: "yuksek",
  impactScore: 0.85,
  timestamp: "2024-01-01T10:00:00Z",
  source: "user_report"
}
```

## 🔐 **Güvenlik ve Doğrulama**

### **1. Firebase Kuralları**
```javascript
match /traffic_reports/{docId} {
  allow create: if isOwnerReq() &&
    request.resource.data.keys().hasAll(['userId','latitude','longitude','reportType','severity','description','timestamp']);
  allow read: if isSignedIn();
  allow update: if isOwner() && 
    request.writeFields.hasOnly(['upvotes','downvotes','isActive','resolvedAt']);
  allow delete: if false;
}
```

### **2. Veri Doğrulama**
- **Konum Kontrolü**: Geçerli koordinat aralığı
- **Metin Kontrolü**: Açıklama uzunluk sınırı
- **Tür Kontrolü**: Geçerli rapor türü
- **Şiddet Kontrolü**: Geçerli şiddet seviyesi

## 📈 **Performans Metrikleri**

### **1. Rapor İstatistikleri**
- **Günlük Rapor Sayısı**: Son 24 saat
- **Haftalık Rapor Sayısı**: Son 7 gün
- **Aktif Rapor Sayısı**: Çözülmemiş raporlar
- **Rapor Türü Dağılımı**: Kategori bazlı istatistik

### **2. Güvenilirlik Metrikleri**
- **Upvote/Downvote Oranı**: Rapor kalitesi
- **Güvenilirlik Skoru**: 0-1 arası değer
- **Rapor Yaşı**: Zaman bazlı etki azalması

### **3. Algoritma Performansı**
- **Rapor Etki Ağırlığı**: %50
- **Gerçek Zamanlı Güncelleme**: Anlık etki
- **Rota Optimizasyonu**: Rapor bazlı kaçınma

## 🎯 **Kullanıcı Deneyimi**

### **1. Rapor Verme Süreci**
1. **Konum Tespiti**: Otomatik GPS konumu
2. **Tür Seçimi**: Görsel kategori seçimi
3. **Şiddet Belirleme**: Renk kodlu seviye seçimi
4. **Açıklama**: Detaylı bilgi girişi
5. **Gönderim**: Anlık Firebase kaydı

### **2. Rapor Görüntüleme**
- **Gerçek Zamanlı**: Stream tabanlı güncelleme
- **Filtreleme**: Konum bazlı filtreleme
- **Sıralama**: Zaman ve güvenilirlik bazlı
- **Etkileşim**: Upvote/downvote sistemi

### **3. Görsel Tasarım**
- **Emoji İkonlar**: Kategori tanımlama
- **Renk Kodları**: Şiddet seviyesi gösterimi
- **Kart Tasarımı**: Modern ve kullanıcı dostu
- **Responsive**: Tüm ekran boyutları

## 🔧 **Teknik Detaylar**

### **1. Bağımlılıklar**
```yaml
dependencies:
  cloud_firestore: ^4.15.8
  firebase_auth: ^4.17.8
  geolocator: ^10.1.0
  http: ^1.1.2
```

### **2. API Endpoints**
- **Rapor Oluşturma**: `POST /traffic_reports`
- **Rapor Listeleme**: `GET /traffic_reports`
- **Rapor Oylama**: `PUT /traffic_reports/{id}/vote`
- **Rapor Çözme**: `PUT /traffic_reports/{id}/resolve`

### **3. Veri Saklama**
- **Saklama Süresi**: 30 gün
- **Arşivleme**: Otomatik eski rapor arşivleme
- **Temizleme**: Günlük veri temizleme

## 🚀 **Kullanım Kılavuzu**

### **1. Rapor Verme**
```dart
// Rapor oluşturma
await TrafficReportService.createTrafficReport(
  latitude: 41.0082,
  longitude: 28.9784,
  reportType: ReportType.kaza,
  severity: SeverityLevel.yuksek,
  description: 'Araç kazası, trafik tıkalı',
);
```

### **2. Rapor Listeleme**
```dart
// Bölgesel rapor alma
final reports = await TrafficReportService.getActiveReportsInArea(
  latitude: 41.0082,
  longitude: 28.9784,
  radiusKm: 3.0,
);
```

### **3. Rapor Oylama**
```dart
// Rapor oylama
await TrafficReportService.voteOnReport(
  reportId: 'report_id',
  isUpvote: true,
);
```

## 📱 **Mobil Uygulama Entegrasyonu**

### **1. Ana Ekran Butonu**
```dart
ElevatedButton.icon(
  onPressed: _showTrafficReportDialog,
  icon: Icon(Icons.report_problem),
  label: Text('Rapor Ver'),
)
```

### **2. Dialog Gösterimi**
```dart
showDialog(
  context: context,
  builder: (context) => TrafficReportDialog(
    latitude: currentLatitude,
    longitude: currentLongitude,
  ),
);
```

### **3. Gerçek Zamanlı Güncelleme**
```dart
StreamBuilder<List<TrafficReport>>(
  stream: TrafficReportService.listenToReportsInArea(
    latitude: latitude,
    longitude: longitude,
    radiusKm: radiusKm,
  ),
  builder: (context, snapshot) {
    // UI güncelleme
  },
)
```

## 🔮 **Gelecek Geliştirmeler**

### **1. Gelişmiş Özellikler**
- **Fotoğraf Ekleme**: Rapor ile birlikte görsel
- **Ses Kaydı**: Sesli rapor özelliği
- **Otomatik Tespit**: AI tabanlı trafik tespiti
- **Sosyal Paylaşım**: Rapor paylaşım özelliği

### **2. Analitik Geliştirmeler**
- **Heat Map**: Rapor yoğunluk haritası
- **Trend Analizi**: Zaman bazlı analiz
- **Tahmin Modelleri**: Gelecek trafik tahmini
- **Performans Metrikleri**: Detaylı istatistikler

### **3. Entegrasyon Geliştirmeleri**
- **Harita Entegrasyonu**: Görsel rapor gösterimi
- **Bildirim Sistemi**: Anlık uyarılar
- **API Genişletme**: Dış sistem entegrasyonu
- **Web Dashboard**: Yönetim paneli

## 📞 **Destek ve İletişim**

### **Teknik Destek**
- **GitHub Issues**: Hata raporlama
- **Email**: tech-support@mapsapp.com
- **Dokümantasyon**: https://docs.mapsapp.com

### **Kullanıcı Desteği**
- **FAQ**: Sık sorulan sorular
- **Video Kılavuz**: Görsel öğreticiler
- **Canlı Destek**: 7/24 destek hattı

---

Bu sistem sayesinde kullanıcılar, gerçek zamanlı trafik durumlarını paylaşarak topluluk odaklı bir navigasyon deneyimi yaşayabilirler! 🚗✨

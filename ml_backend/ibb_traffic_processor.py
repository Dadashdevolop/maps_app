"""
İBB Trafik Yoğunluk Verisi İşleyici
Gerçek İBB verilerini arı algoritması eğitimi için hazırlar
"""

import pandas as pd
import numpy as np
from datetime import datetime, timedelta
import logging
from pathlib import Path
import json

# Logging ayarları
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class IBBTrafficProcessor:
    """İBB trafik verilerini işleyen sınıf"""
    
    def __init__(self, data_directory: str = "data"):
        self.data_directory = Path(data_directory)
        self.data_directory.mkdir(exist_ok=True)
        
    def process_ibb_traffic_data(self, 
                                december_file: str = "istanbul_aralık2024_saatlik_trafik_yogunlugu.csv",
                                january_file: str = "istanbul_ocak2025_saatlik_trafik_yogunlugu.csv"):
        """
        İBB trafik verilerini işle ve eğitim için hazırla
        """
        logger.info("İBB trafik verileri işleniyor...")
        
        try:
            # 1. Aralık 2024 verilerini yükle
            logger.info("Aralık 2024 verileri yükleniyor...")
            dec_data = self._load_ibb_file(december_file)
            logger.info(f"Aralık 2024: {len(dec_data)} kayıt yüklendi")
            
            # 2. Ocak 2025 verilerini yükle
            logger.info("Ocak 2025 verileri yükleniyor...")
            jan_data = self._load_ibb_file(january_file)
            logger.info(f"Ocak 2025: {len(jan_data)} kayıt yüklendi")
            
            # 3. Verileri birleştir
            logger.info("Veriler birleştiriliyor...")
            combined_data = pd.concat([dec_data, jan_data], ignore_index=True)
            logger.info(f"Toplam veri: {len(combined_data)} kayıt")
            
            # 4. Veriyi temizle ve işle
            logger.info("Veri temizleniyor ve işleniyor...")
            processed_data = self._process_traffic_data(combined_data)
            
            # 5. Eğitim için özellikler çıkar
            logger.info("Eğitim özellikleri çıkarılıyor...")
            training_features = self._extract_training_features(processed_data)
            
            # 6. Veriyi kaydet
            logger.info("İşlenmiş veri kaydediliyor...")
            self._save_processed_data(training_features)
            
            # 7. İstatistikleri göster
            self._show_statistics(processed_data, training_features)
            
            logger.info("İBB trafik verisi işleme tamamlandı!")
            return training_features
            
        except Exception as e:
            logger.error(f"Veri işleme hatası: {e}")
            raise
    
    def _load_ibb_file(self, filename: str) -> pd.DataFrame:
        """İBB CSV dosyasını yükle"""
        file_path = self.data_directory / filename
        
        if not file_path.exists():
            raise FileNotFoundError(f"Dosya bulunamadı: {file_path}")
        
        # CSV'yi yükle
        df = pd.read_csv(file_path)
        
        # Sütun isimlerini temizle (tırnak işaretlerini kaldır)
        df.columns = df.columns.str.strip('"')
        
        # Veri tiplerini düzelt
        df['DATE_TIME'] = pd.to_datetime(df['DATE_TIME'])
        df['LATITUDE'] = pd.to_numeric(df['LATITUDE'], errors='coerce')
        df['LONGITUDE'] = pd.to_numeric(df['LONGITUDE'], errors='coerce')
        df['MINIMUM_SPEED'] = pd.to_numeric(df['MINIMUM_SPEED'], errors='coerce')
        df['MAXIMUM_SPEED'] = pd.to_numeric(df['MAXIMUM_SPEED'], errors='coerce')
        df['AVERAGE_SPEED'] = pd.to_numeric(df['AVERAGE_SPEED'], errors='coerce')
        df['NUMBER_OF_VEHICLES'] = pd.to_numeric(df['NUMBER_OF_VEHICLES'], errors='coerce')
        
        # Eksik değerleri temizle
        df = df.dropna()
        
        return df
    
    def _process_traffic_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """Trafik verilerini işle"""
        logger.info("Trafik verileri işleniyor...")
        
        # 1. Trafik yoğunluğu hesapla
        df['TRAFFIC_DENSITY'] = df['NUMBER_OF_VEHICLES'] / df['AVERAGE_SPEED'].clip(lower=1)
        
        # 2. Trafik seviyesi belirle
        df['TRAFFIC_LEVEL'] = pd.cut(
            df['TRAFFIC_DENSITY'],
            bins=[0, 0.5, 1.0, 2.0, float('inf')],
            labels=['light', 'moderate', 'heavy', 'severe']
        )
        
        # 3. Hız kategorisi belirle
        df['SPEED_CATEGORY'] = pd.cut(
            df['AVERAGE_SPEED'],
            bins=[0, 20, 40, 60, 80, float('inf')],
            labels=['very_slow', 'slow', 'moderate', 'fast', 'very_fast']
        )
        
        # 4. Zaman özellikleri ekle
        df['HOUR'] = df['DATE_TIME'].dt.hour
        df['DAY_OF_WEEK'] = df['DATE_TIME'].dt.dayofweek
        df['MONTH'] = df['DATE_TIME'].dt.month
        df['IS_WEEKEND'] = df['DAY_OF_WEEK'].isin([5, 6])
        df['IS_RUSH_HOUR'] = df['HOUR'].isin([7, 8, 9, 17, 18, 19])
        
        # 5. Bölge özellikleri ekle
        df['REGION'] = self._assign_region(df['LATITUDE'], df['LONGITUDE'])
        
        # 6. Trafik durumu skoru hesapla
        df['TRAFFIC_SCORE'] = self._calculate_traffic_score(df)
        
        logger.info(f"İşlenmiş veri: {len(df)} kayıt, {len(df.columns)} sütun")
        
        return df
    
    def _assign_region(self, latitudes: pd.Series, longitudes: pd.Series) -> pd.Series:
        """Koordinatlara göre bölge ata"""
        regions = []
        
        for lat, lng in zip(latitudes, longitudes):
            # İstanbul bölgeleri (basit yaklaşım)
            if 41.0 <= lat <= 41.1 and 28.9 <= lng <= 29.0:
                region = 'Kadıköy'
            elif 41.0 <= lat <= 41.1 and 29.0 <= lng <= 29.1:
                region = 'Beşiktaş'
            elif 41.0 <= lat <= 41.1 and 29.1 <= lng <= 29.2:
                region = 'Şişli'
            elif 41.0 <= lat <= 41.1 and 29.2 <= lng <= 29.3:
                region = 'Fatih'
            elif 41.0 <= lat <= 41.1 and 29.3 <= lng <= 29.4:
                region = 'Beyoğlu'
            elif 41.0 <= lat <= 41.1 and 29.4 <= lng <= 29.5:
                region = 'Üsküdar'
            else:
                region = 'Diğer'
            
            regions.append(region)
        
        return pd.Series(regions)
    
    def _calculate_traffic_score(self, df: pd.DataFrame) -> pd.Series:
        """Trafik durumu skoru hesapla (0-1 arası)"""
        # Hız faktörü (yüksek hız = iyi trafik)
        speed_factor = df['AVERAGE_SPEED'] / 100.0  # 0-1 arası normalize et
        
        # Araç yoğunluğu faktörü (az araç = iyi trafik)
        vehicle_factor = 1.0 - (df['NUMBER_OF_VEHICLES'] / df['NUMBER_OF_VEHICLES'].max())
        
        # Hız değişkenliği faktörü (stabil hız = iyi trafik)
        speed_variance = df['MAXIMUM_SPEED'] - df['MINIMUM_SPEED']
        variance_factor = 1.0 - (speed_variance / speed_variance.max())
        
        # Zaman faktörü (rush hour = kötü trafik)
        time_factor = np.where(df['IS_RUSH_HOUR'], 0.7, 1.0)
        
        # Hafta sonu faktörü
        weekend_factor = np.where(df['IS_WEEKEND'], 1.1, 1.0)
        
        # Toplam skor
        traffic_score = (speed_factor * 0.4 + 
                        vehicle_factor * 0.3 + 
                        variance_factor * 0.2 + 
                        time_factor * 0.1) * weekend_factor
        
        return traffic_score.clip(0, 1)
    
    def _extract_training_features(self, df: pd.DataFrame) -> pd.DataFrame:
        """Eğitim için özellikler çıkar"""
        logger.info("Eğitim özellikleri çıkarılıyor...")
        
        # Temel özellikler
        features = df[['LATITUDE', 'LONGITUDE', 'AVERAGE_SPEED', 'NUMBER_OF_VEHICLES']].copy()
        
        # Trafik özellikleri
        features['TRAFFIC_DENSITY'] = df['TRAFFIC_DENSITY']
        features['TRAFFIC_SCORE'] = df['TRAFFIC_SCORE']
        
        # Kategorik özellikler (one-hot encoding)
        traffic_level_dummies = pd.get_dummies(df['TRAFFIC_LEVEL'], prefix='TRAFFIC_LEVEL')
        speed_category_dummies = pd.get_dummies(df['SPEED_CATEGORY'], prefix='SPEED_CATEGORY')
        region_dummies = pd.get_dummies(df['REGION'], prefix='REGION')
        
        features = pd.concat([features, traffic_level_dummies, speed_category_dummies, region_dummies], axis=1)
        
        # Zaman özellikleri
        features['HOUR'] = df['HOUR']
        features['DAY_OF_WEEK'] = df['DAY_OF_WEEK']
        features['MONTH'] = df['MONTH']
        features['IS_WEEKEND'] = df['IS_WEEKEND'].astype(int)
        features['IS_RUSH_HOUR'] = df['IS_RUSH_HOUR'].astype(int)
        
        # Hız istatistikleri
        features['SPEED_RANGE'] = df['MAXIMUM_SPEED'] - df['MINIMUM_SPEED']
        features['SPEED_CV'] = features['SPEED_RANGE'] / (df['AVERAGE_SPEED'] + 1e-6)  # Coefficient of variation
        
        # Araç yoğunluğu kategorileri
        features['VEHICLE_DENSITY_LOW'] = (df['NUMBER_OF_VEHICLES'] < 50).astype(int)
        features['VEHICLE_DENSITY_MEDIUM'] = ((df['NUMBER_OF_VEHICLES'] >= 50) & (df['NUMBER_OF_VEHICLES'] < 150)).astype(int)
        features['VEHICLE_DENSITY_HIGH'] = (df['NUMBER_OF_VEHICLES'] >= 150).astype(int)
        
        logger.info(f"Eğitim özellikleri: {len(features)} kayıt, {len(features.columns)} özellik")
        
        return features
    
    def _save_processed_data(self, features: pd.DataFrame):
        """İşlenmiş veriyi kaydet"""
        # Ana veri
        features.to_csv(self.data_directory / "processed_ibb_traffic.csv", index=False)
        
        # Özellik isimleri
        feature_names = features.columns.tolist()
        with open(self.data_directory / "ibb_feature_names.json", 'w') as f:
            json.dump(feature_names, f, indent=2)
        
        # Veri istatistikleri
        stats = {
            'total_records': len(features),
            'total_features': len(features.columns),
            'date_range': {
                'start': features.index.min() if hasattr(features.index, 'min') else 'N/A',
                'end': features.index.max() if hasattr(features.index, 'max') else 'N/A'
            },
            'feature_list': feature_names
        }
        
        with open(self.data_directory / "ibb_data_stats.json", 'w') as f:
            json.dump(stats, f, indent=2)
        
        logger.info("İşlenmiş veri kaydedildi")
    
    def _show_statistics(self, processed_data: pd.DataFrame, features: pd.DataFrame):
        """Veri istatistiklerini göster"""
        print("\n" + "="*60)
        print("İBB TRAFİK VERİSİ İSTATİSTİKLERİ")
        print("="*60)
        
        print(f"Toplam Kayıt Sayısı: {len(processed_data):,}")
        print(f"Özellik Sayısı: {len(features.columns)}")
        print(f"Tarih Aralığı: {processed_data['DATE_TIME'].min()} - {processed_data['DATE_TIME'].max()}")
        
        print(f"\nTrafik Seviyeleri:")
        traffic_counts = processed_data['TRAFFIC_LEVEL'].value_counts()
        for level, count in traffic_counts.items():
            print(f"  {level}: {count:,} ({count/len(processed_data)*100:.1f}%)")
        
        print(f"\nHız İstatistikleri:")
        print(f"  Ortalama Hız: {processed_data['AVERAGE_SPEED'].mean():.1f} km/h")
        print(f"  Min Hız: {processed_data['AVERAGE_SPEED'].min():.1f} km/h")
        print(f"  Max Hız: {processed_data['AVERAGE_SPEED'].max():.1f} km/h")
        
        print(f"\nAraç Sayısı İstatistikleri:")
        print(f"  Ortalama Araç: {processed_data['NUMBER_OF_VEHICLES'].mean():.1f}")
        print(f"  Max Araç: {processed_data['NUMBER_OF_VEHICLES'].max():,}")
        
        print(f"\nBölge Dağılımı:")
        region_counts = processed_data['REGION'].value_counts()
        for region, count in region_counts.head(10).items():
            print(f"  {region}: {count:,} ({count/len(processed_data)*100:.1f}%)")
        
        print("="*60)

def main():
    """Ana fonksiyon - İBB verilerini işle"""
    processor = IBBTrafficProcessor("data")
    
    try:
        # İBB verilerini işle
        features = processor.process_ibb_traffic_data()
        
        print("\n🎉 İBB trafik verisi başarıyla işlendi!")
        print("Eğitim için hazır: processed_ibb_traffic.csv")
        
    except Exception as e:
        print(f"\n❌ Hata: {e}")

if __name__ == "__main__":
    main()

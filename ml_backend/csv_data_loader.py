"""
CSV Veri Yükleme ve İşleme Servisi
Arı algoritması eğitimi için CSV dosyalarından veri okur
"""

import pandas as pd
import numpy as np
from pathlib import Path
from typing import Dict, List, Optional, Tuple
import logging
from datetime import datetime, timedelta
import json

# Logging ayarları
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class CSVDataLoader:
    """CSV dosyalarından veri yükleme ve işleme sınıfı"""
    
    def __init__(self, data_directory: str = "data"):
        self.data_directory = Path(data_directory)
        self.data_directory.mkdir(exist_ok=True)
        
        # Desteklenen dosya formatları
        self.supported_formats = ['.csv', '.xlsx', '.xls']
        
    def load_route_data(self, file_path: str) -> pd.DataFrame:
        """
        Rota verilerini CSV'den yükle
        
        Beklenen sütunlar:
        - start_lat, start_lng: Başlangıç koordinatları
        - end_lat, end_lng: Bitiş koordinatları
        - distance_km: Mesafe (km)
        - duration_minutes: Süre (dakika)
        - actual_duration_minutes: Gerçek süre (dakika)
        - travel_mode: Seyahat modu (driving, walking, transit)
        - timestamp: Zaman damgası
        - user_id: Kullanıcı ID
        - route_rating: Rota puanı (1-5)
        """
        try:
            df = pd.read_csv(file_path)
            logger.info(f"Rota verileri yüklendi: {len(df)} kayıt")
            
            # Gerekli sütunları kontrol et
            required_columns = [
                'start_lat', 'start_lng', 'end_lat', 'end_lng',
                'distance_km', 'duration_minutes', 'actual_duration_minutes'
            ]
            
            missing_columns = [col for col in required_columns if col not in df.columns]
            if missing_columns:
                logger.warning(f"Eksik sütunlar: {missing_columns}")
            
            # Veri tiplerini düzelt
            df = self._clean_route_data(df)
            
            return df
            
        except Exception as e:
            logger.error(f"Rota verileri yüklenirken hata: {e}")
            return pd.DataFrame()
    
    def load_traffic_data(self, file_path: str) -> pd.DataFrame:
        """
        Trafik verilerini CSV'den yükle
        
        Beklenen sütunlar:
        - latitude, longitude: Koordinatlar
        - traffic_level: Trafik seviyesi (light, moderate, heavy, severe)
        - speed_kmh: Hız (km/h)
        - congestion_delay_minutes: Tıkanıklık gecikmesi (dakika)
        - road_type: Yol tipi (highway, arterial, local)
        - weather_condition: Hava durumu
        - timestamp: Zaman damgası
        """
        try:
            df = pd.read_csv(file_path)
            logger.info(f"Trafik verileri yüklendi: {len(df)} kayıt")
            
            # Veri tiplerini düzelt
            df = self._clean_traffic_data(df)
            
            return df
            
        except Exception as e:
            logger.error(f"Trafik verileri yüklenirken hata: {e}")
            return pd.DataFrame()
    
    def load_user_behavior_data(self, file_path: str) -> pd.DataFrame:
        """
        Kullanıcı davranış verilerini CSV'den yükle
        
        Beklenen sütunlar:
        - user_id: Kullanıcı ID
        - preferred_routes: Tercih edilen rota türleri
        - avoid_tolls: Ücretli yollardan kaçınma
        - avoid_highways: Otoyollardan kaçınma
        - departure_time: Kalkış saati
        - day_of_week: Haftanın günü
        - route_switches: Rota değiştirme sayısı
        - satisfaction_score: Memnuniyet puanı
        """
        try:
            df = pd.read_csv(file_path)
            logger.info(f"Kullanıcı davranış verileri yüklendi: {len(df)} kayıt")
            
            # Veri tiplerini düzelt
            df = self._clean_user_behavior_data(df)
            
            return df
            
        except Exception as e:
            logger.error(f"Kullanıcı davranış verileri yüklenirken hata: {e}")
            return pd.DataFrame()
    
    def load_traffic_reports_data(self, file_path: str) -> pd.DataFrame:
        """
        Trafik rapor verilerini CSV'den yükle
        
        Beklenen sütunlar:
        - latitude, longitude: Koordinatlar
        - report_type: Rapor türü (accident, construction, etc.)
        - severity: Şiddet seviyesi (low, medium, high, critical)
        - timestamp: Zaman damgası
        - reliability_score: Güvenilirlik puanı (0-1)
        - upvotes, downvotes: Oy sayıları
        - impact_duration_hours: Etki süresi (saat)
        """
        try:
            df = pd.read_csv(file_path)
            logger.info(f"Trafik rapor verileri yüklendi: {len(df)} kayıt")
            
            # Veri tiplerini düzelt
            df = self._clean_traffic_reports_data(df)
            
            return df
            
        except Exception as e:
            logger.error(f"Trafik rapor verileri yüklenirken hata: {e}")
            return pd.DataFrame()
    
    def load_ibb_data(self, file_path: str) -> pd.DataFrame:
        """
        İBB açık verilerini CSV'den yükle
        
        Beklenen sütunlar:
        - region: Bölge adı
        - data_type: Veri türü (traffic, air_quality, events, etc.)
        - timestamp: Zaman damgası
        - traffic_density: Trafik yoğunluğu (0-1)
        - air_quality_index: Hava kalitesi indeksi
        - public_transport_delays: Toplu taşıma gecikmeleri (dakika)
        - road_conditions: Yol durumu
        - weather_temperature: Sıcaklık
        - weather_humidity: Nem oranı
        - weather_precipitation: Yağış miktarı
        """
        try:
            df = pd.read_csv(file_path)
            logger.info(f"İBB verileri yüklendi: {len(df)} kayıt")
            
            # Veri tiplerini düzelt
            df = self._clean_ibb_data(df)
            
            return df
            
        except Exception as e:
            logger.error(f"İBB verileri yüklenirken hata: {e}")
            return pd.DataFrame()
    
    def _clean_route_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """Rota verilerini temizle ve düzelt"""
        # Koordinatları float'a çevir
        coord_columns = ['start_lat', 'start_lng', 'end_lat', 'end_lng']
        for col in coord_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Mesafe ve süre verilerini düzelt
        numeric_columns = ['distance_km', 'duration_minutes', 'actual_duration_minutes']
        for col in numeric_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Timestamp'i datetime'a çevir
        if 'timestamp' in df.columns:
            df['timestamp'] = pd.to_datetime(df['timestamp'], errors='coerce')
        
        # Eksik değerleri temizle
        df = df.dropna(subset=['start_lat', 'start_lng', 'end_lat', 'end_lng'])
        
        return df
    
    def _clean_traffic_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """Trafik verilerini temizle ve düzelt"""
        # Koordinatları float'a çevir
        coord_columns = ['latitude', 'longitude']
        for col in coord_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Trafik seviyesini kategorik yap
        if 'traffic_level' in df.columns:
            df['traffic_level'] = df['traffic_level'].astype('category')
        
        # Sayısal verileri düzelt
        numeric_columns = ['speed_kmh', 'congestion_delay_minutes']
        for col in numeric_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Timestamp'i datetime'a çevir
        if 'timestamp' in df.columns:
            df['timestamp'] = pd.to_datetime(df['timestamp'], errors='coerce')
        
        return df
    
    def _clean_user_behavior_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """Kullanıcı davranış verilerini temizle ve düzelt"""
        # Boolean değerleri düzelt
        bool_columns = ['avoid_tolls', 'avoid_highways']
        for col in bool_columns:
            if col in df.columns:
                df[col] = df[col].astype(bool)
        
        # Sayısal verileri düzelt
        numeric_columns = ['route_switches', 'satisfaction_score']
        for col in numeric_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Zaman verilerini düzelt
        if 'departure_time' in df.columns:
            df['departure_time'] = pd.to_datetime(df['departure_time'], format='%H:%M', errors='coerce').dt.time
        
        return df
    
    def _clean_traffic_reports_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """Trafik rapor verilerini temizle ve düzelt"""
        # Koordinatları float'a çevir
        coord_columns = ['latitude', 'longitude']
        for col in coord_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Kategorik verileri düzelt
        categorical_columns = ['report_type', 'severity']
        for col in categorical_columns:
            if col in df.columns:
                df[col] = df[col].astype('category')
        
        # Sayısal verileri düzelt
        numeric_columns = ['reliability_score', 'upvotes', 'downvotes', 'impact_duration_hours']
        for col in numeric_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Timestamp'i datetime'a çevir
        if 'timestamp' in df.columns:
            df['timestamp'] = pd.to_datetime(df['timestamp'], errors='coerce')
        
        return df
    
    def _clean_ibb_data(self, df: pd.DataFrame) -> pd.DataFrame:
        """İBB verilerini temizle ve düzelt"""
        # Kategorik verileri düzelt
        categorical_columns = ['region', 'data_type', 'road_conditions']
        for col in categorical_columns:
            if col in df.columns:
                df[col] = df[col].astype('category')
        
        # Sayısal verileri düzelt
        numeric_columns = [
            'traffic_density', 'air_quality_index', 'public_transport_delays',
            'weather_temperature', 'weather_humidity', 'weather_precipitation'
        ]
        for col in numeric_columns:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors='coerce')
        
        # Timestamp'i datetime'a çevir
        if 'timestamp' in df.columns:
            df['timestamp'] = pd.to_datetime(df['timestamp'], errors='coerce')
        
        return df
    
    def combine_all_data(self, 
                        route_data: pd.DataFrame,
                        traffic_data: pd.DataFrame,
                        user_behavior_data: pd.DataFrame,
                        traffic_reports_data: pd.DataFrame,
                        ibb_data: pd.DataFrame) -> pd.DataFrame:
        """
        Tüm veri setlerini birleştir ve eğitim için hazırla
        """
        logger.info("Veri setleri birleştiriliyor...")
        
        # Ana veri seti olarak rota verilerini kullan
        combined_data = route_data.copy()
        
        # Her rota için ilgili verileri bul ve birleştir
        features = []
        
        for idx, route in combined_data.iterrows():
            feature_vector = self._extract_route_features(
                route, traffic_data, user_behavior_data, 
                traffic_reports_data, ibb_data
            )
            features.append(feature_vector)
        
        # Özellik vektörlerini DataFrame'e çevir
        features_df = pd.DataFrame(features)
        
        # Orijinal verilerle birleştir
        final_data = pd.concat([combined_data, features_df], axis=1)
        
        logger.info(f"Birleştirilmiş veri seti: {len(final_data)} kayıt, {len(final_data.columns)} özellik")
        
        return final_data
    
    def _extract_route_features(self, 
                               route: pd.Series,
                               traffic_data: pd.DataFrame,
                               user_behavior_data: pd.DataFrame,
                               traffic_reports_data: pd.DataFrame,
                               ibb_data: pd.DataFrame) -> Dict:
        """Tek bir rota için özellik vektörü çıkar"""
        features = {}
        
        # Temel rota özellikleri
        features['distance_km'] = route.get('distance_km', 0)
        features['duration_minutes'] = route.get('duration_minutes', 0)
        features['actual_duration_minutes'] = route.get('actual_duration_minutes', 0)
        
        # Süre farkı (gerçek - öngörülen)
        features['duration_difference'] = features['actual_duration_minutes'] - features['duration_minutes']
        
        # Rota verimliliği
        if features['duration_minutes'] > 0:
            features['efficiency_ratio'] = features['actual_duration_minutes'] / features['duration_minutes']
        else:
            features['efficiency_ratio'] = 1.0
        
        # Trafik özellikleri
        route_traffic = self._get_traffic_for_route(route, traffic_data)
        features.update(route_traffic)
        
        # Kullanıcı davranış özellikleri
        user_features = self._get_user_features(route, user_behavior_data)
        features.update(user_features)
        
        # Trafik rapor özellikleri
        report_features = self._get_traffic_report_features(route, traffic_reports_data)
        features.update(report_features)
        
        # İBB veri özellikleri
        ibb_features = self._get_ibb_features(route, ibb_data)
        features.update(ibb_features)
        
        return features
    
    def _get_traffic_for_route(self, route: pd.Series, traffic_data: pd.DataFrame) -> Dict:
        """Rota için trafik özelliklerini çıkar"""
        features = {}
        
        if traffic_data.empty:
            return features
        
        # Rota bölgesindeki trafik verilerini bul
        start_lat, start_lng = route.get('start_lat', 0), route.get('start_lng', 0)
        end_lat, end_lng = route.get('end_lat', 0), route.get('end_lng', 0)
        
        # Basit mesafe hesaplama (gerçek uygulamada daha karmaşık olabilir)
        traffic_in_route = traffic_data[
            (traffic_data['latitude'].between(min(start_lat, end_lat) - 0.01, max(start_lat, end_lat) + 0.01)) &
            (traffic_data['longitude'].between(min(start_lng, end_lng) - 0.01, max(start_lng, end_lng) + 0.01))
        ]
        
        if not traffic_in_route.empty:
            features['avg_traffic_speed'] = traffic_in_route['speed_kmh'].mean()
            features['max_congestion_delay'] = traffic_in_route['congestion_delay_minutes'].max()
            features['traffic_level_heavy_ratio'] = (traffic_in_route['traffic_level'] == 'heavy').mean()
        else:
            features['avg_traffic_speed'] = 50.0  # Varsayılan hız
            features['max_congestion_delay'] = 0
            features['traffic_level_heavy_ratio'] = 0
        
        return features
    
    def _get_user_features(self, route: pd.Series, user_behavior_data: pd.DataFrame) -> Dict:
        """Kullanıcı davranış özelliklerini çıkar"""
        features = {}
        
        if user_behavior_data.empty or 'user_id' not in route:
            return features
        
        user_id = route.get('user_id')
        user_data = user_behavior_data[user_behavior_data['user_id'] == user_id]
        
        if not user_data.empty:
            user = user_data.iloc[0]
            features['avoid_tolls'] = user.get('avoid_tolls', False)
            features['avoid_highways'] = user.get('avoid_highways', False)
            features['avg_route_switches'] = user.get('route_switches', 0)
            features['avg_satisfaction'] = user.get('satisfaction_score', 3.0)
        else:
            features['avoid_tolls'] = False
            features['avoid_highways'] = False
            features['avg_route_switches'] = 0
            features['avg_satisfaction'] = 3.0
        
        return features
    
    def _get_traffic_report_features(self, route: pd.Series, traffic_reports_data: pd.DataFrame) -> Dict:
        """Trafik rapor özelliklerini çıkar"""
        features = {}
        
        if traffic_reports_data.empty:
            return features
        
        # Rota bölgesindeki raporları bul
        start_lat, start_lng = route.get('start_lat', 0), route.get('start_lng', 0)
        end_lat, end_lng = route.get('end_lat', 0), route.get('end_lng', 0)
        
        reports_in_route = traffic_reports_data[
            (traffic_reports_data['latitude'].between(min(start_lat, end_lat) - 0.01, max(start_lat, end_lat) + 0.01)) &
            (traffic_reports_data['longitude'].between(min(start_lng, end_lng) - 0.01, max(start_lng, end_lng) + 0.01))
        ]
        
        if not reports_in_route.empty:
            features['reports_count'] = len(reports_in_route)
            features['avg_reliability'] = reports_in_route['reliability_score'].mean()
            features['high_severity_ratio'] = (reports_in_route['severity'].isin(['high', 'critical'])).mean()
            features['avg_impact_duration'] = reports_in_route['impact_duration_hours'].mean()
        else:
            features['reports_count'] = 0
            features['avg_reliability'] = 0.5
            features['high_severity_ratio'] = 0
            features['avg_impact_duration'] = 0
        
        return features
    
    def _get_ibb_features(self, route: pd.Series, ibb_data: pd.DataFrame) -> Dict:
        """İBB veri özelliklerini çıkar"""
        features = {}
        
        if ibb_data.empty:
            return features
        
        # Rota bölgesindeki İBB verilerini bul (basit yaklaşım)
        start_lat, start_lng = route.get('start_lat', 0), route.get('start_lng', 0)
        
        # En yakın bölgeyi bul (gerçek uygulamada daha karmaşık olabilir)
        ibb_in_region = ibb_data.sample(min(100, len(ibb_data)))  # Basit örnekleme
        
        if not ibb_in_region.empty:
            features['avg_traffic_density'] = ibb_in_region['traffic_density'].mean()
            features['avg_air_quality'] = ibb_in_region['air_quality_index'].mean()
            features['avg_transport_delays'] = ibb_in_region['public_transport_delays'].mean()
            features['weather_impact'] = ibb_in_region['weather_precipitation'].mean()
        else:
            features['avg_traffic_density'] = 0.5
            features['avg_air_quality'] = 50
            features['avg_transport_delays'] = 0
            features['weather_impact'] = 0
        
        return features
    
    def save_processed_data(self, data: pd.DataFrame, output_path: str):
        """İşlenmiş veriyi kaydet"""
        try:
            data.to_csv(output_path, index=False)
            logger.info(f"İşlenmiş veri kaydedildi: {output_path}")
        except Exception as e:
            logger.error(f"Veri kaydedilirken hata: {e}")

# Kullanım örneği
if __name__ == "__main__":
    # CSV veri yükleyici oluştur
    loader = CSVDataLoader("data")
    
    # Veri dosyalarını yükle
    route_data = loader.load_route_data("data/routes.csv")
    traffic_data = loader.load_traffic_data("data/traffic.csv")
    user_behavior_data = loader.load_user_behavior_data("data/user_behavior.csv")
    traffic_reports_data = loader.load_traffic_reports_data("data/traffic_reports.csv")
    ibb_data = loader.load_ibb_data("data/ibb_data.csv")
    
    # Verileri birleştir
    combined_data = loader.combine_all_data(
        route_data, traffic_data, user_behavior_data, 
        traffic_reports_data, ibb_data
    )
    
    # İşlenmiş veriyi kaydet
    loader.save_processed_data(combined_data, "data/processed_training_data.csv")
    
    print(f"Toplam {len(combined_data)} kayıt işlendi")
    print(f"Özellik sayısı: {len(combined_data.columns)}")

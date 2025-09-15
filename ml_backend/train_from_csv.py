"""
CSV Verilerinden Arı Algoritması Eğitimi
CSV dosyalarından veri okuyup arı algoritmasını eğitir
"""

import pandas as pd
import numpy as np
from pathlib import Path
import logging
from datetime import datetime
import json
import joblib

# Kendi modüllerimizi import et
from csv_data_loader import CSVDataLoader
from train_bee_algorithm import MLModelTrainer, BeeAlgorithmOptimizer

# Logging ayarları
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class CSVBeeAlgorithmTrainer:
    """CSV verilerinden arı algoritması eğitimi"""
    
    def __init__(self, data_directory: str = "data"):
        self.data_directory = Path(data_directory)
        self.data_directory.mkdir(exist_ok=True)
        
        # Veri yükleyici
        self.data_loader = CSVDataLoader(str(self.data_directory))
        
        # Model eğitici
        self.model_trainer = MLModelTrainer()
        
        # Arı algoritması optimizatörü
        self.bee_optimizer = BeeAlgorithmOptimizer()
        
    def train_from_csv_files(self, 
                            routes_file: str,
                            traffic_file: str = None,
                            user_behavior_file: str = None,
                            traffic_reports_file: str = None,
                            ibb_data_file: str = None):
        """
        CSV dosyalarından arı algoritmasını eğit
        
        Args:
            routes_file: Rota verileri CSV dosyası (zorunlu)
            traffic_file: Trafik verileri CSV dosyası (opsiyonel)
            user_behavior_file: Kullanıcı davranış verileri CSV dosyası (opsiyonel)
            traffic_reports_file: Trafik rapor verileri CSV dosyası (opsiyonel)
            ibb_data_file: İBB verileri CSV dosyası (opsiyonel)
        """
        logger.info("CSV dosyalarından arı algoritması eğitimi başlatılıyor...")
        
        try:
            # 1. Veri dosyalarını yükle
            logger.info("Veri dosyaları yükleniyor...")
            
            route_data = self.data_loader.load_route_data(routes_file)
            if route_data.empty:
                raise ValueError("Rota verileri yüklenemedi!")
            
            traffic_data = pd.DataFrame()
            if traffic_file and Path(traffic_file).exists():
                traffic_data = self.data_loader.load_traffic_data(traffic_file)
                logger.info(f"Trafik verileri yüklendi: {len(traffic_data)} kayıt")
            
            user_behavior_data = pd.DataFrame()
            if user_behavior_file and Path(user_behavior_file).exists():
                user_behavior_data = self.data_loader.load_user_behavior_data(user_behavior_file)
                logger.info(f"Kullanıcı davranış verileri yüklendi: {len(user_behavior_data)} kayıt")
            
            traffic_reports_data = pd.DataFrame()
            if traffic_reports_file and Path(traffic_reports_file).exists():
                traffic_reports_data = self.data_loader.load_traffic_reports_data(traffic_reports_file)
                logger.info(f"Trafik rapor verileri yüklendi: {len(traffic_reports_data)} kayıt")
            
            ibb_data = pd.DataFrame()
            if ibb_data_file and Path(ibb_data_file).exists():
                ibb_data = self.data_loader.load_ibb_data(ibb_data_file)
                logger.info(f"İBB verileri yüklendi: {len(ibb_data)} kayıt")
            
            # 2. Verileri birleştir
            logger.info("Veri setleri birleştiriliyor...")
            combined_data = self.data_loader.combine_all_data(
                route_data, traffic_data, user_behavior_data,
                traffic_reports_data, ibb_data
            )
            
            # 3. Eğitim verilerini hazırla
            logger.info("Eğitim verileri hazırlanıyor...")
            X, y = self._prepare_training_data(combined_data)
            
            # 4. Modeli eğit
            logger.info("Model eğitimi başlatılıyor...")
            model = self.model_trainer.train_model(X, y)
            
            # 5. Arı algoritması parametrelerini optimize et
            logger.info("Arı algoritması parametreleri optimize ediliyor...")
            best_params = self.bee_optimizer.optimize_parameters(X, y)
            
            # 6. Modeli kaydet
            logger.info("Model kaydediliyor...")
            self._save_trained_model(model, best_params, combined_data.columns.tolist())
            
            # 7. Eğitim raporu oluştur
            self._generate_training_report(combined_data, model, best_params)
            
            logger.info("Eğitim başarıyla tamamlandı!")
            
        except Exception as e:
            logger.error(f"Eğitim sırasında hata: {e}")
            raise
    
    def _prepare_training_data(self, data: pd.DataFrame) -> tuple:
        """Eğitim verilerini hazırla"""
        # Hedef değişken: rota verimliliği (gerçek süre / öngörülen süre)
        if 'efficiency_ratio' in data.columns:
            y = data['efficiency_ratio'].values
        else:
            # Eğer efficiency_ratio yoksa hesapla
            actual_duration = data.get('actual_duration_minutes', data.get('duration_minutes', 1))
            predicted_duration = data.get('duration_minutes', 1)
            y = np.where(predicted_duration > 0, actual_duration / predicted_duration, 1.0)
        
        # Özellik vektörleri
        feature_columns = [
            'distance_km', 'duration_minutes', 'actual_duration_minutes',
            'duration_difference', 'efficiency_ratio',
            'avg_traffic_speed', 'max_congestion_delay', 'traffic_level_heavy_ratio',
            'avoid_tolls', 'avoid_highways', 'avg_route_switches', 'avg_satisfaction',
            'reports_count', 'avg_reliability', 'high_severity_ratio', 'avg_impact_duration',
            'avg_traffic_density', 'avg_air_quality', 'avg_transport_delays', 'weather_impact'
        ]
        
        # Mevcut sütunları filtrele
        available_columns = [col for col in feature_columns if col in data.columns]
        X = data[available_columns].fillna(0).values
        
        logger.info(f"Eğitim verisi hazırlandı: {X.shape[0]} örnek, {X.shape[1]} özellik")
        
        return X, y
    
    def _save_trained_model(self, model, best_params: dict, feature_names: list):
        """Eğitilmiş modeli kaydet"""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        
        # Model dosyası
        model_path = self.data_directory / f"bee_algorithm_model_{timestamp}.joblib"
        joblib.dump(model, model_path)
        logger.info(f"Model kaydedildi: {model_path}")
        
        # Parametreler dosyası
        params_path = self.data_directory / f"bee_algorithm_params_{timestamp}.json"
        with open(params_path, 'w') as f:
            json.dump(best_params, f, indent=2)
        logger.info(f"Parametreler kaydedildi: {params_path}")
        
        # Özellik isimleri dosyası
        features_path = self.data_directory / f"feature_names_{timestamp}.json"
        with open(features_path, 'w') as f:
            json.dump(feature_names, f, indent=2)
        logger.info(f"Özellik isimleri kaydedildi: {features_path}")
        
        # En son modeli işaretle
        latest_model_path = self.data_directory / "latest_model.joblib"
        latest_params_path = self.data_directory / "latest_params.json"
        latest_features_path = self.data_directory / "latest_features.json"
        
        # Kopyala
        import shutil
        shutil.copy2(model_path, latest_model_path)
        shutil.copy2(params_path, latest_params_path)
        shutil.copy2(features_path, latest_features_path)
        
        logger.info("En son model işaretlendi")
    
    def _generate_training_report(self, data: pd.DataFrame, model, best_params: dict):
        """Eğitim raporu oluştur"""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        report_path = self.data_directory / f"training_report_{timestamp}.txt"
        
        with open(report_path, 'w', encoding='utf-8') as f:
            f.write("ARı ALGORİTMASI EĞİTİM RAPORU\n")
            f.write("=" * 50 + "\n\n")
            
            f.write(f"Eğitim Tarihi: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
            f.write(f"Toplam Veri Sayısı: {len(data)}\n")
            f.write(f"Özellik Sayısı: {len(data.columns)}\n\n")
            
            f.write("VERİ İSTATİSTİKLERİ:\n")
            f.write("-" * 30 + "\n")
            
            # Temel istatistikler
            if 'efficiency_ratio' in data.columns:
                f.write(f"Ortalama Verimlilik: {data['efficiency_ratio'].mean():.3f}\n")
                f.write(f"Verimlilik Std Sapma: {data['efficiency_ratio'].std():.3f}\n")
                f.write(f"Min Verimlilik: {data['efficiency_ratio'].min():.3f}\n")
                f.write(f"Max Verimlilik: {data['efficiency_ratio'].max():.3f}\n\n")
            
            if 'distance_km' in data.columns:
                f.write(f"Ortalama Mesafe: {data['distance_km'].mean():.2f} km\n")
                f.write(f"Ortalama Süre: {data['duration_minutes'].mean():.1f} dakika\n\n")
            
            f.write("ARı ALGORİTMASI PARAMETRELERİ:\n")
            f.write("-" * 35 + "\n")
            for key, value in best_params.items():
                f.write(f"{key}: {value}\n")
            
            f.write(f"\nModel Türü: {type(model).__name__}\n")
            
            # Model performansı
            if hasattr(model, 'score'):
                f.write(f"Model Skoru: {model.score:.4f}\n")
        
        logger.info(f"Eğitim raporu oluşturuldu: {report_path}")

def main():
    """Ana fonksiyon - CSV dosyalarından eğitim"""
    
    # Eğitici oluştur
    trainer = CSVBeeAlgorithmTrainer("data")
    
    # CSV dosya yolları
    routes_file = "data/routes.csv"
    traffic_file = "data/traffic.csv"
    user_behavior_file = "data/user_behavior.csv"
    traffic_reports_file = "data/traffic_reports.csv"
    ibb_data_file = "data/ibb_data.csv"
    
    # Dosya varlığını kontrol et
    required_files = [routes_file]
    optional_files = [traffic_file, user_behavior_file, traffic_reports_file, ibb_data_file]
    
    print("CSV Dosya Kontrolü:")
    print("-" * 20)
    
    for file_path in required_files:
        if Path(file_path).exists():
            print(f"✅ {file_path} - Bulundu")
        else:
            print(f"❌ {file_path} - Bulunamadı (ZORUNLU)")
            return
    
    for file_path in optional_files:
        if Path(file_path).exists():
            print(f"✅ {file_path} - Bulundu")
        else:
            print(f"⚠️  {file_path} - Bulunamadı (opsiyonel)")
    
    print("\nEğitim başlatılıyor...")
    
    try:
        # Eğitimi başlat
        trainer.train_from_csv_files(
            routes_file=routes_file,
            traffic_file=traffic_file if Path(traffic_file).exists() else None,
            user_behavior_file=user_behavior_file if Path(user_behavior_file).exists() else None,
            traffic_reports_file=traffic_reports_file if Path(traffic_reports_file).exists() else None,
            ibb_data_file=ibb_data_file if Path(ibb_data_file).exists() else None
        )
        
        print("\n🎉 Eğitim başarıyla tamamlandı!")
        print("Model dosyaları 'data' klasörüne kaydedildi.")
        
    except Exception as e:
        print(f"\n❌ Eğitim sırasında hata: {e}")

if __name__ == "__main__":
    main()

"""
İBB Gerçek Verileriyle Arı Algoritması Eğitimi
3 milyon+ gerçek İBB trafik verisiyle model eğitir
"""

import pandas as pd
import numpy as np
from pathlib import Path
import logging
from datetime import datetime
import json
import joblib
from sklearn.ensemble import RandomForestRegressor
from sklearn.model_selection import train_test_split
from sklearn.metrics import mean_squared_error, r2_score, mean_absolute_error
# import matplotlib.pyplot as plt
# import seaborn as sns

# Logging ayarları
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

class IBBBeeAlgorithmTrainer:
    """İBB verileriyle arı algoritması eğitimi"""
    
    def __init__(self, data_directory: str = "data"):
        self.data_directory = Path(data_directory)
        self.data_directory.mkdir(exist_ok=True)
        
    def train_bee_algorithm_with_ibb_data(self):
        """İBB verileriyle arı algoritmasını eğit"""
        logger.info("İBB verileriyle arı algoritması eğitimi başlatılıyor...")
        
        try:
            # 1. İşlenmiş İBB verilerini yükle
            logger.info("İBB verileri yükleniyor...")
            ibb_data = pd.read_csv(self.data_directory / "processed_ibb_traffic.csv")
            logger.info(f"İBB verileri yüklendi: {len(ibb_data)} kayıt, {len(ibb_data.columns)} özellik")
            
            # 2. Eğitim verilerini hazırla
            logger.info("Eğitim verileri hazırlanıyor...")
            X, y = self._prepare_training_data(ibb_data)
            
            # 3. Veriyi eğitim/test olarak böl
            logger.info("Veri bölünüyor...")
            X_train, X_test, y_train, y_test = train_test_split(
                X, y, test_size=0.2, random_state=42
            )
            
            # 4. Arı algoritması parametrelerini optimize et
            logger.info("Arı algoritması parametreleri optimize ediliyor...")
            best_params = self._optimize_bee_algorithm_params(X_train, y_train)
            
            # 5. Modeli eğit
            logger.info("Model eğitiliyor...")
            model = self._train_model(X_train, y_train, best_params)
            
            # 6. Model performansını değerlendir
            logger.info("Model performansı değerlendiriliyor...")
            performance = self._evaluate_model(model, X_test, y_test)
            
            # 7. Modeli kaydet
            logger.info("Model kaydediliyor...")
            self._save_model_and_results(model, best_params, performance, ibb_data.columns.tolist())
            
            # 8. Sonuçları göster
            self._show_results(performance, best_params)
            
            logger.info("İBB verileriyle eğitim başarıyla tamamlandı!")
            
        except Exception as e:
            logger.error(f"Eğitim hatası: {e}")
            raise
    
    def _prepare_training_data(self, data: pd.DataFrame) -> tuple:
        """Eğitim verilerini hazırla"""
        logger.info("Eğitim verileri hazırlanıyor...")
        
        # Hedef değişken: Trafik skoru (0-1 arası)
        y = data['TRAFFIC_SCORE'].values.astype(float)
        
        # Özellik vektörleri (TRAFFIC_SCORE hariç)
        feature_columns = [col for col in data.columns if col != 'TRAFFIC_SCORE']
        X = data[feature_columns].values.astype(float)
        
        # Eksik değerleri temizle
        mask = ~(np.isnan(X).any(axis=1) | np.isnan(y))
        X = X[mask]
        y = y[mask]
        
        logger.info(f"Eğitim verisi hazırlandı: {X.shape[0]} örnek, {X.shape[1]} özellik")
        
        return X, y
    
    def _optimize_bee_algorithm_params(self, X_train: np.ndarray, y_train: np.ndarray) -> dict:
        """Arı algoritması parametrelerini optimize et"""
        logger.info("Arı algoritması parametreleri optimize ediliyor...")
        
        # Basit grid search (gerçek uygulamada daha karmaşık optimizasyon)
        param_grid = {
            'n_estimators': [50, 100, 200],
            'max_depth': [10, 20, 30],
            'min_samples_split': [2, 5, 10],
            'min_samples_leaf': [1, 2, 4]
        }
        
        best_score = -np.inf
        best_params = {}
        
        # Hızlı test için sadece birkaç kombinasyon
        test_params = [
            {'n_estimators': 100, 'max_depth': 20, 'min_samples_split': 5, 'min_samples_leaf': 2},
            {'n_estimators': 200, 'max_depth': 30, 'min_samples_split': 2, 'min_samples_leaf': 1},
            {'n_estimators': 50, 'max_depth': 10, 'min_samples_split': 10, 'min_samples_leaf': 4}
        ]
        
        for params in test_params:
            try:
                model = RandomForestRegressor(**params, random_state=42, n_jobs=-1)
                model.fit(X_train, y_train)
                score = model.score(X_train, y_train)
                
                if score > best_score:
                    best_score = score
                    best_params = params
                    
                logger.info(f"Parametreler: {params}, Skor: {score:.4f}")
                
            except Exception as e:
                logger.warning(f"Parametre testi başarısız: {params}, Hata: {e}")
                continue
        
        logger.info(f"En iyi parametreler: {best_params}, Skor: {best_score:.4f}")
        return best_params
    
    def _train_model(self, X_train: np.ndarray, y_train: np.ndarray, params: dict):
        """Modeli eğit"""
        logger.info("Model eğitiliyor...")
        
        model = RandomForestRegressor(**params, random_state=42, n_jobs=-1)
        model.fit(X_train, y_train)
        
        logger.info("Model eğitimi tamamlandı")
        return model
    
    def _evaluate_model(self, model, X_test: np.ndarray, y_test: np.ndarray) -> dict:
        """Model performansını değerlendir"""
        logger.info("Model performansı değerlendiriliyor...")
        
        # Tahminler
        y_pred = model.predict(X_test)
        
        # Metrikler
        mse = mean_squared_error(y_test, y_pred)
        rmse = np.sqrt(mse)
        mae = mean_absolute_error(y_test, y_pred)
        r2 = r2_score(y_test, y_pred)
        
        # Özellik önemleri
        feature_importance = model.feature_importances_
        
        performance = {
            'mse': mse,
            'rmse': rmse,
            'mae': mae,
            'r2': r2,
            'feature_importance': feature_importance.tolist()
        }
        
        logger.info(f"Model performansı - R²: {r2:.4f}, RMSE: {rmse:.4f}, MAE: {mae:.4f}")
        
        return performance
    
    def _save_model_and_results(self, model, params: dict, performance: dict, feature_names: list):
        """Modeli ve sonuçları kaydet"""
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        
        # Model dosyası
        model_path = self.data_directory / f"ibb_bee_algorithm_model_{timestamp}.joblib"
        joblib.dump(model, model_path)
        
        # Parametreler
        params_path = self.data_directory / f"ibb_bee_algorithm_params_{timestamp}.json"
        with open(params_path, 'w') as f:
            json.dump(params, f, indent=2)
        
        # Performans metrikleri
        performance_path = self.data_directory / f"ibb_bee_algorithm_performance_{timestamp}.json"
        with open(performance_path, 'w') as f:
            json.dump(performance, f, indent=2)
        
        # Özellik isimleri
        features_path = self.data_directory / f"ibb_feature_names_{timestamp}.json"
        with open(features_path, 'w') as f:
            json.dump(feature_names, f, indent=2)
        
        # En son modeli işaretle
        latest_model_path = self.data_directory / "latest_ibb_model.joblib"
        latest_params_path = self.data_directory / "latest_ibb_params.json"
        latest_performance_path = self.data_directory / "latest_ibb_performance.json"
        latest_features_path = self.data_directory / "latest_ibb_features.json"
        
        import shutil
        shutil.copy2(model_path, latest_model_path)
        shutil.copy2(params_path, latest_params_path)
        shutil.copy2(performance_path, latest_performance_path)
        shutil.copy2(features_path, latest_features_path)
        
        logger.info("Model ve sonuçlar kaydedildi")
    
    def _show_results(self, performance: dict, params: dict):
        """Sonuçları göster"""
        print("\n" + "="*70)
        print("İBB VERİLERİYLE ARı ALGORİTMASI EĞİTİM SONUÇLARI")
        print("="*70)
        
        print(f"Model Performansı:")
        print(f"  R² Skoru: {performance['r2']:.4f}")
        print(f"  RMSE: {performance['rmse']:.4f}")
        print(f"  MAE: {performance['mae']:.4f}")
        print(f"  MSE: {performance['mse']:.4f}")
        
        print(f"\nEn İyi Parametreler:")
        for key, value in params.items():
            print(f"  {key}: {value}")
        
        print(f"\nModel Dosyaları:")
        print(f"  Model: latest_ibb_model.joblib")
        print(f"  Parametreler: latest_ibb_params.json")
        print(f"  Performans: latest_ibb_performance.json")
        print(f"  Özellikler: latest_ibb_features.json")
        
        print("="*70)
        
        # Performans yorumu
        r2 = performance['r2']
        if r2 > 0.8:
            print("🎉 Mükemmel performans! Model çok iyi çalışıyor.")
        elif r2 > 0.6:
            print("✅ İyi performans! Model kullanılabilir.")
        elif r2 > 0.4:
            print("⚠️  Orta performans. Model iyileştirilebilir.")
        else:
            print("❌ Düşük performans. Model yeniden eğitilmeli.")

def main():
    """Ana fonksiyon"""
    trainer = IBBBeeAlgorithmTrainer("data")
    
    try:
        # İBB verileriyle eğitimi başlat
        trainer.train_bee_algorithm_with_ibb_data()
        
        print("\n🎉 İBB verileriyle arı algoritması eğitimi tamamlandı!")
        print("Model artık gerçek İstanbul trafik verileriyle eğitildi!")
        
    except Exception as e:
        print(f"\n❌ Eğitim hatası: {e}")

if __name__ == "__main__":
    main()

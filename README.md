# 🍌 LeafScan — Deteksi Penyakit Daun Pisang (On-Device U-Net + Gemini AI)

Aplikasi mobile berbasis **Flutter** dengan arsitektur **Hybrid Offline-First (Strategi B)**: segmentasi bercak penyakit **U-Net TFLite FP16** dijalankan langsung di perangkat HP (~150–350 ms, **100% jalan offline**, tanpa biaya server Cloud Run), lalu diperkaya diagnosis dan rekomendasi perawatan petani oleh **Google Gemini AI**.

---

## ✨ Fitur Utama (v2.0)

- **⚡ Segmentasi On-Device Instan (U-Net TFLite FP16, 14,85 MB):**
  - Input **RGB 224×224** (identik dengan notebook training U-Net) berjalan di Dart Isolate agar UI selalu mulus.
  - Menghasilkan **overlay merah semi-transparan + garis kontur** sehingga tekstur bercak daun tetap terlihat jelas oleh petani maupun AI.
  - Bekerja **100% offline** di area kebun tanpa sinyal internet.
- **🔍 Viewer Interaktif (Before/After Slider & Pinch-to-Zoom):**
  - Geser perbandingan langsung antara **Foto Asli** vs **Overlay AI**, plus mode layar penuh dengan *pinch-to-zoom* hingga 5×.
- **📷 Pratinjau Foto & Pengecekan Kualitas:**
  - Cek otomatis foto terlalu gelap/silau, dilengkapi fitur **Putar 90°** dan **Fokus 1:1** sebelum dipindai.
- **🤖 Diagnosis Progresif Gemini AI (Dual-Image + Structured JSON):**
  - Hasil U-Net langsung tampil instan sementara Gemini menganalisis **2 gambar (Foto Asli + Overlay)** di latar belakang dengan *shimmer loading* dan tombol *Batalkan*.
  - Dilengkapi validasi `is_banana_leaf` untuk menolak foto yang bukan daun pisang secara sopan.
- **🗂️ Riwayat Scan Lokal (SQLite) + Catatan Kebun:**
  - Menyimpan otomatis foto, tingkat keparahan (**Sehat / Ringan / Sedang / Berat**), persentase bercak, dan catatan lokasi/pohon petani (misal *"Blok B - Pohon #4"*).
- **📚 Katalog Penyakit Pisang Offline:**
  - Panduan gejala, penyebab, penanganan, dan pencegahan penyakit utama pisang (*Sigatoka Hitam*, *Sigatoka Kuning*, *Cordana*, *Layu Fusarium/Panama*, *Darah/Moko*, *Pestalotiopsis*).
- **📤 Bagikan Laporan ke WhatsApp / PPL:**
  - Satu klik untuk mengirim ringkasan diagnosis beserta gambar overlay ke grup petani atau Penyuluh Pertanian Lapangan (PPL).

---

## 🏗️ Arsitektur Sistem (Strategi B · Opsi B3 Prototipe)

- **Mobile App:** Flutter 3 (Material 3, Light & Dark Mode)
- **On-Device ML:** `tflite_flutter` (LiteRT / XNNPACK) + `assets/models/unet_banana_fp16.tflite`
- **Local Database:** SQLite (`sqflite`) untuk riwayat pemindaian permanen
- **LLM Engine (Prototipe B3):** Gemini Developer REST API (`Dio` + `x-goog-api-key` + Structured JSON Schema) di balik *interface* abstrak `AiDiagnosisService` — siap dimigrasi ke **Opsi B1 (Firebase AI Logic + Firebase App Check)** saat publikasi ke Google Play / App Store.

---

## 🚀 Cara Menjalankan Aplikasi

### 1. Instal Dependensi Flutter
```bash
cd frontend
flutter pub get
```

### 2. Jalankan dengan API Key Gemini (Aman, Tanpa Hardcode di Git)
Anda memiliki 2 cara untuk mengisi `GEMINI_API_KEY`:
- **Cara A (Direkomendasikan — via CLI `--dart-define`):**
  ```bash
  flutter run --dart-define=GEMINI_API_KEY="MASUKKAN_API_KEY_ANDA"
  ```
- **Cara B (Praktis di HP — via Menu Pengaturan):**
  Jalankan `flutter run` langsung, lalu buka tab **Pengaturan → Konfigurasi Gemini AI** untuk menyimpan key secara lokal di perangkat dan mengujinya dengan tombol **Tes Koneksi**.

### 3. Build APK Release
```bash
cd frontend
flutter build apk --release --dart-define=GEMINI_API_KEY="MASUKKAN_API_KEY_ANDA"
```

### 4. Konversi Ulang Model `.h5` ke `.tflite` (Opsional)
Jika Anda melatih ulang model U-Net di notebook, simpan file `.h5` di `backend/models/unet-segmentation-model.h5` lalu jalankan:
```bash
python scripts/convert_unet_to_tflite.py
```

---

## 🧪 Pengujian & Verifikasi Kualitas

```bash
cd frontend
flutter analyze
flutter test
```

---

## 🔒 Catatan Keamanan

- **Jangan pernah** meng-commit file `.env`, keystore (`*.jks`), atau API key ke repositori Git (sudah dilindungi oleh `.gitignore`).
- Sebelum merilis aplikasi ke **Google Play Store / App Store**, migrasikan implementasi `AiDiagnosisService` dari `GeminiDirectService` (Opsi B3) ke **Firebase AI Logic + Firebase App Check (Opsi B1)** dan siapkan *release signing keystore* melalui `frontend/android/key.properties`.

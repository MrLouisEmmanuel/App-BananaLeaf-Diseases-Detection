# Mobile-BLeaD-Detection - Banana Leaf Disease Detection (AI-Powered)

Sebuah aplikasi cerdas berbasis **Flutter** dan **FastAPI** yang menggabungkan keunggulan segmentasi citra medis (U-Net) dan *Large Language Models* (Gemini AI) untuk mendeteksi, mendiagnosis, dan memberikan solusi penyakit pada daun pisang secara presisi.

---

## ✨ Fitur Utama

- **🩺 Deteksi Pixel-Perfect (U-Net):** Menggunakan model AI U-Net untuk memindai daun pisang dan menyorot area yang terinfeksi secara spesifik dengan *overlay* warna merah murni.
- **📊 Analisis Area Coverage:** Menghitung persentase luas infeksi pada daun. Jika area infeksi ≥ 1.0%, sistem akan langsung memperingatkan adanya penyakit.
- **🎯 Tingkat Keyakinan Tinggi:** Memberikan metrik akurasi (*Confidence Score*) berdasarkan seberapa yakin model AI terhadap area yang ditandai sebagai penyakit.
- **🤖 Gemini AI Diagnosis:** Tidak hanya menandai, gambar *overlay* yang dihasilkan akan langsung dianalisis oleh **Google Gemini AI** (gemma-4-31b-it / gemini-3.5-flash) untuk memberikan:
  - Konfirmasi nama penyakit (lokal/ilmiah).
  - Penjelasan penyebab dan dampak penyakit dengan bahasa sederhana.
  - 4-5 tips dan langkah-langkah penanganan/perawatan bagi petani.
- **📱 Aplikasi Mobile Elegan:** Antarmuka (*User Interface*) dibangun menggunakan Flutter yang interaktif, menampilkan animasi *progress bar*, dan kartu hasil deteksi secara instan.

---

## 🏗️ Arsitektur Sistem

- **Frontend:** Flutter (Dart)
- **Backend:** FastAPI (Python)
- **Segmentation Model:** TensorFlow (Keras) U-Net Model
- **LLM Engine:** Google GenAI SDK (Gemini / Gemma)

---

## 🛠️ Prasyarat (Prerequisites)

Sebelum menjalankan proyek ini, pastikan sistem Anda telah menginstal:
1. **Flutter SDK** (Versi terbaru)
2. **Python 3.10+**
3. Kunci API Google Gemini (Dapatkan di [Google AI Studio](https://aistudio.google.com/))
4. File model `unet-segmentation-model.h5`

---

## 🚀 Cara Menjalankan (Installation & Setup)

### 1. Setup Backend (FastAPI)

1. Buka terminal dan masuk ke folder `backend`:
   ```bash
   cd backend
   ```
2. Buat *virtual environment* dan aktifkan:
   ```bash
   python -m venv venv
   # Windows:
   venv\Scripts\activate
   # Mac/Linux:
   source venv/bin/activate
   ```
3. Instal dependensi:
   ```bash
   pip install -r requirements.txt
   ```
4. Pindahkan/Letakkan file `unet-segmentation-model.h5` ke dalam folder `backend/models/`.
5. Buat file `.env` di dalam folder `backend` dan masukkan API Key Anda:
   ```env
   GEMINI_API_KEY="AIzaSy...masukkan_api_key_anda_disini"
   ```
6. Jalankan Server:
   ```bash
   python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload
   ```

### 2. Setup Frontend (Flutter)

1. Buka terminal baru dan masuk ke folder `frontend`:
   ```bash
   cd frontend
   ```
2. Instal *packages* Flutter:
   ```bash
   flutter pub get
   ```
3. Sambungkan perangkat (HP Android/iOS) atau gunakan Emulator.
4. Jalankan aplikasi:
   ```bash
   flutter run
   ```
   *(Pastikan IP API URL di `lib/services/api_service.dart` mengarah ke IP komputer lokal Anda yang menjalankan Backend, bukan `localhost` jika menggunakan device fisik).*

---

## 📂 Struktur Direktori

```text
App-BananaLeaf-Diseases-Detection/
├── backend/                  # Server FastAPI Python
│   ├── models/               # Tempat menyimpan unet-segmentation-model.h5
│   ├── static/               # Tempat menyimpan output gambar sementara
│   ├── main.py               # Logika Utama (U-Net + Gemini)
│   ├── requirements.txt      # Dependensi Python
│   └── Dockerfile            # Konfigurasi Docker (Opsional)
├── frontend/                 # Aplikasi Mobile Flutter
│   ├── lib/
│   │   ├── models/           # Data Models (DetectionResult)
│   │   ├── screens/          # UI Screens (Result Screen, Home Screen)
│   │   └── services/         # Koneksi HTTP ke Backend
│   └── pubspec.yaml          # Dependensi Flutter
└── README.md                 # Dokumentasi Proyek
```

---

## 🤝 Kontribusi
Aplikasi ini dikembangkan untuk membantu dan mengedukasi petani pisang dalam menjaga ketahanan pangan dari penyakit tanaman. Fitur, laporan *bug*, maupun optimasi model sangat diterima melalui *Pull Request*.

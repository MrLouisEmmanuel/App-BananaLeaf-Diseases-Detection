# Rencana Pengembangan Aplikasi Deteksi Penyakit Daun Pisang
## Menggunakan Flutter, FastAPI, U-Net, dan Gemini AI

Dokumen ini berisi panduan alur kerja (*workflow*), arsitektur sistem, dan tahapan pengembangan aplikasi deteksi penyakit daun pisang[cite: 1]. Dokumen ini dirancang sebagai acuan teknis bagi tim pengembang (*Antigravity*) untuk mengimplementasikan sistem secara utuh dari sisi *Frontend*, *Backend*, hingga integrasi *Artificial Intelligence* (AI)[cite: 1].

---

## 1. Ikhtisar Sistem (System Overview)
Aplikasi ini dirancang untuk mendeteksi penyakit pada daun pisang secara *real-time* melalui input gambar (kamera/galeri)[cite: 1]. Sistem menggunakan **Pendekatan Alur Sekuensial (Sequential Pipeline)** yang menggabungkan dua model AI[cite: 1]:
1. **Model Deep Learning (U-Net):** Untuk melakukan segmentasi citra tingkat piksel guna menghasilkan peta area penyakit (*masking/heatmap*) dan menghitung skor keyakinan (*confidence score*)[cite: 1].
2. **Model Generative AI (Gemini API):** Untuk memberikan penjelasan kontekstual yang mendalam mengenai penyakit yang terdeteksi serta memberikan solusi penanganan atau pencegahan yang akurat[cite: 1].

Seluruh data hasil deteksi, gambar asli, gambar *heatmap*, dan teks edukasi akan disimpan di dalam database agar pengguna dapat mengakses riwayat deteksi sewaktu-waktu[cite: 1].

---

## 2. Arsitektur Komponen Utama

Sistem dibagi menjadi 3 lapisan utama (Client, Backend/AI Server, Database)[cite: 1]:

+------------------+       Gambar Daun       +----------------------+
|                  | -----------------------> |                      |
|                  |                          |   FastAPI Backend    |
|                  | <----------------------- |                      |
| Frontend Flutter |   Hasil JSON + Heatmap   +----------------------+
|     (Client)     |                               |             ^
|                  |                               | Deteksi     | Penjelasan
|                  |                               v             |
+------------------+                        +-----------+  +-----------+
         |                                  |   U-Net   |  | Gemini AI |
         | Riwayat                          |  Model    |  |    API    |
         v                                  +-----------+  +-----------+
+------------------+
| Database         |
| (Firebase/       |
|  Supabase)       |
+------------------+

### A. Frontend (Flutter Application)
* **Fungsi:** Antarmuka pengguna (UI/UX), menangkap gambar melalui kamera atau galeri, mengirimkan data ke *backend*, menampilkan hasil deteksi visual (*overlay heatmap*), menampilkan teks penjelasan Gemini, dan menampilkan riwayat deteksi[cite: 1].
* **Package Kunci:** `image_picker` (kamera/galeri), `http` atau `dio` (koneksi API), `cached_network_image` (menampilkan gambar dari server/database)[cite: 1].

### B. Backend & AI Layer (FastAPI + Docker)
* **Fungsi:** Bertindak sebagai orkestrator utama[cite: 1]. Menerima gambar dari Flutter, melakukan *preprocessing*, menjalankan model U-Net, membuat citra *heatmap*, menyusun *prompt* untuk Gemini API, memanggil Gemini API, dan menyatukan seluruh respons[cite: 1].
* **Teknologi:** Python, FastAPI (*Asynchronous framework*), OpenCV, TensorFlow/PyTorch (tergantung format model U-Net), Google Generative AI SDK (`google-generative-ai`)[cite: 1].
* **Deployment:** Dibungkus menggunakan **Docker** agar dependensi model ML (seperti OpenCV dan TensorFlow) konsisten, kemudian di-host di layanan Cloud (misal: Google Cloud Run atau VPS)[cite: 1].

### C. Database & Storage Layer
* **Fungsi:** Menyimpan aset gambar dan data teks terstruktur[cite: 1].
* **Pilihan Teknologi:** Firebase (Firestore + Cloud Storage) atau Supabase (PostgreSQL + Buckets)[cite: 1].
* **Data Terstruktur (JSON):** ID Pengguna, URL Gambar Asli, URL Gambar Heatmap, Nama Penyakit, *Confidence Score*, Teks Penjelasan & Solusi, *Timestamp*[cite: 1].

---

## 3. Alur Kerja Pipa Sekuensial (Step-by-Step Pipeline)

Berikut adalah alur data dari awal hingga akhir ketika pengguna menekan tombol "Scan"[cite: 1]:

* **Step 1:** Pengguna mengambil foto daun pisang atau memilih dari galeri[cite: 1].
* **Step 2:** Aplikasi mengirimkan file gambar mentah melalui *Multipart Request* (HTTP POST) ke Endpoint FastAPI (`/api/v1/detect`)[cite: 1].
* **Step 3:** Mengubah ukuran gambar sesuai input model U-Net dan melakukan normalisasi piksel[cite: 1].
* **Step 4:** Melakukan inferensi pada gambar. Outputnya berupa *probability map* (0-1) per piksel yang menandakan area penyakit[cite: 1].
* **Step 5:** Menggunakan OpenCV untuk mengubah *probability map* menjadi gambar *masking* berwarna (misal: merah transparan)[cite: 1]. Menghitung rata-rata probabilitas area terinfeksi sebagai *Confidence Score* global[cite: 1]. Menggabungkan (*overlay*) gambar asli dengan *masking* merah untuk membuat gambar *heatmap* akhir[cite: 1].
* **Step 6:** Backend menyusun *prompt* otomatis di latar belakang, contoh: *"Kamu adalah pakar patologi tanaman. Sistem mendeteksi penyakit [Nama Penyakit] dengan skor keyakinan [Score]%. Tolong berikan penjelasan medis mengenai penyakit ini pada tanaman pisang, faktor penyebabnya, serta langkah-langkah mitigasi dan pencegahannya secara rinci."*[cite: 1] *(Opsional: Mengirimkan gambar asli ke Gemini 1.5 Flash untuk analisis multimodal tambahan)*[cite: 1].
* **Step 7:** Backend mengunggah Gambar Asli dan Gambar Heatmap ke Cloud Storage/Bucket, lalu menyimpan teks dari Gemini beserta metadata deteksi ke database NoSQL/SQL[cite: 1].
* **Step 8:** Mengembalikan respons akhir ke Flutter dalam bentuk JSON terstruktur yang berisi URL gambar *heatmap*, nama penyakit, *confidence score*, dan teks edukasi dari Gemini[cite: 1].
* **Step 9:** Menghentikan animasi "Scanning", menampilkan skor dan gambar *heatmap*, lalu memunculkan lembar informasi berisi teks penjelasan dan solusi dari Gemini[cite: 1].

---

## 4. Rencana Tahapan Pengembangan (Development Phases)

### Fase 1: Pembuatan & Kontainerisasi Backend AI (Target: Server Selesai)
1. **Konversi Model U-Net:** Pastikan model U-Net hasil pelatihan diekspor ke format yang stabil untuk *serving* (`.h5`, `.pb`, atau `.onnx`)[cite: 1].
2. **Pengembangan Skrip Inferensi:** Buat fungsi Python menggunakan OpenCV untuk membaca gambar input, memasukkannya ke U-Net, dan menghasilkan gambar *overlay* (heatmap) secara fisik yang siap disimpan[cite: 1].
3. **Integrasi FastAPI:** Buat endpoint `/detect` yang menerima berkas gambar[cite: 1].
4. **Setup Docker:** Buat `Dockerfile` yang memuat pustaka Python, OpenCV, dan dependensi *Machine Learning*[cite: 1].

### Fase 2: Orkestrasi Generative AI & Integrasi Database (Target: API Selesai)
1. **Koneksi Gemini SDK:** Implementasikan fungsi pemanggilan Gemini API menggunakan *API Key*[cite: 1]. Rancang *prompt engineering* yang ketat agar respons Gemini selalu berstruktur rapi (menggunakan poin-poin atau format Markdown)[cite: 1].
2. **Koneksi Database:** Hubungkan backend dengan Firebase Admin SDK atau Supabase Client untuk menyimpan riwayat scan secara otomatis sebelum API mengirimkan respons balik ke pengguna[cite: 1].
3. **Deployment Uji Coba:** Deploy kontainer Docker ke *cloud platform* untuk mendapatkan URL API publik (`https://api.daunpisang.com/...`)[cite: 1].

### Fase 3: Pengembangan Aplikasi Mobile Flutter (Target: Frontend Selesai)
1. **Slicing UI/UX:** Bangun halaman Utama (Dashboard), halaman Kamera/Pick Image, halaman Transisi ("Scanning Animation"), halaman Hasil Deteksi, dan halaman Riwayat Deteksi[cite: 1].
2. **Manajemen State & API:** Implementasikan penanganan status aplikasi saat mengunggah gambar (menampilkan *loading indicator* atau animasi pemindaian yang interaktif)[cite: 1].
3. **Render Hasil Visual:** Tampilkan gambar hasil *heatmap* dari server[cite: 1]. Gunakan komponen UI yang nyaman untuk membaca teks penjelasan yang panjang dari Gemini (misal: menggunakan komponen `SingleChildScrollView` atau `flutter_markdown`)[cite: 1].

### Fase 4: Pengujian & Penyempurnaan (Target: Produksi)
1. **Uji Latensi:** Mengoptimalkan waktu tunggu respons dari kombinasi U-Net + Gemini API agar proses "Scanning" tidak terlalu lama (target < 5 detik)[cite: 1].
2. **Uji Edge Cases:** Bagaimana jika gambar yang diunggah bukan daun pisang? (Tambahkan validasi *threshold* keyakinan di U-Net; jika skor terlalu rendah, kembalikan pesan *error* "Objek tidak dikenali")[cite: 1].
3. **Serah Terima Sistem:** Sinkronisasi database lokal/riwayat di Flutter agar dapat dibuka kembali secara instan tanpa perlu memproses ulang gambar[cite: 1].

---

## 5. Spesifikasi Kontrak API (Contoh Respons JSON)

Sisi Flutter akan mengharapkan format data seperti berikut dari komponen Backend FastAPI untuk dirender ke layar pengguna[cite: 1]:

{
  "status": "success",
  "timestamp": "2026-06-06T16:00:00Z",
  "detection_results": {
    "disease_name": "Sigatoka Hitam (Black Sigatoka)",
    "confidence_score": 88.5,
    "original_image_url": "https://storage.googleapis.com/bucket-pisang/uploads/img_001.jpg",
    "heatmap_image_url": "https://storage.googleapis.com/bucket-pisang/processed/heatmap_001.jpg"
  },
  "ai_explanation": {
    "description": "Sigatoka Hitam disebabkan oleh jamur Mycosphaerella fijiensis. Penyakit ini menyebabkan garis-garis gelap pada daun yang kemudian melebar membentuk bercak nekrotik besar, menurunkan kemampuan fotosintesis tanaman secara drastis.",
    "solutions": [
      "Lakukan pemangkasan pada daun yang menunjukkan gejala awal untuk mengurangi penyebaran spora.",
      "Atur jarak tanam agar sirkulasi udara optimal dan kelembapan di sekitar kebun berkurang.",
      "Gunakan fungisida sistemik secara berkala sesuai dosis yang dianjurkan pada musim hujan.",
      "Pastikan sistem drainase kebun berjalan baik agar air tidak menggenang."
    ]
  }
}
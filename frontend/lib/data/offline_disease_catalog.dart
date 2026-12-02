import 'package:flutter/material.dart';
import '../models/disease_info.dart';

/// Pustaka penyakit daun pisang offline agar petani tetap memiliki panduan praktis
/// saat berada di kebun tanpa koneksi internet.
const List<DiseaseInfo> offlineDiseaseCatalog = [
  DiseaseInfo(
    id: 'black_sigatoka',
    name: 'Bercak Daun Sigatoka Hitam',
    scientificName: 'Pseudocercospora fijiensis',
    pathogenType: 'Jamur (Fungi)',
    riskLevel: 'Tinggi',
    isHighRisk: true,
    category: DiseaseSymptomCategory.leafSpot,
    accentColor: Color(0xFFDC2626),
    icon: Icons.coronavirus_rounded,
    visualCueCaption: 'Garis cokelat-hitam sejajar urat daun + tepi kuning',
    summary:
        'Penyakit daun pisang paling merusak di daerah tropis lembap. Menurunkan luas fotosintesis dan menyebabkan buah matang dini serta tandan kecil.',
    symptoms: [
      'Muncul garis-garis sangat kecil berwarna cokelat kemerahan di permukaan bawah daun.',
      'Garis memanjang sejajar tulang daun lalu berubah menjadi cokelat tua hingga hitam.',
      'Bercak menyatu membentuk area jaringan mati (nekrosis) besar dengan tepi kuning.',
      'Daun cepat mengering dan menggantung di batang semu.',
    ],
    causes: [
      'Spora jamur menyebar cepat lewat angin dan percikan air hujan.',
      'Kelembapan tinggi, jarak tanam terlalu rapat, dan drainase kebun buruk.',
    ],
    treatments: [
      'Pangkas daun atau bagian helai daun yang terinfeksi berat segera saat cuaca kering.',
      'Bakar atau benamkan daun yang dipangkas jauh dari kebun untuk menekan sumber spora.',
      'Jika serangan meluas, konsultasikan penggunaan fungisida berbahan aktif propikonazol, azoksistrobin, atau mankozeb secara bergiliran (rotasi bahan aktif) bersama PPL.',
    ],
    prevention: [
      'Gunakan jarak tanam minimal 2,5 × 2,5 m agar sinar matahari masuk dan daun cepat kering.',
      'Jaga pemupukan Kalium (K) dan drainase parit kebun agar tidak becek.',
      'Pilih kultivar pisang yang relatif tahan Sigatoka bila melakukan peremajaan kebun.',
    ],
  ),
  DiseaseInfo(
    id: 'yellow_sigatoka',
    name: 'Bercak Daun Sigatoka Kuning',
    scientificName: 'Pseudocercospora musae',
    pathogenType: 'Jamur (Fungi)',
    riskLevel: 'Sedang – Tinggi',
    isHighRisk: true,
    category: DiseaseSymptomCategory.leafSpot,
    accentColor: Color(0xFFD97706),
    icon: Icons.grain_rounded,
    visualCueCaption: 'Bercak lonjong cokelat berlingkaran kuning mencolok',
    summary:
        'Mirip Sigatoka Hitam namun berkembang lebih lambat dan biasanya diawali garis kuning pucat di permukaan atas daun tua.',
    symptoms: [
      'Garis kuning pucat berukuran 1–2 mm sejajar urat daun, terutama di permukaan atas.',
      'Garis melebar menjadi bercak lonjong cokelat dengan lingkaran kuning (halo) mencolok.',
      'Bagian tengah bercak lama berubah kelabu pucat dengan tepi gelap.',
    ],
    causes: [
      'Infeksi jamur yang dipicu embun tebal, hujan berkepanjangan, dan gulma tinggi.',
      'Daun tua yang dibiarkan menumpuk di sekitar rumpun menjadi sumber inokulum.',
    ],
    treatments: [
      'Lakukan sanitasi kebun dengan memangkas daun tua yang mulai berbercak kuning-cokelat.',
      'Kurangi anakan berlebih (sisakan 1 induk + 1 anakan penerus) agar kebun tidak rimbun.',
      'Gunakan fungisida protektan (seperti mankozeb atau tembaga hidroksida) sesuai dosis label bila diperlukan.',
    ],
    prevention: [
      'Bersihkan gulma rutin agar kelembapan mikro di sekitar tajuk rendah.',
      'Berikan pupuk organik dan unsur mikro seimbang untuk memperkuat jaringan daun.',
    ],
  ),
  DiseaseInfo(
    id: 'cordana_leaf_spot',
    name: 'Bercak Daun Cordana',
    scientificName: 'Neocordana musae',
    pathogenType: 'Jamur (Fungi)',
    riskLevel: 'Sedang',
    isHighRisk: false,
    category: DiseaseSymptomCategory.leafSpot,
    accentColor: Color(0xFFEA580C),
    icon: Icons.blur_circular_rounded,
    visualCueCaption: 'Bercak oval bermata konsentris + pita kuning di tepi daun',
    summary:
        'Penyakit jamur sekunder yang sering muncul bersamaan dengan Sigatoka atau pada tepi daun yang terluka karena angin.',
    symptoms: [
      'Bercak besar berbentuk oval atau mata (berpola cincin konsentris) berwarna cokelat pucat.',
      'Dikelilingi pita kuning terang yang sangat kontras di sekeliling bercak.',
      'Sering dimulai dari tepi helai daun lalu meluas ke arah tulang daun utama.',
    ],
    causes: [
      'Kelembapan udara tinggi dan luka mekanis pada daun akibat angin kencang.',
      'Tanaman mengalami stres kekurangan kalium atau kelebihan naungan.',
    ],
    treatments: [
      'Potong bagian daun yang terinfeksi Cordana dan singkirkan dari lahan.',
      'Tingkatkan ketersediaan unsur Kalium (K) serta perbaiki drainase tanah.',
      'Aplikasi fungisida kontak secara terukur bila kerusakan melebihi 15% tajuk.',
    ],
    prevention: [
      'Pasang tanaman pemecah angin di tepi kebun yang sering diterpa angin kencang.',
      'Jaga sanitasi daun kering di sekitar batang semu.',
    ],
  ),
  DiseaseInfo(
    id: 'panama_fusarium',
    name: 'Layu Fusarium (Penyakit Panama)',
    scientificName: 'Fusarium oxysporum f. sp. cubense (Foc)',
    pathogenType: 'Jamur Tular Tanah',
    riskLevel: 'Sangat Tinggi',
    isHighRisk: true,
    category: DiseaseSymptomCategory.wiltYellowing,
    accentColor: Color(0xFFB91C1C),
    icon: Icons.dangerous_rounded,
    visualCueCaption: 'Daun tua menguning dari pinggir ke tengah lalu patah terkulai',
    summary:
        'Penyakit tular tanah yang menyumbat pembuluh air tanaman. Menguningkan daun dari tepi daun tua lalu menyebar hingga seluruh tanaman layu dan mati.',
    symptoms: [
      'Daun tua menguning mulai dari tepi mengarah ke tulang tengah, lalu tangkai patah menggantung seperti rok.',
      'Daun muda menjadi pucat, kaku, dan pertumbuhannya terhenti.',
      'Jika batang semu dibelah melintang, terlihat perubahan warna cokelat kemerahan di jaringan pembuluh.',
    ],
    causes: [
      'Bibit/bonggol yang sudah terinfeksi, tanah/lumpur yang terbawa sepatu, alat pertanian, atau aliran air.',
      'Spora jamur mampu bertahan puluhan tahun di dalam tanah.',
    ],
    treatments: [
      'Jangan menebang sembarangan di tempat — karantina rumpun yang positif terinfeksi.',
      'Musnahkan rumpun sakit (cabut/injeksi herbisida lalu bakar di lokasi) agar tanah terkontaminasi tidak terbawa keluar.',
      'Sterilkan parang, cangkul, dan alas kaki dengan disinfektan setiap selesai menangani rumpun sakit.',
    ],
    prevention: [
      'Gunakan bibit bebas penyakit (kultur jaringan tersertifikasi).',
      'Aplikasikan agen hayati Trichoderma spp. bersama pupuk kandang matang saat tanam.',
      'Hindari pengaliran air irigasi dari blok terinfeksi ke blok sehat.',
    ],
  ),
  DiseaseInfo(
    id: 'blood_moko_disease',
    name: 'Penyakit Darah / Layu Bakteri (Moko)',
    scientificName: 'Ralstonia syzygii subsp. celebesensis',
    pathogenType: 'Bakteri',
    riskLevel: 'Sangat Tinggi',
    isHighRisk: true,
    category: DiseaseSymptomCategory.wiltYellowing,
    accentColor: Color(0xFF991B1B),
    icon: Icons.water_drop_rounded,
    visualCueCaption: 'Daun menguning mendadak & jantung pisang menghitam kering',
    summary:
        'Serangan bakteri pembuluh yang cepat menular melalui serangga pengunjung bunga jantan (jantung pisang) dan pisau pemotong yang tidak steril.',
    symptoms: [
      'Daun menguning mendadak dan layu dimulai dari daun tua atau daun muda secara acak.',
      'Jantung pisang (bunga jantan) menghitam dan mengering.',
      'Buah tampak normal di luar namun bagian dalam membusuk cokelat kemerahan; keluar lendir putih-kemerahan bila batang dipotong.',
    ],
    causes: [
      'Serangga penyerbuk yang hinggap dari jantung pisang sakit ke pohon sehat.',
      'Pisau/parang pemanen atau pemangkas yang dipakai bergantian tanpa disterilkan.',
    ],
    treatments: [
      'Segera bongkar dan musnahkan rumpun terinfeksi beserta buahnya (kubur dalam atau bakar).',
      'Lakukan sterilisasi alat potong wajib dengan larutan pemutih 10% atau alkohol 70%.',
      'Laporkan kejadian ke petugas POPT/PPL setempat untuk pengendalian skala kawasan.',
    ],
    prevention: [
      'Bungkus tandan buah sejak awal muncul dan potong jantung pisang segera setelah sisir terakhir terbentuk menggunakan alat yang steril atau dibungkus plastik.',
      'Jangan menanam kembali pisang di lubang bekas tanaman sakit minimal selama 6–12 bulan.',
    ],
  ),
  DiseaseInfo(
    id: 'pestalotiopsis',
    name: 'Bercak Daun Pestalotiopsis',
    scientificName: 'Pestalotiopsis palmarum / P. leprogena',
    pathogenType: 'Jamur (Fungi)',
    riskLevel: 'Rendah – Sedang',
    isHighRisk: false,
    category: DiseaseSymptomCategory.leafSpot,
    accentColor: Color(0xFF7C3AED),
    icon: Icons.spa_rounded,
    visualCueCaption: 'Tepi/ujung daun kering kelabu keputihan dengan garis cokelat',
    summary:
        'Menyebabkan bercak kering keabu-abuan tidak beraturan di tepi atau ujung daun, umumnya menyerang tanaman yang lemah atau kekurangan hara.',
    symptoms: [
      'Bercak cokelat kering dengan bagian tengah abu-abu keputihan dan titik hitam kecil (tubuh buah jamur).',
      'Umumnya muncul pada ujung daun tua atau bekas gigitan serangga.',
    ],
    causes: [
      'Stres kekeringan, kekurangan nutrisi, atau luka daun akibat hama pemakan daun.',
    ],
    treatments: [
      'Pangkas daun tua yang mengering dan tingkatkan pemupukan organik serta kecukupan air.',
      'Kendalikan serangga penggigit daun agar tidak membuka jalan masuk jamur.',
    ],
    prevention: [
      'Jaga vigor tanaman lewat penyiraman cukup pada musim kemarau dan mulsa organik di pangkal batang.',
    ],
  ),
  DiseaseInfo(
    id: 'healthy_leaf',
    name: 'Ciri Daun Pisang Sehat',
    scientificName: 'Musa spp. (Standar Sehat)',
    pathogenType: 'Kondisi Ideal',
    riskLevel: 'Aman',
    isHighRisk: false,
    category: DiseaseSymptomCategory.healthy,
    accentColor: Color(0xFF1E7E4A),
    icon: Icons.verified_rounded,
    visualCueCaption: 'Hijau segar merata, tulang daun paralel bersih tanpa bercak',
    summary:
        'Daun pisang sehat memiliki warna hijau cerah merata, permukaan bersih tanpa garis cokelat/hitam atau lingkaran kuning, serta pelepah kokoh.',
    symptoms: [
      'Warna hijau segar merata dari pangkal hingga ujung helai daun.',
      'Tidak ada garis nekrosis sejajar tulang daun maupun bercak melingkar kuning.',
      'Minimal terdapat 8–10 helai daun hijau aktif saat tanaman mulai berbunga untuk hasil tandan optimal.',
    ],
    causes: [
      'Sanitasi kebun baik, sirkulasi udara lancar, dan nutrisi NPK + organik seimbang.',
    ],
    treatments: [
      'Pertahankan jadwal pemupukan dan kebersihan gulma secara konsisten.',
      'Lakukan pemindaian berkala setiap 1–2 minggu untuk deteksi dini.',
    ],
    prevention: [
      'Jaga kebersihan alat potong kebun dan lakukan pemangkasan daun tua yang sudah mengering alami.',
    ],
  ),
];

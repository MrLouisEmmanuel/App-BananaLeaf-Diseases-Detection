/// Hasil analisis mendalam dari Gemini AI (atau fallback offline).
class AiDiagnosis {
  final bool isBananaLeaf;
  final String diseaseName;
  final String scientificName;
  final String description;
  final List<String> solutions;
  final List<String> preventionTips;
  final String modelUsed;
  final bool isOfflineFallback;

  const AiDiagnosis({
    required this.isBananaLeaf,
    required this.diseaseName,
    required this.scientificName,
    required this.description,
    required this.solutions,
    required this.preventionTips,
    required this.modelUsed,
    this.isOfflineFallback = false,
  });

  factory AiDiagnosis.fromJson(
    Map<String, dynamic> json, {
    required String modelUsed,
    bool fallbackHealthy = true,
  }) {
    final isLeaf = json['is_banana_leaf'] is bool
        ? json['is_banana_leaf'] as bool
        : true;

    final rawSolutions = json['solutions'];
    final solutions = rawSolutions is List
        ? rawSolutions.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final rawPrevention = json['prevention_tips'];
    final prevention = rawPrevention is List
        ? rawPrevention.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    return AiDiagnosis(
      isBananaLeaf: isLeaf,
      diseaseName: (json['disease_name'] ??
              (isLeaf
                  ? (fallbackHealthy ? 'Daun Pisang Sehat' : 'Penyakit Daun Terdeteksi')
                  : 'Bukan Daun Pisang'))
          .toString()
          .trim(),
      scientificName: (json['scientific_name'] ?? '').toString().trim(),
      description: (json['description'] ?? 'Analisis detail tidak tersedia.').toString().trim(),
      solutions: solutions.isNotEmpty
          ? solutions
          : const ['Pantau kondisi tanaman secara berkala dan konsultasikan dengan PPL setempat.'],
      preventionTips: prevention,
      modelUsed: modelUsed,
      isOfflineFallback: false,
    );
  }

  /// Fallback panduan lokal otomatis ketika petani sedang di kebun tanpa sinyal internet.
  factory AiDiagnosis.offlineFallback({
    required bool isHealthy,
    required double infectedAreaPercentage,
    String? reason,
  }) {
    final reasonSuffix = (reason != null && reason.isNotEmpty)
        ? '\n\n*Catatan:* $reason'
        : '';

    if (isHealthy) {
      return AiDiagnosis(
        isBananaLeaf: true,
        diseaseName: 'Daun Pisang Sehat',
        scientificName: 'Musa spp. (Kondisi Normal)',
        description:
            'Pemindaian offline U-Net menunjukkan luas bercak di bawah 1% (${infectedAreaPercentage.toStringAsFixed(2)}%). '
            'Daun terlihat sehat tanpa indikasi serangan jamur atau bakteri yang signifikan.$reasonSuffix',
        solutions: const [
          'Lanjutkan pemupukan berimbang (NPK + kompos/pupuk kandang matang) sesuai umur tanaman.',
          'Jaga kebersihan sekitar rumpun pisang dari gulma dan sisa daun kering.',
          'Pastikan saluran drainase kebun lancar agar tanah tidak tergenang saat hujan.',
          'Lakukan pemeriksaan rutin bagian bawah daun setiap 1–2 minggu sekali.',
        ],
        preventionTips: const [
          'Atur jarak tanam ideal (minimal 2,5 × 2,5 meter) agar sirkulasi udara optimal.',
          'Sterilkan parang/pisau pemangkas dengan alkohol 70% atau larutan pemutih 10% sebelum berpindah rumpun.',
        ],
        modelUsed: 'Mode Offline (U-Net Lokal)',
        isOfflineFallback: true,
      );
    }

    return AiDiagnosis(
      isBananaLeaf: true,
      diseaseName: 'Indikasi Penyakit Daun (Mode Offline)',
      scientificName: 'Perlu konfirmasi online / PPL',
      description:
          'Model U-Net on-device mendeteksi area bercak sebesar **${infectedAreaPercentage.toStringAsFixed(2)}%** '
          'yang ditandai warna merah pada gambar. Hubungkan ke internet dan tekan **"Analisis Gemini AI"** '
          'untuk identifikasi jenis penyakit spesifik (misal Sigatoka Hitam, Sigatoka Kuning, atau Bercak Cordana), '
          'atau bandingkan langsung di menu **Katalog Penyakit**.$reasonSuffix',
      solutions: const [
        'Pangkas bagian daun yang berbercak parah (lebih dari 50% rusak) menggunakan pisau bersih.',
        'Kumpulkan daun hasil pangkasan lalu bakar atau kubur jauh dari area kebun agar spora tidak menyebar.',
        'Sterilkan alat potong dengan alkohol 70% atau pemutih encer setiap berpindah pohon.',
        'Perbaiki sirkulasi udara kebun dengan menjarangkan anakan dan membersihkan gulma lembap.',
        'Jika infeksi terus meluas, konsultasikan foto hasil scan ini ke Penyuluh Pertanian Lapangan (PPL) terdekat.',
      ],
      preventionTips: const [
        'Hindari penyiraman langsung ke tajuk daun pada sore/malam hari.',
        'Tambahkan pupuk Kalium (KCl/ZK) untuk meningkatkan ketahanan jaringan daun.',
      ],
      modelUsed: 'Mode Offline (U-Net Lokal)',
      isOfflineFallback: true,
    );
  }
}

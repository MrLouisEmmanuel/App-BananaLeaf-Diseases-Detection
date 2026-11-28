import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/utils/date_formatter.dart';
import '../models/ai_diagnosis.dart';
import '../models/segmentation_result.dart';

/// Layanan berbagi laporan diagnosis ke WhatsApp / grup tani / Penyuluh Pertanian (PPL).
class ShareReportService {
  ShareReportService._();

  static String buildSummaryText({
    required DateTime timestamp,
    required SeverityLevel severity,
    required double infectedAreaPercentage,
    required double confidencePercentage,
    required AiDiagnosis diagnosis,
    String farmerNote = '',
  }) {
    final buffer = StringBuffer()
      ..writeln('=== LAPORAN DETEKSI DAUN PISANG (LeafScan) ===')
      ..writeln('Tanggal     : ${DateFormatter.formatShort(timestamp)}')
      ..writeln('Status      : ${severity.label}')
      ..writeln('Diagnosis   : ${diagnosis.diseaseName}')
      ..writeln(
        diagnosis.scientificName.isNotEmpty
            ? 'Ilmiah      : ${diagnosis.scientificName}'
            : '',
      )
      ..writeln('Luas Bercak : ${infectedAreaPercentage.toStringAsFixed(2)}%')
      ..writeln('Keyakinan   : ${confidencePercentage.toStringAsFixed(1)}%');

    if (farmerNote.trim().isNotEmpty) {
      buffer.writeln('Catatan     : ${farmerNote.trim()}');
    }

    buffer
      ..writeln()
      ..writeln('Ringkasan:')
      ..writeln(diagnosis.description.replaceAll('**', ''))
      ..writeln()
      ..writeln('Langkah Penanganan:');

    for (int i = 0; i < diagnosis.solutions.length; i++) {
      buffer.writeln('${i + 1}. ${diagnosis.solutions[i]}');
    }

    buffer
      ..writeln()
      ..writeln('Sumber Analisis: U-Net On-Device + ${diagnosis.modelUsed}');

    return buffer.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  static Future<void> shareReport({
    required Uint8List overlayBytes,
    required DateTime timestamp,
    required SeverityLevel severity,
    required double infectedAreaPercentage,
    required double confidencePercentage,
    required AiDiagnosis diagnosis,
    String farmerNote = '',
  }) async {
    final tempDir = await getTemporaryDirectory();
    final imageFile = File(
      p.join(
        tempDir.path,
        'leafscan_report_${timestamp.millisecondsSinceEpoch}.jpg',
      ),
    );
    await imageFile.writeAsBytes(overlayBytes, flush: true);

    final text = buildSummaryText(
      timestamp: timestamp,
      severity: severity,
      infectedAreaPercentage: infectedAreaPercentage,
      confidencePercentage: confidencePercentage,
      diagnosis: diagnosis,
      farmerNote: farmerNote,
    );

    await Share.shareXFiles(
      [XFile(imageFile.path, mimeType: 'image/jpeg')],
      text: text,
      subject: 'Laporan LeafScan - ${diagnosis.diseaseName}',
    );
  }
}

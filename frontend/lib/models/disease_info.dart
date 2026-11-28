import 'package:flutter/material.dart';

/// Model data untuk Pustaka/Katalog Penyakit Daun Pisang Offline.
class DiseaseInfo {
  final String id;
  final String name;
  final String scientificName;
  final String pathogenType;
  final String riskLevel;
  final Color accentColor;
  final IconData icon;
  final String summary;
  final List<String> symptoms;
  final List<String> causes;
  final List<String> treatments;
  final List<String> prevention;

  const DiseaseInfo({
    required this.id,
    required this.name,
    required this.scientificName,
    required this.pathogenType,
    required this.riskLevel,
    required this.accentColor,
    required this.icon,
    required this.summary,
    required this.symptoms,
    required this.causes,
    required this.treatments,
    required this.prevention,
  });
}

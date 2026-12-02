import 'package:flutter/material.dart';

/// Kategori gejala visual agar petani mudah mencari tanpa hafal nama ilmiah.
enum DiseaseSymptomCategory {
  leafSpot('Bercak Daun'),
  wiltYellowing('Layu & Menguning'),
  healthy('Daun Sehat');

  final String label;
  const DiseaseSymptomCategory(this.label);
}

/// Model data untuk Pustaka/Katalog Penyakit Daun Pisang Offline.
class DiseaseInfo {
  final String id;
  final String name;
  final String scientificName;
  final String pathogenType;
  final String riskLevel;
  final bool isHighRisk;
  final DiseaseSymptomCategory category;
  final Color accentColor;
  final IconData icon;
  final String visualCueCaption;
  final String? imageAsset;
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
    this.isHighRisk = false,
    required this.category,
    required this.accentColor,
    required this.icon,
    required this.visualCueCaption,
    this.imageAsset,
    required this.summary,
    required this.symptoms,
    required this.causes,
    required this.treatments,
    required this.prevention,
  });
}

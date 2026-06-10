class DetectionResult {
  final String status;
  final String timestamp;
  final bool isHealthy;
  final String diseaseName;
  final double accuracy;
  final double infectedAreaPercentage;
  final String originalImageUrl;
  final String heatmapImageUrl;
  final String description;
  final List<String> solutions;
  final String modelUsed;

  DetectionResult({
    required this.status,
    required this.timestamp,
    required this.isHealthy,
    required this.diseaseName,
    required this.accuracy,
    required this.infectedAreaPercentage,
    required this.originalImageUrl,
    required this.heatmapImageUrl,
    required this.description,
    required this.solutions,
    required this.modelUsed,
  });

  factory DetectionResult.fromJson(Map<String, dynamic> json) {
    final results = json['detection_results'] ?? {};
    final explanation = json['ai_explanation'] ?? {};

    return DetectionResult(
      status: json['status'] ?? '',
      timestamp: json['timestamp'] ?? '',
      isHealthy: results['is_healthy'] ?? true,
      diseaseName: results['disease_name'] ?? '',
      accuracy: (results['accuracy'] ?? 0).toDouble(),
      infectedAreaPercentage: (results['infected_area_percentage'] ?? 0).toDouble(),
      originalImageUrl: results['original_image_url'] ?? '',
      heatmapImageUrl: results['heatmap_image_url'] ?? '',
      description: explanation['description'] ?? '',
      solutions: List<String>.from(explanation['solutions'] ?? []),
      modelUsed: explanation['model_used'] ?? '',
    );
  }
}

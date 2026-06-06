import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/detection_result.dart';

class ResultScreen extends StatelessWidget {
  final DetectionResult result;
  final File originalImage;

  const ResultScreen({Key? key, required this.result, required this.originalImage}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Deteksi'),
        backgroundColor: Colors.green,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Colors.red[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red[200]!)
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          Text(
                            'Penyakit Terdeteksi:',
                            style: TextStyle(fontSize: 14, color: Colors.red[700]),
                          ),
                          Text(
                            result.diseaseName,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.red),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Confidence Score: ${result.confidenceScore}%',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                      ],
                  )
              ),
              const SizedBox(height: 20),
              const Text('Gambar Heatmap:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(
                  imageUrl: result.heatmapImageUrl,
                  placeholder: (context, url) => Container(
                      height: 250, 
                      color: Colors.grey[200], 
                      child: const Center(child: CircularProgressIndicator())
                  ),
                  errorWidget: (context, url, error) => Container(
                      height: 250,
                      color: Colors.grey[200],
                      child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                              Icon(Icons.error, color: Colors.red, size: 50),
                              SizedBox(height: 10),
                              Text('Gagal memuat Heatmap')
                          ]
                      ),
                  ),
                  height: 250,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 20),
              const Text('Penjelasan Medis:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(result.description, style: const TextStyle(fontSize: 16, height: 1.5)),
              const SizedBox(height: 20),
              const Text('Solusi & Pencegahan:', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              ...result.solutions.map((solution) => Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(solution, style: const TextStyle(fontSize: 16, height: 1.4))),
                  ],
                ),
              )).toList(),
            ],
          ),
        ),
      ),
    );
  }
}

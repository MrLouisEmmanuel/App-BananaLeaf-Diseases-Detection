import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/detection_result.dart';

class ApiService {
  // Cloud Run production API endpoint
  static const String baseUrl = 'https://banana-leaf-api-333085609062.us-central1.run.app/api/v1';

  Future<DetectionResult?> detectDisease(File imageFile) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/detect'));
      request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));
      
      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final jsonResponse = json.decode(response.body);
        return DetectionResult.fromJson(jsonResponse);
      } else {
        print('API Error: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      print('Exception during API call: $e');
      return null;
    }
  }
}

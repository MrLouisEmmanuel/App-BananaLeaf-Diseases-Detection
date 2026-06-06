import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/detection_result.dart';

class ApiService {
  // Use 10.0.2.2 for Android emulator to localhost, or your server IP. Change as needed.
  static const String baseUrl = 'http://10.0.2.2:8000/api/v1';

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

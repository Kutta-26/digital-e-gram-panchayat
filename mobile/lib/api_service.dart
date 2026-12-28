import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Use http://127.0.0.1:8000 for Chrome/Web/Windows desktop.
  // If using Android Emulator, change to http://10.0.2.2:8000.
  static const String baseUrl = 'http://127.0.0.1:8000';

  static Future<List<dynamic>> getNotifications({
    int? wardNumber,
    String? targetGroup,
  }) async {
    final params = <String, String>{};
    if (wardNumber != null) params['ward_number'] = wardNumber.toString();
    if (targetGroup != null) params['target_group'] = targetGroup;

    final uri = Uri.parse('$baseUrl/notifications').replace(queryParameters: params);
    final res = await http.get(uri);
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception('Failed to load notifications (${res.statusCode})');
  }

  static Future<Map<String, dynamic>> askSchemeAI(String question) async {
    final res = await http.post(
      Uri.parse('$baseUrl/rag/ask'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'question': question, 'top_k': 3}),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to query AI (${res.statusCode})');
  }

  static Future<Map<String, dynamic>> submitComplaint({
    required String citizenName,
    required int wardNumber,
    required String rawText,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/complaints/submit'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'citizen_name': citizenName,
        'ward_number': wardNumber,
        'language': 'en',
        'raw_text': rawText,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Failed to submit complaint (${res.statusCode})');
  }

  static Future<List<dynamic>> getComplaints() async {
    final res = await http.get(Uri.parse('$baseUrl/complaints'));
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception('Failed to load complaints (${res.statusCode})');
  }
}

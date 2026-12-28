import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static String? authToken;
  static Map<String, dynamic>? currentUser;

  static Map<String, String> _headers({bool includeAuth = true}) {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (includeAuth && authToken != null && authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  static void logout() {
    authToken = null;
    currentUser = null;
  }

  static String _extractError(http.Response res, String fallback) {
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['detail'] != null) {
        return body['detail'].toString();
      }
    } catch (_) {}
    return '$fallback (${res.statusCode})';
  }

  // -------- AUTH --------
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: _headers(includeAuth: false),
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      authToken = data['access_token'] as String?;
      currentUser = data['user'] as Map<String, dynamic>?;
      return data;
    }
    throw Exception(_extractError(res, 'Login failed'));
  }

  static Future<Map<String, dynamic>> sendOtp({
    required String channel, // 'email' or 'phone'
    String? email,
    String? phone,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/send-otp'),
      headers: _headers(includeAuth: false),
      body: jsonEncode({
        'channel': channel,
        'email': email,
        'phone': phone,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to send OTP'));
  }

  static Future<Map<String, dynamic>> signup({
    required String name,
    required String email,
    required String phone,
    required String password,
    required int wardNumber,
    required String targetGroup,
    required String otpChannel,
    required String otpCode,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/signup'),
      headers: _headers(includeAuth: false),
      body: jsonEncode({
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        'ward_number': wardNumber,
        'target_group': targetGroup,
        'otp_channel': otpChannel,
        'otp_code': otpCode,
      }),
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      authToken = data['access_token'] as String?;
      currentUser = data['user'] as Map<String, dynamic>?;
      return data;
    }
    throw Exception(_extractError(res, 'Signup failed'));
  }

  // -------- SCHEMES & NOTIFICATIONS --------
  static Future<List<dynamic>> getNotifications({
    int? wardNumber,
    String? targetGroup,
  }) async {
    final params = <String, String>{};
    if (wardNumber != null) params['ward_number'] = wardNumber.toString();
    if (targetGroup != null) params['target_group'] = targetGroup;
    final uri = Uri.parse('$baseUrl/notifications').replace(queryParameters: params);
    final res = await http.get(uri, headers: _headers());
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to load notifications'));
  }

  static Future<List<dynamic>> getSchemes() async {
    final res = await http.get(Uri.parse('$baseUrl/schemes'), headers: _headers());
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to load schemes'));
  }

  static Future<Map<String, dynamic>> publishScheme({
    required String title,
    required String targetGroup,
    required String summary,
    String? deadline,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/schemes/publish'),
      headers: _headers(),
      body: jsonEncode({
        'title': title,
        'target_group': targetGroup,
        'summary': summary,
        'deadline': (deadline == null || deadline.isEmpty) ? null : deadline,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to publish scheme'));
  }

  static Future<Map<String, dynamic>> updateScheme({
    required String schemeId,
    required String title,
    required String targetGroup,
    required String summary,
    String? deadline,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/schemes/$schemeId'),
      headers: _headers(),
      body: jsonEncode({
        'title': title,
        'target_group': targetGroup,
        'summary': summary,
        'deadline': (deadline == null || deadline.isEmpty) ? null : deadline,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to update scheme'));
  }

  static Future<void> deleteScheme(String schemeId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/schemes/$schemeId'),
      headers: _headers(),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Failed to delete scheme'));
    }
  }

  // -------- AI / RAG --------
  static Future<Map<String, dynamic>> askSchemeAI(String question) async {
    final res = await http.post(
      Uri.parse('$baseUrl/rag/ask'),
      headers: _headers(),
      body: jsonEncode({'question': question, 'top_k': 3}),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to query AI'));
  }

  // -------- COMPLAINTS --------
  static Future<Map<String, dynamic>> submitComplaint({
    required String citizenName,
    required int wardNumber,
    required String rawText,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/complaints/submit'),
      headers: _headers(),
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
    throw Exception(_extractError(res, 'Failed to submit complaint'));
  }

  static Future<List<dynamic>> getComplaints() async {
    final res = await http.get(Uri.parse('$baseUrl/complaints'), headers: _headers());
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to load complaints'));
  }

  static Future<Map<String, dynamic>> respondToComplaint({
    required String complaintId,
    required String status,
    String? officialResponse,
  }) async {
    final res = await http.patch(
      Uri.parse('$baseUrl/complaints/$complaintId/respond'),
      headers: _headers(),
      body: jsonEncode({
        'status': status,
        'official_response': officialResponse,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to update complaint'));
  }

  // -------- ADMIN: USERS --------
  static Future<List<dynamic>> getUsers() async {
    final res = await http.get(Uri.parse('$baseUrl/admin/users'), headers: _headers());
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as List<dynamic>;
    }
    throw Exception(_extractError(res, 'Failed to load users'));
  }

  static Future<void> toggleUserAccess(String userId, bool isActive) async {
    final res = await http.patch(
      Uri.parse('$baseUrl/admin/users/$userId/access'),
      headers: _headers(),
      body: jsonEncode({'is_active': isActive}),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Failed to update user access'));
    }
  }
}

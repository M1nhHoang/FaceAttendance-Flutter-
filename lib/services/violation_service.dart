import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import '../globals.dart' as globals;

/// Service for managing violations and quota via API
class ViolationService {
  /// Get current user's violations
  static Future<Map<String, dynamic>> getMyViolations({
    DateTime? startDate,
    DateTime? endDate,
    String? violationType,
    int page = 1,
    int limit = 10,
  }) async {
    try {
      final queryParams = <String, String>{
        'user': globals.gUserLogin,
        'page': page.toString(),
        'limit': limit.toString(),
      };

      if (startDate != null) {
        queryParams['start_date'] = startDate.toIso8601String().split('T')[0];
      }
      if (endDate != null) {
        queryParams['end_date'] = endDate.toIso8601String().split('T')[0];
      }

      // Choose endpoint based on violation type (only 3 types: late, early_leave, no_checkout)
      String endpoint;
      if (violationType == 'late') {
        endpoint = '/violations/checkin-late';
      } else if (violationType == 'early_leave') {
        endpoint = '/violations/checkout-early';
      } else if (violationType == 'no_checkout') {
        endpoint = '/violations/auto-checkout';
      } else {
        // Default to late violations
        endpoint = '/violations/checkin-late';
      }

      final url = Uri.parse('${globals.API_BASE_URL}$endpoint')
          .replace(queryParameters: queryParams);
      
      print('getMyViolations URL: $url');
      final response = await http.get(url).timeout(
        const Duration(seconds: 15),
      );

      print('getMyViolations status: ${response.statusCode}');
      print('getMyViolations response body (first 300 chars): ${response.body.substring(0, response.body.length > 300 ? 300 : response.body.length)}');
      
      if (response.statusCode == 200) {
        print('getMyViolations response: ${response.body}');
        final data = jsonDecode(response.body);
        
        // Auto-checkout endpoint returns 'logs' instead of 'violations'
        final List<dynamic> violationsJson = violationType == 'no_checkout' 
            ? (data['logs'] ?? [])
            : (data['violations'] ?? []);
            
        final violations = violationsJson
            .map((json) => Violation.fromJson(json))
            .toList();

        return {
          'success': true,
          'violations': violations,
          'page': data['page'] ?? 1,
          'total_pages': data['total_pages'] ?? 1,
          'total': data['total'] ?? 0,
        };
      } else {
        print('getMyViolations error status: ${response.statusCode}');
        print('getMyViolations error body: ${response.body}');
        try {
          final data = jsonDecode(response.body);
          return {
            'success': false,
            'message': data['error'] ?? 'Failed to fetch violations',
            'violations': <Violation>[],
          };
        } catch (e) {
          return {
            'success': false,
            'message': 'Server error: ${response.statusCode} - ${response.body.substring(0, response.body.length > 100 ? 100 : response.body.length)}',
            'violations': <Violation>[],
          };
        }
      }
    } catch (e) {
      print('Error fetching my violations: $e');
      return {
        'success': false,
        'message': 'Network error: $e',
        'violations': <Violation>[],
      };
    }
  }

  /// Get all violations (Admin only)
  /// If admin: returns all violations. If regular user: returns only their violations
  static Future<Map<String, dynamic>> getAllViolations({
    DateTime? startDate,
    DateTime? endDate,
    String? violationType,
    int? userId,
    String? userName,
    int page = 1,
    int limit = 10,
  }) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
        'limit': limit.toString(),
      };

      // API: if user=hradmin -> returns all, else returns only that user's violations
      queryParams['user'] = (userName != null && userName.isNotEmpty) 
          ? userName 
          : globals.gUserLogin;
      
      if (startDate != null) {
        queryParams['start_date'] = startDate.toIso8601String().split('T')[0];
      }
      if (endDate != null) {
        queryParams['end_date'] = endDate.toIso8601String().split('T')[0];
      }

      // Choose endpoint based on violation type (3 types for violations tab: late, early_leave, no_checkout)
      // quota_usage is used in quota tab only
      String endpoint;
      if (violationType == 'late') {
        endpoint = '/violations/checkin-late';
      } else if (violationType == 'early_leave') {
        endpoint = '/violations/checkout-early';
      } else if (violationType == 'no_checkout') {
        endpoint = '/violations/auto-checkout';
      } else if (violationType == 'quota_usage') {
        endpoint = '/violations/quota-usage'; // Used in quota tab
      } else {
        // Default to late violations
        endpoint = '/violations/checkin-late';
      }

      final url = Uri.parse('${globals.API_BASE_URL}$endpoint')
          .replace(queryParameters: queryParams);
      
      final response = await http.get(url).timeout(
        const Duration(seconds: 15),
      );

      if (response.statusCode == 200) {
        print('getAllViolations response: ${response.body}');
        final data = jsonDecode(response.body);
        
        // Auto-checkout endpoint returns 'logs' instead of 'violations'
        final List<dynamic> violationsJson = violationType == 'no_checkout' 
            ? (data['logs'] ?? [])
            : (data['violations'] ?? []);
            
        final violations = violationsJson
            .map((json) => Violation.fromJson(json))
            .toList();

        return {
          'success': true,
          'violations': violations,
          'page': data['page'] ?? 1,
          'total_pages': data['total_pages'] ?? 1,
          'total': data['total'] ?? 0,
        };
      } else {
        print('getAllViolations error status: ${response.statusCode}');
        print('getAllViolations error body: ${response.body}');
        try {
          final data = jsonDecode(response.body);
          return {
            'success': false,
            'message': data['error'] ?? 'Failed to fetch violations',
            'violations': <Violation>[],
          };
        } catch (e) {
          return {
            'success': false,
            'message': 'Server error: ${response.statusCode} - ${response.body.substring(0, response.body.length > 100 ? 100 : response.body.length)}',
            'violations': <Violation>[],
          };
        }
      }
    } catch (e) {
      print('Error fetching all violations: $e');
      return {
        'success': false,
        'message': 'Network error: $e',
        'violations': <Violation>[],
      };
    }
  }
}

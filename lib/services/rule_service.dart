import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import '../globals.dart' as globals;

/// Service for managing attendance rules via API
class RuleService {
  /// Get active attendance rules
  static Future<AttendanceRule?> getActiveRules() async {
    try {
      final url = Uri.parse('${globals.API_BASE_URL}/api/v1/rules');
      final response = await http.get(url).timeout(
        const Duration(seconds: 15),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['rule'] != null) {
          return AttendanceRule.fromJson(data['rule']);
        }
      }
      return null;
    } catch (e) {
      print('Error fetching rules: $e');
      return null;
    }
  }

  /// Update attendance rules (Admin only)
  static Future<Map<String, dynamic>> updateRules(
    AttendanceRule rule,
  ) async {
    try {
      final url = Uri.parse('${globals.API_BASE_URL}/api/v1/rules');
      final response = await http.put(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(rule.toJson()),
      ).timeout(
        const Duration(seconds: 15),
      );

      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Rules updated successfully',
          'rule': data['rule'] != null ? AttendanceRule.fromJson(data['rule']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['error'] ?? 'Failed to update rules',
        };
      }
    } catch (e) {
      print('Error updating rules: $e');
      return {
        'success': false,
        'message': 'Network error: $e',
      };
    }
  }

  /// Get rules history (Admin only)
  static Future<List<AttendanceRule>> getRulesHistory({
    int page = 1,
    int limit = 10,
  }) async {
    try {
      final url = Uri.parse(
        '${globals.API_BASE_URL}/api/v1/rules/history?page=$page&limit=$limit',
      );
      final response = await http.get(url).timeout(
        const Duration(seconds: 15),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> rulesJson = data['rules'] ?? [];
        return rulesJson.map((json) => AttendanceRule.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching rules history: $e');
      return [];
    }
  }
}

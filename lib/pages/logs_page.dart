import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'employee_list_page.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../globals.dart' as globals;
import '../models/models.dart';
import '../services/services.dart';
import '../widgets/widgets.dart';
import 'checkin_page.dart';
import 'package:flutter/services.dart';
import 'config_time_page.dart';

class LogsPage extends StatefulWidget {
  final Future<void> Function()? onBeforeExport;
  final Future<void> Function()? onAfterExport;

  const LogsPage({super.key, this.onBeforeExport, this.onAfterExport});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  List<dynamic> logs = [];
  List<dynamic> filteredLogs = [];
  List<Violation> violations = [];
  List<Violation> filteredViolations = [];
  Timer? refreshTimer;
  bool isLoading = true;
  bool isLoadingViolations = false;
  bool isExportingPDF = false;
  String errorMessage = '';
  String filterMode = 'date';
  String selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());
  String searchName = '';
  String _urllogs = "";
  int _currentIndex = 1;
  String _violationTypeFilter = 'late'; // Default to late violations

  int currentPage = 1;
  int totalPages = 1;
  int limit = 10;
  
  int violationPage = 1;
  int violationTotalPages = 1;
  
  // Track current view: 'checkin', 'checkout', 'all', 'violations'
  String _selectedLogType = 'all';

  @override
  void initState() {
    super.initState();
    _buildUrl();
    fetchLogs();
  }

  void _buildUrl() {
    String queryParam = filterMode == 'month'
        ? 'month=$selectedMonth'
        : 'date=$selectedDate';
    _urllogs =
        "${globals.API_BASE_URL}/logs?$queryParam&user=${globals.gUserLogin}&page=$currentPage&limit=$limit";
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> fetchViolations({bool auto = false}) async {
    if (!auto && mounted) {
      setState(() {
        isLoadingViolations = true;
        errorMessage = '';
      });
    }

    try {
      DateTime? startDate;
      DateTime? endDate;
      
      if (filterMode == 'month') {
        final month = DateTime.parse('$selectedMonth-01');
        startDate = DateTime(month.year, month.month, 1);
        endDate = DateTime(month.year, month.month + 1, 0);
      } else {
        startDate = DateTime.parse(selectedDate);
        endDate = startDate;
      }

      final result = globals.gUserLogin == "hradmin" || globals.gUserLogin == "hradmin1"
          ? await ViolationService.getAllViolations(
              startDate: startDate,
              endDate: endDate,
              violationType: _violationTypeFilter,
              userName: searchName.isNotEmpty ? searchName : null,
              page: violationPage,
              limit: limit,
            )
          : await ViolationService.getMyViolations(
              startDate: startDate,
              endDate: endDate,
              violationType: _violationTypeFilter,
              page: violationPage,
              limit: limit,
            );

      if (result['success']) {
        if (!mounted) return;
        setState(() {
          violations = result['violations'];
          violationPage = result['page'] ?? 1;
          violationTotalPages = result['total_pages'] ?? 1;
          filteredViolations = violations;
          isLoadingViolations = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          errorMessage = result['message'] ?? 'Failed to load violations';
          isLoadingViolations = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'Error loading violations: $e';
        isLoadingViolations = false;
      });
    }
  }

  Widget _buildViolationsView() {
    if (isLoadingViolations) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage.isNotEmpty) {
      return Center(
        child: Text(
          errorMessage,
          style: const TextStyle(color: Colors.red),
        ),
      );
    }

    return Column(
      children: [
        // Date/Month selector and filter row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4),
          child: Column(
            children: [
              // Date/Month selector
              Row(
                children: [
                  DropdownButton<String>(
                    value: filterMode,
                    items: const [
                      DropdownMenuItem(
                        value: 'date',
                        child: SizedBox(
                          width: 80,
                          child: Text('📅 Ngày', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'month',
                        child: SizedBox(
                          width: 80,
                          child: Text('🗓️ Tháng', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => filterMode = value);
                        violationPage = 1;
                        fetchViolations();
                      }
                    },
                    isDense: true,
                    iconSize: 12,
                    style: const TextStyle(fontSize: 12, color: Colors.black),
                  ),
                  const SizedBox(width: 10),
                  if (filterMode == 'date')
                    TextButton.icon(
                      onPressed: pickDate,
                      icon: const Icon(Icons.calendar_today, size: 14),
                      label: Text(selectedDate, style: const TextStyle(fontSize: 13)),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.black87,
                        backgroundColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      ),
                    ),
                  if (filterMode == 'month')
                    TextButton.icon(
                      onPressed: pickMonth,
                      icon: const Icon(Icons.calendar_month, size: 18),
                      label: Text(selectedMonth, style: const TextStyle(fontSize: 13)),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.black87,
                        backgroundColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      ),
                    ),
                  const Spacer(),
                  // Admin: search by name
                  if (globals.gUserLogin == "hradmin" || globals.gUserLogin == "hradmin1")
                    Expanded(
                      flex: 2,
                      child: TextField(
                        onChanged: (value) {
                          setState(() {
                            searchName = value;
                            violationPage = 1;
                          });
                          fetchViolations();
                        },
                        style: const TextStyle(fontSize: 13, color: Colors.black, fontWeight: FontWeight.w500),
                        decoration: const InputDecoration(
                          labelText: '🔍Search by name',
                          labelStyle: TextStyle(fontSize: 12, color: Colors.grey),
                          border: OutlineInputBorder(borderSide: BorderSide.none),
                          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Violation type filter
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _violationTypeFilter,
                          isExpanded: true,
                          items: const [
                            DropdownMenuItem(value: 'late', child: Text('Đi trễ')),
                            DropdownMenuItem(value: 'early_leave', child: Text('Về sớm')),
                            DropdownMenuItem(value: 'no_checkout', child: Text('Auto Checkout')),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _violationTypeFilter = value ?? 'late';
                              violationPage = 1;
                            });
                            fetchViolations();
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        
        // Violations list
        Expanded(
          child: filteredViolations.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Không tìm thấy vi phạm',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (globals.gUserLogin == "hradmin" || globals.gUserLogin == "hradmin1")
                          Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              'Đang hiển thị tất cả vi phạm.\nNhập tên nhân viên để lọc theo người cụ thể.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: filteredViolations.length,
                  itemBuilder: (context, index) => _buildViolationCard(filteredViolations[index]),
                ),
        ),
        
        // Pagination
        if (violationTotalPages > 1) _buildViolationPagination(),
      ],
    );
  }

  Widget _buildViolationCard(Violation violation) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade300, width: 1),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ViolationBadge(violation: violation),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    violation.userName ?? 'Unknown',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  violation.violationDate.toString().split(' ')[0],
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              violation.notificationMessage ?? 
                (violation.violationType == 'missing_checkout' 
                  ? 'Tự động checkout' 
                  : '${violation.violationType}: ${violation.deviationMinutes} minutes'),
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
              ),
            ),
            if (violation.violationType != 'missing_checkout' && violation.deviationMinutes > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Deviation: ${violation.deviationMinutes} minutes',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildViolationPagination() {
    List<Widget> pages = [];

    void addPageButton(int page) {
      pages.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: page == violationPage
                  ? Colors.blue
                  : Colors.grey.shade300,
              foregroundColor: page == violationPage
                  ? Colors.white
                  : Colors.black,
              minimumSize: const Size(36, 36),
              padding: EdgeInsets.zero,
            ),
            onPressed: page == violationPage
                ? null
                : () {
                    setState(() => violationPage = page);
                    fetchViolations();
                  },
            child: Text("$page", style: const TextStyle(fontSize: 14)),
          ),
        ),
      );
    }

    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_back_ios, size: 16),
        onPressed: violationPage > 1
            ? () {
                setState(() => violationPage--);
                fetchViolations();
              }
            : null,
      ),
    );

    if (violationTotalPages <= 7) {
      for (int i = 1; i <= violationTotalPages; i++) addPageButton(i);
    } else {
      addPageButton(1);
      if (violationPage > 3) {
        pages.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('...', style: TextStyle(fontSize: 16)),
        ));
      }
      int start = (violationPage - 1).clamp(2, violationTotalPages - 1);
      int end = (violationPage + 1).clamp(2, violationTotalPages - 1);
      for (int i = start; i <= end; i++) {
        if (i != 1 && i != violationTotalPages) addPageButton(i);
      }
      if (violationPage < violationTotalPages - 2) {
        pages.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('...', style: TextStyle(fontSize: 16)),
        ));
      }
      if (violationTotalPages > 1) addPageButton(violationTotalPages);
    }

    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_forward_ios, size: 16),
        onPressed: violationPage < violationTotalPages
            ? () {
                setState(() => violationPage++);
                fetchViolations();
              }
            : null,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: pages,
      ),
    );
  }

  Future<void> fetchLogs({bool auto = false}) async {
    if (!auto && mounted) {
      setState(() {
        isLoading = true;
        errorMessage = '';
      });
    }

    _buildUrl();

    try {
      final response = await http
          .get(Uri.parse(_urllogs))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        final List<dynamic> newLogs = jsonResponse['logs'] ?? [];

        if (!mounted) return;
        logs = newLogs;
        currentPage = jsonResponse['page'] ?? 1;
        totalPages = jsonResponse['total_pages'] ?? 1;
        applyFilters();

        if (!mounted) return;
        setState(() {
          isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          errorMessage = '❌ Server returned error: ${response.statusCode}';
          isLoading = false;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        errorMessage = '⚠️ Connection timed out. Please try again.';
        isLoading = false;
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        errorMessage =
            '⚠️ Network connection lost. Please check your Wi-Fi or server.';
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = '❌ Unknown error: $e';
        isLoading = false;
      });
    }
  }

  String statusMessage = '';
  Future<void> sendReport({bool auto = false}) async {
    if (!auto && mounted) {
      setState(() {
        isLoading = true;
        errorMessage = '';
        statusMessage = '';
      });
    }

    final url = "${globals.API_BASE_URL}/send_email";
    try {
      final response = await http
          .post(
            Uri.parse(url),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "send_email": true,
              "recipient": "nguoinhan@gmail.com",
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (!mounted) return;
        setState(() {
          statusMessage = "Trạng thái: ${json['status']}";
          isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          errorMessage = '❌ Server returned error: ${response.statusCode}';
          isLoading = false;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        errorMessage = '⚠️ Connection timed out. Please try again.';
        isLoading = false;
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        errorMessage =
            '⚠️ Network connection lost. Please check your Wi-Fi or server.';
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = '❌ Lỗi không xác định: $e';
        isLoading = false;
      });
    }
  }

  void applyFilters() {
    filteredLogs = logs.where((log) {
      final name = log['name'] ?? '';
      final matchesName =
          searchName.isEmpty ||
          name.toLowerCase().contains(searchName.toLowerCase());

      bool matchesDateOrMonth = false;
      if (filterMode == 'date') {
        if (log['checkin_time'] != null) {
          matchesDateOrMonth = (log['checkin_time'] as String).startsWith(
            selectedDate,
          );
        }
      } else {
        if (log['checkin_time'] != null) {
          matchesDateOrMonth = (log['checkin_time'] as String).startsWith(
            selectedMonth,
          );
        }
      }

      // Filter by log type
      bool matchesLogType = true;
      if (_selectedLogType == 'checkin') {
        // Show only logs with check-in
        matchesLogType = log['checkin_time'] != null;
      } else if (_selectedLogType == 'checkout') {
        // Show only logs with check-out
        matchesLogType = log['checkout_time'] != null;
      }
      // For 'all', show everything

      return matchesName && matchesDateOrMonth && matchesLogType;
    }).toList();
  }

  String formatTime(String? timeStr) {
    if (timeStr == null) return "—";
    try {
      final dt = DateTime.parse(timeStr).toLocal();
      return DateFormat('HH:mm:ss dd/MM/yyyy').format(dt);
    } catch (_) {
      return timeStr;
    }
  }

  Widget buildLogCard(Map log) {
    Uint8List? imgIn;
    Uint8List? imgOut;
    try {
      if (log['image_in_base64'] != null) {
        imgIn = base64Decode(log['image_in_base64']);
      }
      if (log['image_out_base64'] != null) {
        imgOut = base64Decode(log['image_out_base64']);
      }
    } catch (_) {}
    final int ca = (log['ca'] ?? 0).toInt();
    int totaltimeCa = (log['total_time_ca'] ?? 0) as int;
    int totaltime = (log['total_time'] ?? 0) as int;
    final int hours = totaltimeCa ~/ 60;
    final int mins = totaltimeCa % 60;
    final int hours_tt = totaltime ~/ 60;
    final int mins_tt = totaltime % 60;
    final String formatted =
        '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
    final String formatted_tt =
        '${hours_tt.toString().padLeft(2, '0')}:${mins_tt.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.grey.shade300, width: 1),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cột trái: ảnh vào / ra
            Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.green, width: 3),
                  ),
                  child: ClipOval(
                    child: imgIn != null
                        ? Image.memory(
                            imgIn,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          )
                        : const Icon(Icons.login, size: 40, color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.red, width: 3),
                  ),
                  child: ClipOval(
                    child: imgOut != null
                        ? Image.memory(
                            imgOut,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          )
                        : const Icon(
                            Icons.logout,
                            size: 40,
                            color: Colors.grey,
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            // Cột phải: thông tin
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    log['name'] ?? '',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('⏰ Shift: $ca', style: const TextStyle(fontSize: 13)),
                  Text(
                    '⌛ Shift time: $formatted',
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    '⏱️ Total time: $formatted_tt',
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    "✅ In : ${formatTime(log['checkin_time'])}",
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    "❌ Out: ${formatTime(log['checkout_time'])}",
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    "📍 ${log['location'] ?? ''}",
                    style: const TextStyle(color: Colors.black, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> pickDate() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(selectedDate),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => selectedDate = DateFormat('yyyy-MM-dd').format(picked));
      currentPage = 1;
      
      // Reload appropriate data based on current tab
      if (_selected[3]) {
        // Violations tab
        violationPage = 1;
        fetchViolations();
      } else {
        // Logs tab
        fetchLogs();
      }
    }
  }

  Future<void> pickMonth() async {
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse('$selectedMonth-01'),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      helpText: 'Select month',
    );
    if (picked != null) {
      setState(() => selectedMonth = DateFormat('yyyy-MM').format(picked));
      currentPage = 1;
      
      // Reload appropriate data based on current tab
      if (_selected[3]) {
        // Violations tab
        violationPage = 1;
        fetchViolations();
      } else {
        // Logs tab
        fetchLogs();
      }
    }
  }

  void onSearchNameChanged(String name) {
    setState(() {
      searchName = name;
      applyFilters();
    });
  }

  final List<bool> _selected = [false, false, true, false];

  Widget buildPagination() {
    List<Widget> pages = [];

    void addPageButton(int page) {
      pages.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: page == currentPage
                  ? Colors.blue
                  : Colors.grey.shade300,
              foregroundColor: page == currentPage
                  ? Colors.white
                  : Colors.black,
              minimumSize: const Size(36, 36),
              padding: EdgeInsets.zero,
            ),
            onPressed: page == currentPage
                ? null
                : () {
                    setState(() => currentPage = page);
                    fetchLogs();
                  },
            child: Text("$page", style: const TextStyle(fontSize: 14)),
          ),
        ),
      );
    }

    // Previous button
    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_back_ios, size: 16),
        onPressed: currentPage > 1
            ? () {
                setState(() => currentPage--);
                fetchLogs();
              }
            : null,
      ),
    );

    if (totalPages <= 7) {
      for (int i = 1; i <= totalPages; i++) addPageButton(i);
    } else {
      // Always show first page
      addPageButton(1);

      int start = currentPage - 1;
      int end = currentPage + 1;

      if (start <= 2) start = 2;
      if (end >= totalPages - 1) end = totalPages - 1;

      if (start > 2)
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );

      for (int i = start; i <= end; i++) addPageButton(i);

      if (end < totalPages - 1)
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );

      // Always show last page
      addPageButton(totalPages);
    }

    // Next button
    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_forward_ios, size: 16),
        onPressed: currentPage < totalPages
            ? () {
                setState(() => currentPage++);
                fetchLogs();
              }
            : null,
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: pages),
    );
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent, // nền trong suốt (hoặc tím nhạt)
        statusBarIconBrightness: Brightness.dark, // icon + chữ đen
        statusBarBrightness: Brightness.light, // cho iOS
      ),
    );
    return Scaffold(
      // resizeToAvoidBottomInset: false,
      // extendBodyBehindAppBar: false,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: SafeArea(
          child: AppBar(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.purple.shade100,
            elevation: 0,
            centerTitle: true,
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            title: Container(
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.all(0),
              child: ToggleButtons(
                borderRadius: BorderRadius.zero,
                borderWidth: 0,
                renderBorder: false,
                fillColor: Colors.transparent,
                selectedBorderColor: Colors.transparent,
                selectedColor: Colors.white,
                color: Colors.grey.shade700,
                constraints: const BoxConstraints(minWidth: 70, minHeight: 40),
                isSelected: _selected,
                onPressed: (index) async {
                  setState(() {
                    for (int i = 0; i < _selected.length; i++)
                      _selected[i] = i == index;
                  });
                  if (index == 0) {
                    // Check-in tab - filter check-in logs
                    setState(() {
                      _selectedLogType = 'checkin';
                    });
                    applyFilters();
                  } else if (index == 1) {
                    // Check-out tab - filter check-out logs
                    setState(() {
                      _selectedLogType = 'checkout';
                    });
                    applyFilters();
                  } else if (index == 2) {
                    // All - show all logs
                    setState(() {
                      _selectedLogType = 'all';
                    });
                    applyFilters();
                  } else if (index == 3) {
                    // Violations tab
                    fetchViolations();
                  }
                },
                children: List.generate(4, (index) {
                  final labels = ["Check-in", "Check-out", "All", "Violations"];
                  final bool isActive = _selected[index];
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeInOut,
                    width: 75,
                    height: 28,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: isActive ? Colors.blue : Colors.transparent,
                      borderRadius: BorderRadius.circular(isActive ? 18 : 8),
                      border: Border.all(
                        color: isActive ? Colors.blue : Colors.transparent,
                        width: isActive ? 1.4 : 0,
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: Colors.blue.withOpacity(0.15),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      labels[index],
                      style: TextStyle(
                        fontSize: 11,
                        color: isActive ? Colors.white : Colors.grey.shade800,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: _selected[3]
            ? _buildViolationsView()
            : isLoading
            ? const Center(child: CircularProgressIndicator())
            : errorMessage.isNotEmpty
            ? Center(
                child: Text(
                  errorMessage,
                  style: const TextStyle(color: Colors.red),
                ),
              )
            : Column(
                children: [
                  // Filter row
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 1,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 35),
                            DropdownButton<String>(
                              value: filterMode,
                              items: const [
                                DropdownMenuItem(
                                  value: 'date',
                                  child: SizedBox(
                                    width: 80,
                                    child: Text(
                                      '📅 By day',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'month',
                                  child: SizedBox(
                                    width: 80,
                                    child: Text(
                                      '🗓️ By month',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => filterMode = value);
                                  currentPage = 1;
                                  fetchLogs();
                                }
                              },
                              isDense: true,
                              iconSize: 12,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black,
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (filterMode == 'date')
                              TextButton.icon(
                                onPressed: pickDate,
                                icon: const Icon(
                                  Icons.calendar_today,
                                  size: 14,
                                ),
                                label: Text(
                                  selectedDate,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.black87,
                                  backgroundColor: Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                              ),
                            if (filterMode == 'month')
                              TextButton.icon(
                                onPressed: pickMonth,
                                icon: const Icon(
                                  Icons.calendar_month,
                                  size: 18,
                                ),
                                label: Text(
                                  selectedMonth,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.black87,
                                  backgroundColor: Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 5),
                            if (globals.gUserLogin == "hradmin")
                              Expanded(
                                child: TextField(
                                  onChanged: onSearchNameChanged,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Colors.black,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: '🔍Search by name',
                                    labelStyle: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey,
                                    ),
                                    border: OutlineInputBorder(
                                      borderSide: BorderSide.none,
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    floatingLabelBehavior:
                                        FloatingLabelBehavior.never,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Logs list
                  Expanded(
                    child: filteredLogs.isEmpty
                        ? const Center(child: Text("No logs found"))
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 10),
                            itemCount: filteredLogs.length,
                            itemBuilder: (context, index) =>
                                buildLogCard(filteredLogs[index]),
                          ),
                  ),
                  // Pagination
                  if (!isLoading && logs.isNotEmpty) buildPagination(),
                ],
              ),
      ),
      bottomNavigationBar: SafeArea(
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          child: Container(
            height: 70,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Color(0xFF7367F0), Color(0xFF74ABE2)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              backgroundColor: Colors.green.shade100,
              currentIndex: _currentIndex,
              selectedItemColor: Colors.purple,
              unselectedItemColor: Colors.grey,
              onTap: (index) async {
                if (index == 0) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => CheckinPage()),
                  );
                } else if (index == 2 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => EmployeeListPage()),
                  );
                } else if (index == 3 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ConfigTimePage()),
                  );
                } else {
                  setState(() => _currentIndex = index);
                }
              },
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.check_circle),
                  label: "Timekeeping",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.history),
                  label: "History",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.admin_panel_settings),
                  label: "HR",
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person),
                  label: "Settings",
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

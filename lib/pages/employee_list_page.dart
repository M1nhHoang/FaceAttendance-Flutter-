import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/pages/create_account_page.dart';
import 'package:flutter_application_1/pages/logs_page.dart';
import 'package:flutter_application_1/pages/checkin_page.dart';
import 'package:flutter_application_1/pages/config_time_page.dart';

import '../globals.dart' as globals;
import 'confirm_account_page.dart';
import 'package:http/http.dart' as http;

// Model Employee
class Employee {
  final String name;
  final String position;
  final String team;
  final String id;
  final String? loginName;
  final ImageProvider avatar;

  Employee({
    required this.name,
    required this.position,
    required this.team,
    required this.id,
    required this.avatar,
    this.loginName,
  });

  factory Employee.fromJson(Map<String, dynamic> json) {
    if (json['image_normal_base64'] != null) {
      try {
        Uint8List bytes = base64Decode(json['image_normal_base64']);
        return Employee(
          name: json['full_name'] ?? '',
          position: json['position'] ?? '',
          team: json['team'] ?? '',
          id: json['employee_id'] ?? '',
          loginName: json['login_name'],
          avatar: MemoryImage(bytes),
        );
      } catch (_) {}
    }
    return Employee(
      name: json['full_name'] ?? '',
      position: json['position'] ?? '',
      team: json['team'] ?? '',
      id: json['employee_id'] ?? '',
      loginName: json['login_name'],
      avatar: const NetworkImage("https://i.pravatar.cc/150"),
    );
  }
}

class EmployeeListPage extends StatefulWidget {
  const EmployeeListPage({super.key});

  @override
  State<EmployeeListPage> createState() => _EmployeeListPageState();
}

class _EmployeeListPageState extends State<EmployeeListPage> {
  List<Employee> employees = [];
  String? filterTeam;
  bool isLoading = false;
  String? errorText;
  String? successText;
  int _currentIndex = 2;

  int currentPage = 1;
  int limit = 10;
  int totalPages = 1;

  @override
  void initState() {
    super.initState();
    fetchEmployees(page: currentPage);
  }

  Future<void> fetchEmployees({int page = 1}) async {
    setState(() => isLoading = true);
    try {
      final url =
          "${globals.API_BASE_URL}/users_info?page=$currentPage&limit=$limit";
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);
        if (jsonData['status'] == 'success') {
          final List users = jsonData['users'];
          final totalPagesFromServer = jsonData['total_pages'] ?? 1;

          setState(() {
            employees = users.map((u) => Employee.fromJson(u)).toList();
            totalPages = totalPagesFromServer;
            currentPage = page;
            isLoading = false;
          });
        } else {
          setState(() {
            employees = [];
            isLoading = false;
          });
        }
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      print("fetchEmployees error: $e");
      setState(() => isLoading = false);
    }
  }

  // Pagination giống LogsPage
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
                    fetchEmployees(page: currentPage);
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
                fetchEmployees(page: currentPage);
              }
            : null,
      ),
    );

    if (totalPages <= 7) {
      for (int i = 1; i <= totalPages; i++) addPageButton(i);
    } else {
      addPageButton(1);
      int start = currentPage - 1;
      int end = currentPage + 1;
      if (start <= 2) start = 2;
      if (end >= totalPages - 1) end = totalPages - 1;

      if (start > 2) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );
      }

      for (int i = start; i <= end; i++) addPageButton(i);

      if (end < totalPages - 1) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text("...", style: TextStyle(fontSize: 14)),
          ),
        );
      }

      addPageButton(totalPages);
    }

    // Next button
    pages.add(
      IconButton(
        icon: const Icon(Icons.arrow_forward_ios, size: 16),
        onPressed: currentPage < totalPages
            ? () {
                setState(() => currentPage++);
                fetchEmployees(page: currentPage);
              }
            : null,
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: pages),
    );
  }

  // Hàm xóa user
  Future<void> _deleteUser(String username) async {
    setState(() {
      isLoading = true;
      errorText = null;
      successText = null;
    });

    try {
      var response = await http.delete(
        Uri.parse('${globals.API_BASE_URL}/delete_user?username=$username'),
        headers: {'Content-Type': 'application/json'},
      );

      var data = json.decode(response.body);

      if (data['success'] == true) {
        if (!mounted) return;
        setState(() {
          employees.removeWhere((e) => e.loginName == username);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "User deleted successfully",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            behavior: SnackBarBehavior.fixed,
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        setState(() {
          errorText = data['message'] ?? 'Delete failed';
        });
      }
    } catch (e) {
      setState(() {
        errorText = 'Server error: $e';
      });
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, List<Employee>> grouped = {};
    for (var emp in employees) {
      if (filterTeam == null || emp.team == filterTeam) {
        grouped.putIfAbsent(emp.team, () => []).add(emp);
      }
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: true,
        title: const Text(
          "Employee List",
          style: TextStyle(
            fontSize: 18,
            color: Colors.purple,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Dropdown filter theo team
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.group),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    hint: const Text("All teams"),
                    value: filterTeam,
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text("All teams"),
                      ),
                      ...employees
                          .map((e) => e.team)
                          .toSet()
                          .map(
                            (team) => DropdownMenuItem(
                              value: team,
                              child: Text(team),
                            ),
                          ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        filterTeam = val;
                      });
                    },
                  ),
                ),

                Expanded(
                  child: ListView(
                    children: grouped.entries.map((entry) {
                      final teamName = entry.key;
                      final teamMembers = entry.value;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 16,
                            ),
                            child: Text(
                              teamName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          ...teamMembers.asMap().entries.map((e) {
                            final index = e.key;
                            final emp = e.value;
                            return Dismissible(
                              key: ValueKey('${emp.id}_${emp.team}_$index'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                color: Colors.red,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: const Icon(
                                  Icons.delete,
                                  color: Colors.white,
                                ),
                              ),
                              onDismissed: (_) {
                                setState(() {
                                  employees.remove(emp);
                                });
                              },
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundImage: emp.avatar,
                                ),
                                title: Text(emp.name),
                                subtitle: Text(
                                  "${emp.position}\nID: ${emp.id}",
                                ),
                                isThreeLine: true,
                                trailing: PopupMenuButton<String>(
                                  onSelected: (value) async {
                                    if (value == "edit") {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              ConfirmAccountPage(
                                                emp.loginName ?? "",
                                              ),
                                        ),
                                      );
                                    } else if (value == "delete") {
                                      _deleteUser(emp.loginName ?? "");
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: "edit",
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit, color: Colors.blue),
                                          SizedBox(width: 8),
                                          Text("Edit"),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: "delete",
                                      child: Row(
                                        children: [
                                          Icon(Icons.delete, color: Colors.red),
                                          SizedBox(width: 8),
                                          Text("Delete"),
                                        ],
                                      ),
                                    ),
                                  ],
                                  child: const Icon(Icons.more_vert),
                                ),
                              ),
                            );
                          }),
                        ],
                      );
                    }).toList(),
                  ),
                ),

                // Pagination
                if (totalPages > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: buildPagination(),
                  ),
              ],
            ),
      // ...existing code...
      floatingActionButton: Align(
        alignment: Alignment.bottomRight, // căn về góc trái dưới
        child: Padding(
          padding: const EdgeInsets.only(
            right: 40,
            bottom: 0,
          ), // chỉnh khoảng cách
          child: FloatingActionButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => CreateAccountPage()),
              );
            },
            backgroundColor: Colors.blueAccent,
            foregroundColor: Colors.white,
            shape: const CircleBorder(),
            child: const Icon(Icons.add, size: 28),
          ),
        ),
      ),
      // ...existing code...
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
                } else if (index == 1 &&
                    (globals.gUserLogin == "hradmin" ||
                        globals.gUserLogin == "hradmin1")) {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => LogsPage()),
                  );
                } else if (index == 3) {
                  // Settings - go to ConfigTimePage
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ConfigTimePage()),
                  );
                } else {
                  setState(() {
                    _currentIndex = index;
                  });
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
                  icon: Icon(Icons.settings),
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

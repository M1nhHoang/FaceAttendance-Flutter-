import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../globals.dart' as globals;

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  bool isLoading = false;
  String errorMessage = '';
  List<dynamic> users = [];

  @override
  void initState() {
    super.initState();
    fetchUsers();
  }

  Future<void> fetchUsers() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    final String url = "${globals.API_BASE_URL}/users";

    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);

        setState(() {
          users = jsonData['users'] ?? [];
          isLoading = false;
        });
      } else {
        setState(() {
          errorMessage = '❌ Server trả về lỗi: ${response.statusCode}';
          isLoading = false;
        });
      }
    } on TimeoutException {
      setState(() {
        errorMessage = '⚠️ Kết nối quá thời gian.';
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        errorMessage = '❌ Lỗi: $e';
        isLoading = false;
      });
    }
  }

  Uint8List? decodeBase64Image(String? base64String) {
    if (base64String == null || base64String.isEmpty) return null;
    try {
      return base64Decode(base64String);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Danh sách người dùng'),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : errorMessage.isNotEmpty
              ? Center(child: Text(errorMessage))
              : ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final user = users[index];
                    final String name = user['name'] ?? '';
                    final String createdAt = user['created_at'] ?? '';

                    final Uint8List? imgNormalBytes =
                        decodeBase64Image(user['image_normal']);
                    final Uint8List? imgMaskBytes =
                        decodeBase64Image(user['image_mask']);

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          vertical: 6, horizontal: 10),
                      child: ListTile(
                        leading: imgNormalBytes != null
                            ? Image.memory(
                                imgNormalBytes,
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                              )
                            : const Icon(Icons.person),
                        title: Text(name),
                        subtitle: Text("Ngày tạo: $createdAt"),
                        trailing: imgMaskBytes != null
                            ? Image.memory(
                                imgMaskBytes,
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                              )
                            : const Icon(Icons.face_retouching_off),
                      ),
                    );
                  },
                ),
    );
  }
}

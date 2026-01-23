import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../globals.dart' as globals;
import 'confirm_account_page.dart';
import 'employee_list_page.dart';

class AddUserPage extends StatefulWidget {
  final String name; // 👈 tham số nhận từ CreateAccountPage
  const AddUserPage(this.name, {super.key});

  @override
  State<AddUserPage> createState() => _AddUserPageState();
}

class _AddUserPageState extends State<AddUserPage> {
  CameraController? _controller;
  String? _enteredName;
  String _status = '';
  late final String _urlAddUser;
  final TextEditingController _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _urlAddUser = "${globals.API_BASE_URL}/add_user";
    _enteredName = widget.name;
    _nameController.text = widget.name;
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _controller = CameraController(frontCamera, ResolutionPreset.medium);

      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (e) {
      setState(() => _status = "❌ Lỗi khởi tạo camera: $e");
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _captureAndSend() async {
    if (_enteredName == null || _enteredName!.isEmpty) {
      setState(() => _status = '❌ Vui lòng nhập tên');
      return;
    }
    if (!(_controller?.value.isInitialized ?? false)) {
      setState(() => _status = "❌ Camera chưa sẵn sàng");
      return;
    }

    try {
      final picture = await _controller!.takePicture();

      final request = http.MultipartRequest('POST', Uri.parse(_urlAddUser));
      request.fields['name'] = _enteredName!;
      request.files.add(
        await http.MultipartFile.fromPath('image', picture.path),
      );
      setState(() => _status = "⏳ Sending request ...");

      final response = await request.send();
      var responseBody = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ConfirmAccountPage(_enteredName ?? ''),
            ),
          );
        }
      } else {
        setState(
          () => _status =
              "❌ Không thành công: ${response.statusCode}\n$responseBody",
        );
      }
    } catch (e) {
      setState(() => _status = "❌ Lỗi: $e");
    }
  }

  Future<void> _pickFromGallery() async {
    if (_enteredName == null || _enteredName!.isEmpty) {
      setState(() => _status = '❌ Vui lòng nhập tên');
      return;
    }

    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      try {
        final request = http.MultipartRequest('POST', Uri.parse(_urlAddUser));
        request.fields['name'] = _enteredName!;
        request.files.add(
          await http.MultipartFile.fromPath('image', picked.path),
        );

        final response = await request.send();
        var responseBody = await response.stream.bytesToString();
        if (response.statusCode == 200) {
          setState(() => _status = "✅ Đã thêm từ gallery");
          if (mounted) Navigator.pop(context, true);
        } else {
          setState(
            () => _status = "❌ Thất bại: ${response.statusCode}\n$responseBody",
          );
        }
      } catch (e) {
        setState(() => _status = "❌ Lỗi: $e");
      }
    }
  }

  void _cancel() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const EmployeeListPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _controller == null || !_controller!.value.isInitialized
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            Flexible(
                              flex: 7,
                              child: CameraPreview(_controller!),
                            ),
                            Flexible(
                              flex: 4,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    TextField(
                                      controller: _nameController,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'User name',
                                        labelStyle: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                        ),
                                        enabledBorder: UnderlineInputBorder(
                                          borderSide: BorderSide(
                                            color: Colors.white,
                                          ),
                                        ),
                                        focusedBorder: UnderlineInputBorder(
                                          borderSide: BorderSide(
                                            color: Colors.blueAccent,
                                            width: 2,
                                          ),
                                        ),
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                      ),
                                      onChanged: (value) =>
                                          _enteredName = value,
                                    ),
                                    const SizedBox(height: 40),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        // Cancel button
                                        GestureDetector(
                                          onTap: _cancel,
                                          child: const CircleAvatar(
                                            radius: 28,
                                            backgroundColor: Colors.black54,
                                            child: Text(
                                              "Cancel",
                                              style: TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Capture button
                                        GestureDetector(
                                          onTap: _captureAndSend,
                                          child: Container(
                                            width: 60,
                                            height: 60,
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Colors.white,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black26,
                                                    blurRadius: 6,
                                                    offset: Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.blueAccent,
                                                    width: 3,
                                                  ),
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Gallery button
                                        GestureDetector(
                                          onTap: _pickFromGallery,
                                          child: const CircleAvatar(
                                            radius: 28,
                                            backgroundColor: Colors.black54,
                                            child: Icon(
                                              Icons.refresh,
                                              color: Colors.white,
                                              size: 26,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _status,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api/api.dart';

/// Enrol one person's face. HR or admin.
///
/// Takes the [Employee] rather than a name, because enrolment is keyed on the
/// database id -- v1 posted a display name and the server matched it against a
/// pickle keyed by that name, which is how two people called Lân ended up sharing
/// one identity.
///
/// The frame must contain exactly one face. Zero and two are both refused: with
/// two, guessing which to store is how the wrong person becomes recognised as this
/// one. Re-enrolling REPLACES the stored vector; in v1 it appended another and the
/// index averaged them, so every accidental repeat quietly degraded recognition.
class AddUserPage extends StatefulWidget {
  final Employee employee;

  const AddUserPage(this.employee, {super.key});

  @override
  State<AddUserPage> createState() => _AddUserPageState();
}

class _AddUserPageState extends State<AddUserPage> {
  CameraController? _controller;
  String _status = '';
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      _controller = CameraController(frontCamera, ResolutionPreset.medium);
      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _status = '❌ Lỗi khởi tạo camera: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _enrol(String filePath) async {
    setState(() {
      _isSending = true;
      _status = '⏳ Đang đăng ký ...';
    });

    try {
      final result = await Api.employees.enrolFace(
        widget.employee.id,
        filePath: filePath,
      );

      if (!mounted) return;
      setState(() {
        _isSending = false;
        // A missing masked variant is not a failure: the server synthesises one
        // from the same frame and enrols the plain face alone when it cannot.
        _status = result.maskedEnrolled
            ? '✅ Đã đăng ký (thường + khẩu trang)'
            : '✅ Đã đăng ký khuôn mặt thường';
      });

      await Future.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        // 422 is the useful one: no face, or more than one in the frame.
        _status = error.isUnprocessable
            ? '❌ ${error.message}. Chỉ để một người trong khung hình.'
            : '❌ ${error.message}';
      });
    }
  }

  Future<void> _captureAndSend() async {
    if (!(_controller?.value.isInitialized ?? false)) {
      setState(() => _status = '❌ Camera chưa sẵn sàng');
      return;
    }
    if (_isSending) return;

    try {
      final picture = await _controller!.takePicture();
      await _enrol(picture.path);
    } catch (e) {
      if (mounted) setState(() => _status = '❌ Lỗi: $e');
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isSending) return;
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null) await _enrol(picked.path);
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
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            Flexible(flex: 7, child: CameraPreview(_controller!)),
                            Flexible(
                              flex: 4,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    // The target is fixed, so it is shown rather
                                    // than typed: an editable name here was how v1
                                    // enrolled a face against the wrong person.
                                    Text(
                                      widget.employee.displayName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Mã: ${widget.employee.employeeCode}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 30),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        GestureDetector(
                                          onTap: () => Navigator.pop(context),
                                          child: const CircleAvatar(
                                            radius: 28,
                                            backgroundColor: Colors.black54,
                                            child: Text(
                                              'Huỷ',
                                              style: TextStyle(color: Colors.white),
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: _captureAndSend,
                                          child: Container(
                                            width: 60,
                                            height: 60,
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.white,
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
                                        GestureDetector(
                                          onTap: _pickFromGallery,
                                          child: const CircleAvatar(
                                            radius: 28,
                                            backgroundColor: Colors.black54,
                                            child: Icon(
                                              Icons.photo_library,
                                              color: Colors.white,
                                              size: 24,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _status,
                                      textAlign: TextAlign.center,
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

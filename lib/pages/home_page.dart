import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';
import '../api/api.dart';
import 'station_setup_page.dart';

final FlutterTts flutterTts = FlutterTts();

List<CameraDescription>? cameras;

final RouteObserver<ModalRoute> routeObserver = RouteObserver<ModalRoute>();

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage>
    with WidgetsBindingObserver, RouteAware, WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _isCameraDisposed = true;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  bool _isSending = false;
  XFile? _lastImage;
  String _lastResult = "";
  bool _isCameraStreamActive = false;
  int _frameSkipCounter = 0;
  bool _showOverlay = false;
  bool _hasFaceDetected = false;
  static const int _frameSkipLimit = 3;
  Timer? _locationTimer;
  // ignore: constant_identifier_names
  static const int _time_tick = 1000;
  DateTime _lastDetectionTime = DateTime.now().subtract(
    const Duration(milliseconds: _time_tick),
  );

  Position? _initialPosition;
  String? _initialAddress;
  List<Face> _facesDetected = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLocationOnce();
    _requestPermissions().then((_) => _initializeCamera());

    _locationTimer = Timer.periodic(const Duration(minutes: 60), (timer) {
      _initLocationOnce();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);

    // Dừng stream trước khi dispose controller
    _stopCameraStream();
    _cameraController?.dispose();
    _cameraController = null;
    _isCameraDisposed = true;

    _faceDetector.close();
    _locationTimer?.cancel();
    flutterTts.stop();
    super.dispose();
  }

  // Lifecycle: tạm dừng/resume camera khi app background/foreground
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    try {
      if (state == AppLifecycleState.inactive ||
          state == AppLifecycleState.paused) {
        // ứng dụng đi vào background -> dừng stream/preview an toàn
        _stopCameraStream();
        try {
          _cameraController?.pausePreview();
        } catch (_) {}
      } else if (state == AppLifecycleState.resumed) {
        // trở lại foreground -> resume nếu controller tồn tại
        try {
          _cameraController?.resumePreview();
        } catch (_) {}
        if (!_isCameraStreamActive) {
          _startCameraStream();
        }
      }
    } catch (e) {
      if (kDebugMode) print("Lifecycle camera error: $e");
    }
  }

  Future<void> _requestPermissions() async {
    var cameraStatus = await Permission.camera.request();
    var locationStatus = await Permission.locationWhenInUse.request();
    var storageStatus = await Permission.storage.request();
    if (kDebugMode) {
      print("Camera permission: $cameraStatus");
      print("Location permission: $locationStatus");
      print("Storage permission: $storageStatus");
    }
  }

  Future<void> _initializeCamera() async {
    if (await Permission.camera.status.isDenied) {
      if (!mounted) return;
      setState(() {});
      return;
    }

    try {
      cameras = await availableCameras();

      if (cameras?.isEmpty ?? true) {
        if (!mounted) return;
        setState(() {});
        return;
      }

      final camera = cameras!.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras!.first,
      );

      // Nếu đã có controller cũ, dispose trước
      if (_cameraController != null) {
        try {
          await _cameraController!.dispose();
        } catch (_) {}
        _cameraController = null;
      }

      _cameraController = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );

      await _cameraController!.initialize();
      _isCameraDisposed = false;

      if (!mounted) return;
      setState(() {});

      _startCameraStream();
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) {
        print("CameraException initializing camera: ${e.description}");
      }
      _isCameraDisposed = true;
    } catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) {
        print("Error initializing camera: $e");
      }
      _isCameraDisposed = true;
    }
  }

  void _startCameraStream() {
    if (!mounted) return;
    if (_cameraController == null) return;
    if (!_cameraController!.value.isInitialized) {
      if (kDebugMode) print("Cannot start stream: Camera not initialized");
      return;
    }
    if (_isCameraStreamActive) {
      if (kDebugMode) print("Cannot start stream: Stream already active");
      return;
    }

    try {
      _cameraController!.startImageStream(_processCameraImage);
      _isCameraStreamActive = true;

      if (mounted) {
        setState(() {});
      }

      if (kDebugMode) print("Camera stream started");
    } catch (e) {
      _isCameraStreamActive = false;
      if (mounted) {
        setState(() {});
      }
      if (kDebugMode) print("Error starting stream: $e");
    }
  }

  void _stopCameraStream() {
    if (_cameraController == null) return;

    try {
      if (_cameraController!.value.isStreamingImages) {
        // stopImageStream có thể ném nếu controller đã dispose, nên try/catch
        _cameraController!.stopImageStream();
      }
    } catch (e) {
      if (kDebugMode) print("Error stopping stream: $e");
    } finally {
      _isCameraStreamActive = false;
      if (kDebugMode) print("Camera stream stopped");
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    // Guard: nếu stream đã tắt thì return
    if (!_isCameraStreamActive) return;
    if (_isSending) return;

    // Skip frames để giảm tải
    _frameSkipCounter++;
    if (_frameSkipCounter < _frameSkipLimit) {
      return;
    }
    _frameSkipCounter = 0;

    final now = DateTime.now();
    if (now.difference(_lastDetectionTime) <
        const Duration(milliseconds: _time_tick)) {
      return;
    }
    _lastDetectionTime = now;

    try {
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      final Size imageSize = Size(
        image.width.toDouble(),
        image.height.toDouble(),
      );

      final camera = _cameraController!.description;
      final sensorOrientation = camera.sensorOrientation;
      final imageRotation =
          InputImageRotationValue.fromRawValue(sensorOrientation) ??
          InputImageRotation.rotation0deg;

      final inputImageFormat =
          InputImageFormatValue.fromRawValue(image.format.raw) ??
          InputImageFormat.nv21;

      final imageMetadata = InputImageMetadata(
        size: imageSize,
        rotation: imageRotation,
        format: inputImageFormat,
        bytesPerRow: image.planes.isNotEmpty
            ? image.planes.first.bytesPerRow
            : image.width,
      );

      final inputImage = InputImage.fromBytes(
        bytes: bytes,
        metadata: imageMetadata,
      );

      final faces = await _faceDetector.processImage(inputImage);

      if (faces.isEmpty) {
        if (!mounted) return;
        setState(() {
          _hasFaceDetected = false;
          _facesDetected = [];
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _facesDetected = faces;
        _hasFaceDetected = true;
      });

      // Đánh dấu đang gửi trước khi chụp ảnh
      _isSending = true;
      await _takePictureAndSend();
    } catch (e, st) {
      if (kDebugMode) {
        print("Error in _processCameraImage: $e\n$st");
      }
      if (!mounted) return;
      setState(() {
        _hasFaceDetected = false;
      });
    } finally {
      _isSending = false;
    }
  }

  Future<void> _initLocationOnce() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw Exception("Người dùng không cấp quyền vị trí.");
        }
      }

      Future<Position> _getPositionWithRetry({int retries = 3}) async {
        for (int i = 0; i < retries; i++) {
          try {
            Position? pos = await Geolocator.getLastKnownPosition();
            if (pos != null) return pos;

            pos = await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.low,
              timeLimit: const Duration(seconds: 5),
            );
            return pos;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 500));
        }
        throw Exception("Không lấy được vị trí sau $retries lần thử.");
      }

      Position position = await _getPositionWithRetry();

      if (!mounted) return;
      setState(() {
        _initialPosition = position;
      });

      // Reverse geocoding không block UI
      Future<void> _fetchAddress(Position pos) async {
        try {
          List<Placemark> placemarks = await placemarkFromCoordinates(
            pos.latitude,
            pos.longitude,
          );
          String address = "Không xác định";
          if (placemarks.isNotEmpty) {
            final place = placemarks.first;
            address = [
              place.street,
              place.subLocality,
              place.locality,
              place.administrativeArea,
              place.country,
            ].where((e) => e != null && e.isNotEmpty).join(', ');
          }
          if (!mounted) return;
          setState(() {
            _initialAddress = address;
          });
          if (kDebugMode) print("📍 Vị trí: $address");
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _initialAddress = "Không xác định";
          });
        }
      }

      _fetchAddress(position);
    } catch (e) {
      if (kDebugMode) print("❌ Không lấy được vị trí: $e");
      if (!mounted) return;
      setState(() {
        _initialPosition = null;
        _initialAddress = "Không xác định";
      });
    }
  }

  /// Submit one kiosk frame. Every recognised face in it becomes a check.
  ///
  /// Authenticated by the station key and the device code, not by a login: there
  /// is no station account, and the database rejects a station check that names no
  /// registered device. v1 sent a hardcoded `user_id="BaoLan"` and no key at all.
  ///
  /// The result is read per face, because each was written in its own
  /// transaction: one person can be recorded, the next ignored for standing too
  /// far away, and a third fail, all in the same frame.
  Future<void> _takePictureAndSend() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      if (!mounted) return;
      setState(() {});
      return;
    }

    try {
      final file = await _cameraController!.takePicture();

      // Attached when known, omitted when not: the schema takes both coordinates
      // or neither, and a kiosk indoors often has no fix at all. v1 refused to
      // send without one, which stopped the door working.
      if (_initialPosition == null) {
        await _initLocationOnce();
      }

      final result = await Api.attendance.stationCheck(
        filePath: file.path,
        latitude: _initialPosition?.latitude,
        longitude: _initialPosition?.longitude,
      );

      if (!mounted) return;

      if (result.sawNobody) {
        // An idle camera pointed at an empty doorway produces this continuously.
        return;
      }

      final recorded = result.checkedIn;
      final repeats = result.alreadyChecked;

      if (recorded.isEmpty && repeats.isEmpty) {
        // Faces were seen but nobody was recognised, or they were too small to
        // count. Not worth an overlay: the next frame is a second away.
        if (kDebugMode) {
          print("station frame: ${result.faces.length} face(s), none recorded");
        }
        return;
      }

      final time = DateFormat('HH:mm:ss').format(DateTime.now());
      final lines = <String>[];

      for (final face in recorded) {
        final confidence = face.confidence == null
            ? ''
            : ' (${(face.confidence! * 100).toStringAsFixed(0)}%)';
        lines.add('✔️ ${face.fullName ?? 'Nhân viên'}$confidence');
        await _sayHello(face.fullName ?? 'bạn');
        if (!mounted) return;
      }
      for (final face in repeats) {
        lines.add('ℹ️ ${face.fullName ?? 'Nhân viên'}: vừa chấm công');
      }

      lines.add('⏱ $time');
      if (_initialAddress != null) lines.add('📍 $_initialAddress');
      // Which unit the server accepted the frame as. Worth showing on a kiosk:
      // it is the only way to see, at the door, which devices row this is.
      if (result.device != null) lines.add('🖥 ${result.device}');

      if (!mounted) return;
      setState(() {
        _lastImage = file;
        _lastResult = lines.join('\n');
        _showOverlay = true;
      });

      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _showOverlay = false);
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      // 401 invalid key, 403 unknown or disabled device, 503 station access not
      // configured on this server. All three are provisioning problems, not
      // something the person at the camera can fix by standing closer.
      final provisioning = error.statusCode == 401 ||
          error.isForbidden ||
          error.isStationDisabled;
      setState(() {
        _lastResult = provisioning
            ? '⚙️ Thiết bị chưa được cấp quyền: ${error.message}'
            : error.message;
        _showOverlay = true;
      });
      if (kDebugMode) print("station check failed: $error");
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("PlatformException: ${e.message}");
    } catch (e) {
      if (!mounted) return;
      setState(() {});
      if (kDebugMode) print("Error sending image: $e");
    }
  }

  // Future<void> _takePictureAndSend() async {
  //   if (_cameraController == null || !_cameraController!.value.isInitialized) {
  //     if (!mounted) return;
  //     setState(() {});
  //     return;
  //   }

  //   try {
  //     // chụp ảnh (takePicture có thể ném)
  //     final file = await _cameraController!.takePicture();

  //     // Nếu chưa có vị trí, thử lấy lại (đợi kết quả)
  //     if (_initialPosition == null) {
  //       await _initLocationOnce();
  //       if (_initialPosition == null) {
  //         if (!mounted) return;
  //         setState(() {});
  //         return;
  //       }
  //     }

  //     final sendTime = DateTime.now();

  //     final request = http.MultipartRequest('POST', Uri.parse(_serverUrl));
  //     request.fields['user_id'] = "BaoLan";
  //     request.fields['lat'] = _initialPosition!.latitude.toString();
  //     request.fields['lng'] = _initialPosition!.longitude.toString();
  //     request.fields['send_time'] = sendTime.toIso8601String();
  //     request.fields['location'] = _initialAddress ?? 'Không xác định';
  //     request.files.add(await http.MultipartFile.fromPath('image', file.path));

  //     final streamedResponse = await request.send();
  //     final respStr = await streamedResponse.stream.bytesToString();

  //     if (streamedResponse.statusCode == 200) {
  //       final data = jsonDecode(respStr);
  //       final results = data['results'];
  //       final serverReceiveTimeStr = data['receive_time'];
  //       final serverReceiveTime = serverReceiveTimeStr != null
  //           ? DateTime.tryParse(serverReceiveTimeStr)
  //           : null;
  //       final location = _initialAddress ?? 'Không xác định';
  //       String info = "";

  //       if (results != null && results.isNotEmpty) {
  //         String newPersonName = "";

  //         for (var result in results) {
  //           final name = result['name'];
  //           final confidenceRaw = result['match_confidence'];
  //           final double? confidence = (confidenceRaw is num)
  //               ? confidenceRaw.toDouble()
  //               : double.tryParse("$confidenceRaw");

  //           info += "👤 Name: $name\n✅ Accuracy: ${confidence ?? '-'}%\n";
  //           newPersonName = name;
  //           if (newPersonName != "Unknown") {
  //             await _sayHello(newPersonName);
  //             if (!mounted) return;
  //             setState(() {});
  //           }
  //         }

  //         final DateFormat timeFormat = DateFormat('HH:mm:ss');
  //         info +=
  //             "⏱ Check in: ${serverReceiveTime != null ? timeFormat.format(serverReceiveTime.toLocal()) : 'Không có'}";
  //         info += "\n📍 Position: $location";

  //         if (!mounted) return;
  //         setState(() {
  //           _lastImage = file;
  //           _lastResult = info;
  //           _showOverlay = true;
  //         });

  //         // Ẩn overlay sau 2 giây
  //         Future.delayed(const Duration(seconds: 2), () {
  //           if (mounted) {
  //             setState(() {
  //               _showOverlay = false;
  //             });
  //           }
  //         });

  //         if (kDebugMode) {
  //           print("Recognition successful: $info");
  //         }
  //       } else {
  //         if (!mounted) return;
  //         setState(() {});
  //         if (kDebugMode) {
  //           print("No face recognized by server");
  //         }
  //       }
  //     } else {
  //       if (!mounted) return;
  //       setState(() {});
  //       if (kDebugMode) {
  //         print("Server error: ${streamedResponse.statusCode}");
  //       }
  //     }
  //   } on PlatformException catch (e) {
  //     if (!mounted) return;
  //     setState(() {});
  //     if (kDebugMode) print("PlatformException: ${e.message}");
  //   } catch (e) {
  //     if (!mounted) return;
  //     setState(() {});
  //     if (kDebugMode) print("Error sending image: $e");
  //   }
  // }

  Future<void> _sayHello(String name) async {
    await flutterTts.setLanguage("vi-VN");
    await flutterTts.setPitch(1);
    await flutterTts.setSpeechRate(0.5);
    await flutterTts.speak("Chào $name");
  }

  Widget _buildOverlayWidget() {
    return Positioned(
      bottom: 5,
      left: 10,
      right: 10,
      child: AnimatedOpacity(
        opacity: _showOverlay ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 300),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.black38),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.green, width: 2),
                ),
                child: ClipOval(
                  child: _lastImage != null
                      ? Image.file(
                          File(_lastImage!.path),
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                        )
                      : const Icon(Icons.person, size: 40, color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _lastResult,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessPopup() {
    return Positioned(
      bottom: 170,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          width: 86,
          height: 82,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.grey[300],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue,
                ),
                padding: const EdgeInsets.all(12),
                child: const Icon(Icons.check, color: Colors.white, size: 20),
              ),
              const Text(
                "Hoàn thành",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Build UI
  @override
  Widget build(BuildContext context) {
    // Without both station credentials every frame would be refused with a 401 or
    // a 403, once a second, silently. Say so instead of running the camera.
    if (!StationConfig.instance.isProvisioned) {
      return Scaffold(
        backgroundColor: Colors.blueGrey[800],
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.point_of_sale, size: 64, color: Colors.white54),
                const SizedBox(height: 16),
                const Text(
                  'Thiết bị chưa được cấu hình làm máy chấm công.\n'
                  'Cần station key và mã thiết bị đã đăng ký.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StationSetupPage()),
                    );
                    if (mounted) setState(() {});
                  },
                  child: const Text('Cấu hình'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.blueGrey[800],
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Camera preview toàn màn hình: bọc AspectRatio để giữ tỉ lệ đúng
            Builder(
              builder: (context) {
                if (!mounted ||
                    _isCameraDisposed ||
                    _cameraController == null ||
                    !_cameraController!.value.isInitialized) {
                  return const Center(child: Text("Check camera"));
                }
                final controller = _cameraController!;
                final previewSize = controller.value.previewSize;
                final aspectRatio =
                    (previewSize?.height ?? 16) /
                    (previewSize?.width ?? 9); // đổi để hiển thị đầy đủ
                return Visibility(
                  visible: _cameraController != null && !_isCameraDisposed,
                  child: AspectRatio(
                    aspectRatio: aspectRatio,
                    child: CameraPreview(controller),
                  ),
                );
              },
            ),

            // Overlay khung nhận diện khuôn mặt
            if (_hasFaceDetected &&
                _facesDetected.isNotEmpty &&
                _cameraController != null &&
                _cameraController!.value.isInitialized)
              FaceBoundingBox(
                faces: _facesDetected,
                cameraController: _cameraController!,
                isFrontCamera:
                    _cameraController!.description.lensDirection ==
                    CameraLensDirection.front,
              ),

            // Nút dọc bên phải
            // Positioned(
            //   top: 100,
            //   right: 8,
            //   child: AnimatedOpacity(
            //     duration: const Duration(milliseconds: 300),
            //     opacity: _hasFaceDetected ? 0.6 : 0.0,
            //     child: IgnorePointer(
            //       ignoring: !_hasFaceDetected,
            //       child: Container(
            //         padding: const EdgeInsets.symmetric(vertical: 6),
            //         decoration: BoxDecoration(
            //           color: Colors.black38,
            //           borderRadius: BorderRadius.circular(8),
            //         ),
            //         child: Column(
            //           mainAxisSize: MainAxisSize.min,
            //           children: [
            //             IconButton(
            //               onPressed: _handleAddUnknown,
            //               icon: Icon(
            //                 Icons.person,
            //                 size: 26,
            //                 color: Colors.greenAccent,
            //               ),
            //               splashRadius: 24,
            //             ),
            //             IconButton(
            //               onPressed: () async {
            //                 _stopCameraStream();
            //                 await Navigator.push(
            //                   context,
            //                   MaterialPageRoute(
            //                     builder: (context) => const CheckinPage(),
            //                   ),
            //                 );
            //                 // resume
            //                 if (mounted) _startCameraStream();
            //               },
            //               icon: Icon(
            //                 Icons.login,
            //                 size: 26,
            //                 color: Colors.green,
            //               ),
            //               splashRadius: 24,
            //             ),
            //             IconButton(
            //               onPressed: () async {
            //                 _stopCameraStream();
            //                 await Navigator.push(
            //                   context,
            //                   MaterialPageRoute(
            //                     builder: (context) => LogsPage(),
            //                   ),
            //                 );
            //                 if (mounted) _startCameraStream();
            //               },
            //               icon: Icon(Icons.logout, size: 26, color: Colors.red),
            //               splashRadius: 24,
            //             ),
            //             IconButton(
            //               onPressed: () async {
            //                 _stopCameraStream();
            //                 await Navigator.push(
            //                   context,
            //                   MaterialPageRoute(
            //                     builder: (context) => const ConfigTimePage(),
            //                   ),
            //                 );
            //                 if (mounted) _startCameraStream();
            //               },
            //               icon: Icon(
            //                 Icons.settings,
            //                 size: 26,
            //                 color: Colors.blue,
            //               ),
            //               splashRadius: 24,
            //             ),
            //             IconButton(
            //               onPressed: () async {
            //                 _stopCameraStream();
            //                 await Navigator.push(
            //                   context,
            //                   MaterialPageRoute(
            //                     builder: (context) => const LogsPage(),
            //                   ),
            //                 );
            //                 if (mounted) _startCameraStream();
            //               },
            //               icon: Icon(
            //                 Icons.apps_outlined,
            //                 size: 26,
            //                 color: Colors.purple,
            //               ),
            //               splashRadius: 24,
            //             ),
            //           ],
            //         ),
            //       ),
            //     ),
            //   ),
            // ),

            // Overlay popup chỉ phủ trên camera
            if (_showOverlay && _lastResult.isNotEmpty)
              Stack(
                alignment: Alignment.center,
                children: [_buildOverlayWidget(), _buildSuccessPopup()],
              ),
          ],
        ),
      ),
    );
  }
}

class FaceBoundingBox extends StatefulWidget {
  final List<Face> faces;
  final CameraController cameraController;
  final bool isFrontCamera;

  const FaceBoundingBox({
    Key? key,
    required this.faces,
    required this.cameraController,
    this.isFrontCamera = true,
  }) : super(key: key);

  @override
  State<FaceBoundingBox> createState() => _FaceBoundingBoxState();
}

class _FaceBoundingBoxState extends State<FaceBoundingBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _glowAnimation = Tween<double>(
      begin: 0.2,
      end: 0.6,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.cameraController.value.isInitialized) return Container();

    final screenSize = MediaQuery.of(context).size;
    final previewSize = widget.cameraController.value.previewSize;
    if (previewSize == null) return Container();

    double scaleX = screenSize.width / previewSize.height;
    double scaleY = screenSize.height / previewSize.width;

    return AnimatedBuilder(
      animation: _glowAnimation,
      builder: (context, child) {
        return CustomPaint(
          painter: _FacePainter(
            faces: widget.faces,
            scaleX: scaleX,
            scaleY: scaleY,
            isFrontCamera: widget.isFrontCamera,
            screenWidth: screenSize.width,
            screenHeight: screenSize.height,
            previewWidth: previewSize.width,
            previewHeight: previewSize.height,
            glowOpacity: _glowAnimation.value,
          ),
        );
      },
    );
  }
}

class _FacePainter extends CustomPainter {
  final List<Face> faces;
  final double scaleX;
  final double scaleY;
  final bool isFrontCamera;
  final double screenWidth;
  final double screenHeight;
  final double previewWidth;
  final double previewHeight;
  final double glowOpacity;

  _FacePainter({
    required this.faces,
    required this.scaleX,
    required this.scaleY,
    this.isFrontCamera = true,
    required this.screenWidth,
    required this.screenHeight,
    required this.previewWidth,
    required this.previewHeight,
    this.glowOpacity = 0.3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final glowPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Color(0xFF7367F0).withOpacity(glowOpacity),
          Color(0xFF74ABE2).withOpacity(glowOpacity),
        ],
      ).createShader(Rect.fromLTWH(0, 0, screenWidth, screenHeight))
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const cornerLength = 20.0;
    const cornerCurve = 6.0;

    final previewRatio = previewWidth / previewHeight;
    final screenRatio = screenWidth / screenHeight;
    double yOffset = 0;
    if (screenRatio > previewRatio) {
      final fittedHeight = screenWidth / previewRatio;
      yOffset = (screenHeight - fittedHeight) / 2;
    }
    final double fixedYOffset = -52;

    for (var face in faces) {
      double left = face.boundingBox.left * scaleX + 10;
      double top = face.boundingBox.top * scaleY + yOffset + fixedYOffset;
      double right = face.boundingBox.right * scaleX + 10;
      double bottom = face.boundingBox.bottom * scaleY + yOffset + fixedYOffset;

      if (isFrontCamera) {
        double tmpLeft = left;
        left = screenWidth - right;
        right = screenWidth - tmpLeft;
      }

      void drawCorner(Offset start, Offset mid, Offset end) {
        final path = Path();
        path.moveTo(start.dx, start.dy);
        path.quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
        canvas.drawPath(path, basePaint);
        canvas.drawPath(path, glowPaint);
      }

      // Top-left
      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top),
        Offset(left + cornerCurve, top),
      );
      drawCorner(
        Offset(left + cornerCurve, top),
        Offset(left + cornerLength, top),
        Offset(left + cornerLength, top),
      );

      drawCorner(
        Offset(left, top + cornerCurve),
        Offset(left, top + cornerLength),
        Offset(left, top + cornerLength),
      );

      // Top-right
      drawCorner(
        Offset(right - cornerCurve, top),
        Offset(right, top),
        Offset(right, top + cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, top),
        Offset(right - cornerLength, top),
        Offset(right - cornerCurve, top),
      );

      // Bottom-left
      drawCorner(
        Offset(left, bottom - cornerCurve),
        Offset(left, bottom),
        Offset(left + cornerCurve, bottom),
      );
      drawCorner(
        Offset(left + cornerCurve, bottom),
        Offset(left + cornerLength, bottom),
        Offset(left + cornerLength, bottom),
      );

      // Bottom-right
      drawCorner(
        Offset(right - cornerCurve, bottom),
        Offset(right, bottom),
        Offset(right, bottom - cornerCurve),
      );
      drawCorner(
        Offset(right - cornerLength, bottom),
        Offset(right - cornerLength, bottom),
        Offset(right - cornerCurve, bottom),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

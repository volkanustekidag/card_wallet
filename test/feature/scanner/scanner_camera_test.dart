import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_app/feature/scanner/live_scanner_page.dart';
import 'package:wallet_app/feature/scanner/scan_analyzer.dart';

import '../../helpers/harness.dart';

/// A camera that starts, streams no frames and remembers what was asked of it.
class _FakeCamera extends CameraPlatform {
  final disposed = <int>[];
  var created = 0;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
        CameraDescription(
          name: 'back',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90,
        ),
      ];

  @override
  Future<int> createCameraWithSettings(
          CameraDescription cameraDescription, MediaSettings mediaSettings) async =>
      ++created;

  @override
  Future<void> initializeCamera(int cameraId,
      {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(CameraInitializedEvent(cameraId, 1280, 720,
          ExposureMode.auto, false, FocusMode.auto, false));

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream; // never errs

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(int cameraId,
          {CameraImageStreamOptions? options}) =>
      StreamController<CameraImageData>().stream;

  @override
  Widget buildPreview(int cameraId) =>
      ColoredBox(key: ValueKey('preview-$cameraId'), color: Colors.black);

  @override
  Future<void> dispose(int cameraId) async => disposed.add(cameraId);
}

void main() {
  final h = Harness();
  late _FakeCamera camera;
  late CameraPlatform real;

  const mlKit = [
    MethodChannel('google_mlkit_barcode_scanning'),
    MethodChannel('google_mlkit_text_recognizer'),
  ];

  setUp(() async {
    await h.setUp();
    for (final c in mlKit) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(c, (_) async => null);
    }
    real = CameraPlatform.instance;
    camera = _FakeCamera();
    CameraPlatform.instance = camera;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => switch (call.method) {
        'requestPermissions' => {
            for (final p in (call.arguments as List).cast<int>()) p: 1
          },
        _ => 1, // granted
      },
    );
  });
  tearDown(() async {
    for (final c in mlKit) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(c, null);
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            null);
    CameraPlatform.instance = real;
    await h.tearDown();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  // Crashlytics, iOS 2.2.0-2.2.4: "buildPreview() was called on a disposed
  // CameraController" when the app went to the background mid-scan.
  testWidgets('sent to the background: the preview goes before the camera',
      (tester) async {
    await phoneSurface(tester);
    await pumpApp(tester, const LiveScannerPage(initialMode: ScanMode.auto));
    await settle(tester);
    expect(find.byKey(const ValueKey('preview-1')), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(camera.disposed, [1]);
    expect(find.byKey(const ValueKey('preview-1')), findsNothing);

    // Back again: a fresh camera, shown.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('preview-2')), findsOneWidget);

    // Closed while the camera was looking: reason "closed".
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
    expect(h.analytics['add_card_abandoned'],
        {'card_type': 'any', 'step': 'scan', 'reason': 'closed'});
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_2/controllers/rovex_arm_controller.dart';
import 'package:flutter_application_2/main.dart';
import 'package:flutter_application_2/models/arm_state.dart';
import 'package:flutter_application_2/screens/joystick_control_page.dart';
import 'package:flutter_application_2/services/wifi_websocket_service.dart';
import 'package:flutter_application_2/widgets/dual_axis_joystick.dart';
import 'package:flutter_application_2/widgets/robotic_arm_painter.dart';

class FakeSocketConnection implements RovexSocketConnection {
  FakeSocketConnection({this.shouldFailReady = false});

  final bool shouldFailReady;
  final StreamController<dynamic> _incoming = StreamController<dynamic>.broadcast();
  final List<String> sentPayloads = <String>[];
  bool closed = false;

  @override
  Future<void> get ready async {
    if (shouldFailReady) {
      throw StateError('Connection refused');
    }
  }

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  void sendText(String payload) {
    sentPayloads.add(payload);
  }

  @override
  Future<void> close() async {
    closed = true;
    await _incoming.close();
  }
}

void main() {
  group('RovexArmController motion, servo mapping, and Wi-Fi JSON logic', () {
    test('separates logical angles from clamped physical MG995 and SG90 servo mappings', () {
      final controller = RovexArmController();
      addTearDown(controller.dispose);

      expect(controller.baseAngle, 0.0);
      expect(controller.shoulderAngle, 0.0);
      expect(controller.elbowAngle, 0.0);
      expect(controller.wristAngle, 0.0);
      expect(controller.gripper, GripperState.open);
      expect(controller.speedInt, 50);

      // Drive targets to extremes and step at 100% speed.
      controller.setSpeed(100);
      controller.setJoystick1(1.0, 1.0); // Base +180, Shoulder +90
      controller.setJoystick2(-1.0, -1.0); // Wrist -180, Elbow -90

      for (int i = 0; i < 40; i++) {
        controller.stepMotionOnce();
      }

      expect(controller.baseAngle, 180.0);
      expect(controller.shoulderAngle, 90.0);
      expect(controller.elbowAngle, -90.0);
      expect(controller.wristAngle, -180.0);

      final physical = controller.physicalServos;
      expect(physical.baseServoDeg, 180.0);
      expect(physical.shoulderServoDeg, RovexServoSpecs.shoulder.physicalMaxDeg);
      expect(physical.elbowServoDeg, RovexServoSpecs.elbow.physicalMinDeg);
      expect(physical.wristServoDeg, 0.0);
      expect(physical.gripperServoDeg, RovexServoSpecs.gripperOpenPhysicalDeg);
    });

    test('speed slider regulates motion step rate toward targets', () {
      final slowController = RovexArmController();
      final fastController = RovexArmController();
      addTearDown(slowController.dispose);
      addTearDown(fastController.dispose);

      slowController.setSpeed(0);
      slowController.setJoystick1(1.0, 0.0);
      slowController.stepMotionOnce();
      expect(slowController.baseAngle, 0.0); // Speed 0% freezes stepping.

      slowController.setSpeed(20);
      fastController.setSpeed(100);

      slowController.setJoystick1(1.0, 0.0);
      fastController.setJoystick1(1.0, 0.0);

      slowController.stepMotionOnce();
      fastController.stepMotionOnce();

      expect(fastController.baseAngle, greaterThan(slowController.baseAngle));
    });

    test('guards outbound servo commands when disconnected and sends exact JSON payloads when connected', () async {
      late FakeSocketConnection fakeSocket;
      Uri? connectedUri;
      final controller = RovexArmController(
        socketFactory: (uri) {
          connectedUri = uri;
          fakeSocket = FakeSocketConnection();
          return fakeSocket;
        },
      );
      addTearDown(controller.dispose);

      // Disconnected: outbound servo control commands must be guarded.
      controller.setGripper(GripperState.close);
      expect(controller.lastSentPayload, isNull);

      await controller.connectWifi();
      expect(connectedUri.toString(), 'ws://192.168.4.1:81');
      expect(controller.isConnected, isTrue);

      controller.setGripper(GripperState.open);
      expect(fakeSocket.sentPayloads, isNotEmpty);
      final controlJson = jsonDecode(fakeSocket.sentPayloads.last) as Map<String, dynamic>;
      expect(controlJson, <String, dynamic>{
        'type': 'control',
        'base': 0,
        'shoulder': 0,
        'elbow': 0,
        'wrist': 0,
        'gripper': 'OPEN',
        'speed': 50,
      });

      // Trigger E-Stop: freezes motion, locks controls, sends estop JSON.
      controller.setJoystick1(0.5, 0.5);
      controller.stepMotionOnce();
      final frozenBase = controller.baseAngle;

      controller.triggerEmergencyStop();
      expect(controller.isEstopActive, isTrue);
      expect(
        jsonDecode(fakeSocket.sentPayloads.last),
        <String, dynamic>{'type': 'estop', 'active': true},
      );

      // Locked controls ignore inputs while E-Stop is active.
      final payloadCountAtEstop = fakeSocket.sentPayloads.length;
      controller.setJoystick1(-1.0, -1.0);
      controller.setJoystick2(1.0, 1.0);
      controller.toggleGripper();
      controller.setSpeed(90);
      controller.stepMotionOnce();

      expect(controller.baseAngle, frozenBase);
      expect(controller.gripper, GripperState.open);
      expect(controller.speedInt, 50);
      expect(fakeSocket.sentPayloads.length, payloadCountAtEstop);

      // Reset clears E-Stop lock, zeros all joints, sets gripper OPEN, and sends reset JSON.
      controller.resetArm();
      expect(controller.isEstopActive, isFalse);
      expect(controller.baseAngle, 0.0);
      expect(controller.shoulderAngle, 0.0);
      expect(controller.elbowAngle, 0.0);
      expect(controller.wristAngle, 0.0);
      expect(controller.gripper, GripperState.open);
      expect(
        jsonDecode(fakeSocket.sentPayloads.last),
        <String, dynamic>{'type': 'reset'},
      );
    });
  });

  group('ROVEX UI landscape layout and interaction tests', () {
    Future<void> setLandscapeViewport(WidgetTester tester, Size size) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
    }

    testWidgets('Home Page renders landscape split layout without overflow and navigates to Control Page', (tester) async {
      await setLandscapeViewport(tester, const Size(800, 400));
      final controller = RovexArmController(
        socketFactory: (_) => FakeSocketConnection(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(RovexApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('ROVEX'), findsOneWidget);
      expect(find.text('INTELLIGENT ROBOTIC CONTROL SYSTEM'), findsOneWidget);
      expect(find.text('ARTICULATED\nROBOTIC ARM'), findsOneWidget);
      expect(find.text('PRECISION MOTION CONTROL SYSTEM'), findsOneWidget);
      expect(find.text('START'), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byIcon(Icons.bluetooth), findsNothing);
      expect(find.byType(RoboticArmCanvas), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Navigate via START button to Joystick Control Page.
      await tester.tap(find.text('START'));
      await tester.pumpAndSettle();

      expect(find.byType(JoystickControlPage), findsOneWidget);
      expect(find.text('JOYSTICK CONTROL'), findsOneWidget);
      expect(find.byType(DualAxisJoystickCard), findsNWidgets(2));
      expect(find.byType(Slider), findsOneWidget); // Single SPEED slider only.
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('CLOSE'), findsOneWidget);
      expect(find.text('EMERGENCY STOP'), findsOneWidget);
      expect(find.text('RESET'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Joystick Control Page fits compact 640x360 landscape viewport with zero overflow', (tester) async {
      await setLandscapeViewport(tester, const Size(640, 360));
      final fakeSocket = FakeSocketConnection();
      final controller = RovexArmController(
        socketFactory: (_) => fakeSocket,
      );
      addTearDown(controller.dispose);
      await controller.connectWifi();

      await tester.pumpWidget(
        MaterialApp(
          home: JoystickControlPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CONNECTED'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Toggle Gripper to CLOSE and verify JSON payload.
      await tester.tap(find.text('CLOSE'));
      await tester.pump();
      expect(controller.gripper, GripperState.close);
      expect(
        jsonDecode(fakeSocket.sentPayloads.last)['gripper'],
        'CLOSE',
      );

      // Press EMERGENCY STOP -> locks movement controls.
      await tester.tap(find.text('EMERGENCY STOP'));
      await tester.pump();
      expect(find.text('E-STOP ACTIVE'), findsOneWidget);
      expect(find.text('E-STOP LOCKED'), findsOneWidget);
      expect(
        jsonDecode(fakeSocket.sentPayloads.last),
        <String, dynamic>{'type': 'estop', 'active': true},
      );

      // Press RESET -> clears E-Stop and resets Gripper to OPEN.
      await tester.tap(find.text('RESET'));
      await tester.pump();
      expect(controller.isEstopActive, isFalse);
      expect(controller.gripper, GripperState.open);
      expect(
        jsonDecode(fakeSocket.sentPayloads.last),
        <String, dynamic>{'type': 'reset'},
      );
    });

    testWidgets('Wi-Fi config dialog allows updating IP and port', (tester) async {
      await setLandscapeViewport(tester, const Size(800, 400));
      Uri? lastUri;
      final controller = RovexArmController(
        socketFactory: (uri) {
          lastUri = uri;
          return FakeSocketConnection();
        },
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: JoystickControlPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Wi-Fi status badge to open configuration dialog.
      await tester.tap(find.text('DISCONNECTED'));
      await tester.pumpAndSettle();

      expect(find.text('WI-FI WEBSOCKET LINK'), findsOneWidget);
      expect(find.textContaining('ROVEX-ARM'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '192.168.4.20');
      await tester.enterText(find.byType(TextField).last, '8081');
      await tester.tap(find.text('CONNECT'));
      await tester.pumpAndSettle();

      expect(lastUri.toString(), 'ws://192.168.4.20:8081');
      expect(find.text('CONNECTED'), findsOneWidget);
    });
  });
}

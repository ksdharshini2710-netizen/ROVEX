import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../models/arm_state.dart';
import '../services/wifi_websocket_service.dart';

/// Central state & motion controller for the ROVEX Robotic Arm.
///
/// Separates logical kinematic joint targets/angles from clamped physical
/// MG995/MG996R and SG90 servo mappings, regulates step rate via [speedPercent],
/// enforces Emergency Stop / Reset locks, and sends JSON commands over Wi-Fi
/// WebSocketChannel.
class RovexArmController extends ChangeNotifier {
  RovexArmController({
    RovexSocketFactory? socketFactory,
    String initialHost = RovexWifiDefaults.host,
    int initialPort = RovexWifiDefaults.port,
    this.stepInterval = const Duration(milliseconds: 30),
  })  : _socketFactory = socketFactory ?? defaultRovexSocketFactory,
        _host = initialHost,
        _port = initialPort;

  final RovexSocketFactory _socketFactory;
  final Duration stepInterval;

  // Logical kinematic current angles (animated by motion stepper).
  double _baseAngle = 0.0;
  double _shoulderAngle = 0.0;
  double _elbowAngle = 0.0;
  double _wristAngle = 0.0;

  // Logical target angles set by joysticks.
  double _targetBase = 0.0;
  double _targetShoulder = 0.0;
  double _targetElbow = 0.0;
  double _targetWrist = 0.0;

  GripperState _gripper = GripperState.open;
  double _speedPercent = ArmJointLimits.defaultSpeed;
  bool _isEstopActive = false;

  // Wi-Fi / WebSocket state.
  String _host;
  int _port;
  WifiConnectionState _connectionState = WifiConnectionState.disconnected;
  String? _lastError;
  String? _lastSentPayload;
  String? _lastControlSignature;

  RovexSocketConnection? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _motionTimer;
  bool _disposed = false;

  // --- Logical Kinematic Getters ---
  double get baseAngle => _baseAngle;
  double get shoulderAngle => _shoulderAngle;
  double get elbowAngle => _elbowAngle;
  double get wristAngle => _wristAngle;

  double get targetBase => _targetBase;
  double get targetShoulder => _targetShoulder;
  double get targetElbow => _targetElbow;
  double get targetWrist => _targetWrist;

  /// Normalized joystick X/Y coordinates (-1.0 to +1.0) reflecting targets.
  double get joystick1X => _targetBase / ArmJointLimits.baseMax;
  double get joystick1Y => _targetShoulder / ArmJointLimits.shoulderMax;
  double get joystick2X => _targetWrist / ArmJointLimits.wristMax;
  double get joystick2Y => _targetElbow / ArmJointLimits.elbowMax;

  GripperState get gripper => _gripper;
  double get speedPercent => _speedPercent;
  int get speedInt => _speedPercent.round().clamp(0, 100);
  bool get isEstopActive => _isEstopActive;

  /// Physical servo motor output snapshot (MG995/MG996R & SG90 clamped degrees & PWM).
  PhysicalServoFrame get physicalServos => PhysicalServoFrame.fromLogical(
        base: _baseAngle,
        shoulder: _shoulderAngle,
        elbow: _elbowAngle,
        wrist: _wristAngle,
        gripper: _gripper,
      );

  // --- Wi-Fi Getters ---
  String get apSsid => RovexWifiDefaults.apSsid;
  String get host => _host;
  int get port => _port;
  String get websocketUrl => 'ws://$_host:$_port';
  WifiConnectionState get connectionState => _connectionState;
  bool get isConnected => _connectionState == WifiConnectionState.connected;
  String? get lastError => _lastError;
  String? get lastSentPayload => _lastSentPayload;

  /// Updates Joystick 1 targets: X -> BASE (-180..+180), Y -> SHOULDER (-90..+90).
  void setJoystick1(double normalizedX, double normalizedY) {
    if (_isEstopActive) return;

    final clampedX = normalizedX.clamp(-1.0, 1.0).toDouble();
    final clampedY = normalizedY.clamp(-1.0, 1.0).toDouble();

    final nextBase = RovexServoSpecs.base.clampLogical(
      clampedX * ArmJointLimits.baseMax,
    );
    final nextShoulder = RovexServoSpecs.shoulder.clampLogical(
      clampedY * ArmJointLimits.shoulderMax,
    );

    if (nextBase == _targetBase && nextShoulder == _targetShoulder) return;

    _targetBase = nextBase;
    _targetShoulder = nextShoulder;
    _ensureMotionStepping();
    notifyListeners();
  }

  /// Updates Joystick 2 targets: X -> WRIST (-180..+180), Y -> ELBOW (-90..+90).
  void setJoystick2(double normalizedX, double normalizedY) {
    if (_isEstopActive) return;

    final clampedX = normalizedX.clamp(-1.0, 1.0).toDouble();
    final clampedY = normalizedY.clamp(-1.0, 1.0).toDouble();

    final nextWrist = RovexServoSpecs.wrist.clampLogical(
      clampedX * ArmJointLimits.wristMax,
    );
    final nextElbow = RovexServoSpecs.elbow.clampLogical(
      clampedY * ArmJointLimits.elbowMax,
    );

    if (nextWrist == _targetWrist && nextElbow == _targetElbow) return;

    _targetWrist = nextWrist;
    _targetElbow = nextElbow;
    _ensureMotionStepping();
    notifyListeners();
  }

  /// Sets the SG90 gripper state (OPEN or CLOSE) unless locked by E-Stop.
  void setGripper(GripperState state) {
    if (_isEstopActive || _gripper == state) return;
    _gripper = state;
    _sendControlPayloadIfChanged(force: true);
    notifyListeners();
  }

  /// Toggles the SG90 gripper between OPEN and CLOSE.
  void toggleGripper() {
    setGripper(
      _gripper == GripperState.open ? GripperState.close : GripperState.open,
    );
  }

  /// Adjusts overall motion step rate (0% to 100%).
  void setSpeed(double value) {
    if (_isEstopActive) return;
    final clamped = value.clamp(ArmJointLimits.speedMin, ArmJointLimits.speedMax).toDouble();
    if (clamped == _speedPercent) return;

    _speedPercent = clamped;
    if (_speedPercent > 0 && _hasPendingMotion) {
      _ensureMotionStepping();
    }
    _sendControlPayloadIfChanged(force: true);
    notifyListeners();
  }

  /// Immediately freezes motion stepping, locks movement controls, and sends E-Stop over Wi-Fi.
  void triggerEmergencyStop() {
    _stopMotionTimer();
    _targetBase = _baseAngle;
    _targetShoulder = _shoulderAngle;
    _targetElbow = _elbowAngle;
    _targetWrist = _wristAngle;
    _isEstopActive = true;

    _sendRawPayload(
      jsonEncode(<String, dynamic>{
        'type': 'estop',
        'active': true,
      }),
    );
    notifyListeners();
  }

  /// Clears E-Stop lock, resets all joint angles to 0 and gripper to OPEN, and sends reset over Wi-Fi.
  void resetArm() {
    _stopMotionTimer();
    _isEstopActive = false;

    _targetBase = 0.0;
    _targetShoulder = 0.0;
    _targetElbow = 0.0;
    _targetWrist = 0.0;

    _baseAngle = 0.0;
    _shoulderAngle = 0.0;
    _elbowAngle = 0.0;
    _wristAngle = 0.0;
    _gripper = GripperState.open;
    _lastControlSignature = null;

    _sendRawPayload(
      jsonEncode(<String, dynamic>{
        'type': 'reset',
      }),
    );
    notifyListeners();
  }

  /// Connects over local Wi-Fi WebSocketChannel to [newHost]:[newPort].
  Future<void> connectWifi({String? newHost, int? newPort}) async {
    final trimmedHost = (newHost ?? _host).trim();
    if (trimmedHost.isEmpty) {
      _lastError = 'IP address cannot be empty';
      _connectionState = WifiConnectionState.error;
      notifyListeners();
      return;
    }

    final resolvedPort = newPort ?? _port;
    if (resolvedPort < 1 || resolvedPort > 65535) {
      _lastError = 'Port must be between 1 and 65535';
      _connectionState = WifiConnectionState.error;
      notifyListeners();
      return;
    }

    await _teardownSocket();
    if (_disposed) return;

    _host = trimmedHost;
    _port = resolvedPort;
    _lastError = null;
    _connectionState = WifiConnectionState.connecting;
    notifyListeners();

    final uri = Uri.parse('ws://$_host:$_port');
    late final RovexSocketConnection socket;
    try {
      socket = _socketFactory(uri);
    } catch (e) {
      _connectionState = WifiConnectionState.error;
      _lastError = e.toString();
      notifyListeners();
      return;
    }

    _socket = socket;
    _socketSub = socket.stream.listen(
      (_) {
        // Inbound telemetry can be processed here in future firmware revisions.
      },
      onError: (Object error) {
        if (_disposed || _socket != socket) return;
        _connectionState = WifiConnectionState.error;
        _lastError = error.toString();
        _socket = null;
        notifyListeners();
      },
      onDone: () {
        if (_disposed || _socket != socket) return;
        if (_connectionState != WifiConnectionState.error) {
          _connectionState = WifiConnectionState.disconnected;
        }
        _socket = null;
        notifyListeners();
      },
      cancelOnError: true,
    );

    try {
      await socket.ready;
      if (_disposed || _socket != socket) return;
      _connectionState = WifiConnectionState.connected;
      _lastError = null;
      notifyListeners();
    } catch (e) {
      if (_disposed || _socket != socket) return;
      _connectionState = WifiConnectionState.error;
      _lastError = e.toString();
      await _teardownSocket();
      notifyListeners();
    }
  }

  /// Disconnects the active Wi-Fi WebSocket session.
  Future<void> disconnectWifi() async {
    await _teardownSocket();
    if (_disposed) return;
    _connectionState = WifiConnectionState.disconnected;
    _lastError = null;
    notifyListeners();
  }

  bool get _hasPendingMotion =>
      (_baseAngle - _targetBase).abs() > 0.001 ||
      (_shoulderAngle - _targetShoulder).abs() > 0.001 ||
      (_elbowAngle - _targetElbow).abs() > 0.001 ||
      (_wristAngle - _targetWrist).abs() > 0.001;

  void _ensureMotionStepping() {
    if (_isEstopActive || _speedPercent <= 0.0 || !_hasPendingMotion) {
      return;
    }
    _motionTimer ??= Timer.periodic(stepInterval, (_) => _stepMotionTick());
  }

  void _stepMotionTick() {
    if (_disposed || _isEstopActive || _speedPercent <= 0.0) {
      _stopMotionTimer();
      return;
    }

    final speedFactor = _speedPercent / 100.0;
    final step360 = 0.6 + speedFactor * 14.4;
    final step180 = 0.3 + speedFactor * 7.2;

    _baseAngle = RovexServoSpecs.base.clampLogical(
      _stepToward(_baseAngle, _targetBase, step360),
    );
    _shoulderAngle = RovexServoSpecs.shoulder.clampLogical(
      _stepToward(_shoulderAngle, _targetShoulder, step180),
    );
    _elbowAngle = RovexServoSpecs.elbow.clampLogical(
      _stepToward(_elbowAngle, _targetElbow, step180),
    );
    _wristAngle = RovexServoSpecs.wrist.clampLogical(
      _stepToward(_wristAngle, _targetWrist, step360),
    );

    if (!_hasPendingMotion) {
      _baseAngle = _targetBase;
      _shoulderAngle = _targetShoulder;
      _elbowAngle = _targetElbow;
      _wristAngle = _targetWrist;
      _stopMotionTimer();
    }

    _sendControlPayloadIfChanged();
    notifyListeners();
  }

  /// Public test/step hook to advance one motion frame deterministically if needed.
  @visibleForTesting
  void stepMotionOnce() => _stepMotionTick();

  static double _stepToward(double current, double target, double maxStep) {
    final delta = target - current;
    if (delta.abs() <= maxStep) return target;
    return current + delta.sign * maxStep;
  }

  void _sendControlPayloadIfChanged({bool force = false}) {
    // Guard outbound servo control commands when disconnected or in Emergency Stop.
    if (!isConnected || _isEstopActive) return;

    final baseInt = _baseAngle.round();
    final shoulderInt = _shoulderAngle.round();
    final elbowInt = _elbowAngle.round();
    final wristInt = _wristAngle.round();
    final gripperLabel = _gripper.label;
    final speed = speedInt;

    final signature =
        '$baseInt:$shoulderInt:$elbowInt:$wristInt:$gripperLabel:$speed';
    if (!force && signature == _lastControlSignature) {
      return;
    }
    _lastControlSignature = signature;

    final payload = jsonEncode(<String, dynamic>{
      'type': 'control',
      'base': baseInt,
      'shoulder': shoulderInt,
      'elbow': elbowInt,
      'wrist': wristInt,
      'gripper': gripperLabel,
      'speed': speed,
    });
    _sendRawPayload(payload);
  }

  void _sendRawPayload(String payload) {
    if (!isConnected || _socket == null) return;
    try {
      _socket!.sendText(payload);
      _lastSentPayload = payload;
    } catch (e) {
      _lastError = e.toString();
    }
  }

  void _stopMotionTimer() {
    _motionTimer?.cancel();
    _motionTimer = null;
  }

  Future<void> _teardownSocket() async {
    await _socketSub?.cancel();
    _socketSub = null;
    final oldSocket = _socket;
    _socket = null;
    if (oldSocket != null) {
      try {
        await oldSocket.close();
      } catch (_) {
        // Ignore close errors on already-broken sockets.
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopMotionTimer();
    _socketSub?.cancel();
    _socket?.close();
    super.dispose();
  }
}

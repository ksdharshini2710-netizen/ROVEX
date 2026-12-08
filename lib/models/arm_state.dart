/// Gripper states for the SG90-class end-effector servo.
enum GripperState {
  open('OPEN'),
  close('CLOSE');

  const GripperState(this.label);

  /// Wire protocol label sent in JSON payloads.
  final String label;
}

/// Live Wi-Fi WebSocket connection state.
enum WifiConnectionState {
  disconnected('DISCONNECTED'),
  connecting('CONNECTING'),
  connected('CONNECTED'),
  error('OFFLINE');

  const WifiConnectionState(this.label);

  /// Human-readable status badge label.
  final String label;
}

/// Servo motor hardware class.
enum ServoMotorClass {
  mg995('MG995/MG996R'),
  sg90('SG90');

  const ServoMotorClass(this.label);

  final String label;
}

/// Logical kinematic joint limits matching the ROVEX protocol.
abstract final class ArmJointLimits {
  static const double baseMin = -180.0;
  static const double baseMax = 180.0;

  static const double shoulderMin = -90.0;
  static const double shoulderMax = 90.0;

  static const double elbowMin = -90.0;
  static const double elbowMax = 90.0;

  static const double wristMin = -180.0;
  static const double wristMax = 180.0;

  static const double speedMin = 0.0;
  static const double speedMax = 100.0;
  static const double defaultSpeed = 50.0;
}

/// Physical servo motor specification that maps and clamps logical kinematic
/// joint angles into safe hardware servo degrees and PWM microseconds.
class ServoMotorSpec {
  const ServoMotorSpec({
    required this.jointName,
    required this.motorClass,
    required this.logicalMin,
    required this.logicalMax,
    required this.physicalMinDeg,
    required this.physicalMaxDeg,
    this.minPulseUs = 500,
    this.maxPulseUs = 2500,
    this.inverted = false,
  });

  final String jointName;
  final ServoMotorClass motorClass;
  final double logicalMin;
  final double logicalMax;
  final double physicalMinDeg;
  final double physicalMaxDeg;
  final int minPulseUs;
  final int maxPulseUs;
  final bool inverted;

  /// Clamps a logical angle into the joint's legal kinematic bounds.
  double clampLogical(double logicalAngle) {
    return logicalAngle.clamp(logicalMin, logicalMax).toDouble();
  }

  /// Maps a logical angle to the clamped physical servo angle (0..180 deg).
  double toPhysicalDegrees(double logicalAngle) {
    final clamped = clampLogical(logicalAngle);
    final span = logicalMax - logicalMin;
    if (span <= 0) return physicalMinDeg;
    var normalized = (clamped - logicalMin) / span;
    if (inverted) {
      normalized = 1.0 - normalized;
    }
    final mapped = physicalMinDeg + normalized * (physicalMaxDeg - physicalMinDeg);
    return mapped.clamp(physicalMinDeg, physicalMaxDeg).toDouble();
  }

  /// Converts a logical angle to clamped physical PWM microseconds.
  int toPulseMicroseconds(double logicalAngle) {
    final physDeg = toPhysicalDegrees(logicalAngle);
    final physSpan = physicalMaxDeg - physicalMinDeg;
    if (physSpan <= 0) return minPulseUs;
    final ratio = (physDeg - physicalMinDeg) / physSpan;
    return (minPulseUs + ratio * (maxPulseUs - minPulseUs)).round();
  }
}

/// Hardware mapping table for the 5-axis + gripper ROVEX robotic arm.
abstract final class RovexServoSpecs {
  static const base = ServoMotorSpec(
    jointName: 'BASE',
    motorClass: ServoMotorClass.mg995,
    logicalMin: ArmJointLimits.baseMin,
    logicalMax: ArmJointLimits.baseMax,
    physicalMinDeg: 0.0,
    physicalMaxDeg: 180.0,
    minPulseUs: 544,
    maxPulseUs: 2400,
  );

  static const shoulder = ServoMotorSpec(
    jointName: 'SHOULDER',
    motorClass: ServoMotorClass.mg995,
    logicalMin: ArmJointLimits.shoulderMin,
    logicalMax: ArmJointLimits.shoulderMax,
    physicalMinDeg: 15.0,
    physicalMaxDeg: 165.0,
    minPulseUs: 600,
    maxPulseUs: 2350,
  );

  static const elbow = ServoMotorSpec(
    jointName: 'ELBOW',
    motorClass: ServoMotorClass.mg995,
    logicalMin: ArmJointLimits.elbowMin,
    logicalMax: ArmJointLimits.elbowMax,
    physicalMinDeg: 10.0,
    physicalMaxDeg: 170.0,
    minPulseUs: 600,
    maxPulseUs: 2350,
  );

  static const wrist = ServoMotorSpec(
    jointName: 'WRIST',
    motorClass: ServoMotorClass.sg90,
    logicalMin: ArmJointLimits.wristMin,
    logicalMax: ArmJointLimits.wristMax,
    physicalMinDeg: 0.0,
    physicalMaxDeg: 180.0,
    minPulseUs: 500,
    maxPulseUs: 2400,
  );

  static const double gripperOpenPhysicalDeg = 28.0;
  static const double gripperClosePhysicalDeg = 118.0;
}

/// Computed physical servo output snapshot derived from logical kinematic state.
class PhysicalServoFrame {
  const PhysicalServoFrame({
    required this.baseServoDeg,
    required this.shoulderServoDeg,
    required this.elbowServoDeg,
    required this.wristServoDeg,
    required this.gripperServoDeg,
    required this.basePulseUs,
    required this.shoulderPulseUs,
    required this.elbowPulseUs,
    required this.wristPulseUs,
  });

  factory PhysicalServoFrame.fromLogical({
    required double base,
    required double shoulder,
    required double elbow,
    required double wrist,
    required GripperState gripper,
  }) {
    return PhysicalServoFrame(
      baseServoDeg: RovexServoSpecs.base.toPhysicalDegrees(base),
      shoulderServoDeg: RovexServoSpecs.shoulder.toPhysicalDegrees(shoulder),
      elbowServoDeg: RovexServoSpecs.elbow.toPhysicalDegrees(elbow),
      wristServoDeg: RovexServoSpecs.wrist.toPhysicalDegrees(wrist),
      gripperServoDeg: gripper == GripperState.open
          ? RovexServoSpecs.gripperOpenPhysicalDeg
          : RovexServoSpecs.gripperClosePhysicalDeg,
      basePulseUs: RovexServoSpecs.base.toPulseMicroseconds(base),
      shoulderPulseUs: RovexServoSpecs.shoulder.toPulseMicroseconds(shoulder),
      elbowPulseUs: RovexServoSpecs.elbow.toPulseMicroseconds(elbow),
      wristPulseUs: RovexServoSpecs.wrist.toPulseMicroseconds(wrist),
    );
  }

  final double baseServoDeg;
  final double shoulderServoDeg;
  final double elbowServoDeg;
  final double wristServoDeg;
  final double gripperServoDeg;
  final int basePulseUs;
  final int shoulderPulseUs;
  final int elbowPulseUs;
  final int wristPulseUs;
}

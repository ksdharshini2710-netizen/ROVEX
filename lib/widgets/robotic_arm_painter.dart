import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../models/arm_state.dart';
import '../theme/rovex_theme.dart';

/// Vector CustomPainter widget displaying the ROVEX articulated robotic arm.
///
/// Used both as a clean showcase illustration on the Home Page and as a live
/// kinematic visualizer on the Joystick Control Page.
class RoboticArmCanvas extends StatelessWidget {
  const RoboticArmCanvas({
    super.key,
    required this.baseAngle,
    required this.shoulderAngle,
    required this.elbowAngle,
    required this.wristAngle,
    required this.gripper,
    this.isEstopActive = false,
    this.showTelemetryOverlay = false,
  });

  /// Default balanced showcase pose for the Home Page illustration.
  const RoboticArmCanvas.showcase({super.key})
      : baseAngle = 18.0,
        shoulderAngle = 24.0,
        elbowAngle = 42.0,
        wristAngle = -15.0,
        gripper = GripperState.open,
        isEstopActive = false,
        showTelemetryOverlay = false;

  final double baseAngle;
  final double shoulderAngle;
  final double elbowAngle;
  final double wristAngle;
  final GripperState gripper;
  final bool isEstopActive;
  final bool showTelemetryOverlay;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RoboticArmPainter(
        baseAngle: baseAngle,
        shoulderAngle: shoulderAngle,
        elbowAngle: elbowAngle,
        wristAngle: wristAngle,
        gripper: gripper,
        isEstopActive: isEstopActive,
        showTelemetryOverlay: showTelemetryOverlay,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _RoboticArmPainter extends CustomPainter {
  _RoboticArmPainter({
    required this.baseAngle,
    required this.shoulderAngle,
    required this.elbowAngle,
    required this.wristAngle,
    required this.gripper,
    required this.isEstopActive,
    required this.showTelemetryOverlay,
  });

  final double baseAngle;
  final double shoulderAngle;
  final double elbowAngle;
  final double wristAngle;
  final GripperState gripper;
  final bool isEstopActive;
  final bool showTelemetryOverlay;

  static const double _degToRad = math.pi / 180.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 10 || size.height <= 10) return;

    _drawCadGrid(canvas, size);

    final accentColor =
        isEstopActive ? RovexColors.emergencyRed : RovexColors.connectedGreen;

    // Scale arm proportions smoothly to fit any landscape card size.
    final minDim = math.min(size.width, size.height);
    final baseY = size.height * 0.84;
    final baseX = size.width * 0.44;
    final baseWidth = math.min(size.width * 0.34, minDim * 0.54);
    final pedestalHeight = minDim * 0.11;

    // Upper arm, forearm, and wrist lengths tuned so full reach stays inside card.
    final upperArmLen = minDim * 0.32;
    final forearmLen = minDim * 0.27;
    final wristLen = minDim * 0.11;

    final shoulderCenter = Offset(baseX, baseY - pedestalHeight - minDim * 0.045);

    // Draw base azimuth indicator ring and pedestal.
    _drawBasePedestal(
      canvas,
      Offset(baseX, baseY),
      baseWidth,
      pedestalHeight,
      shoulderCenter,
      accentColor,
    );

    // Draw subtle kinematic protractor arc around shoulder.
    _drawShoulderProtractor(canvas, shoulderCenter, upperArmLen * 0.56);

    // Compute forward kinematics (0 deg shoulder = straight up: -pi/2).
    final shoulderRad = (-math.pi / 2) + (shoulderAngle * _degToRad);
    final elbowCenter = Offset(
      shoulderCenter.dx + upperArmLen * math.cos(shoulderRad),
      shoulderCenter.dy + upperArmLen * math.sin(shoulderRad),
    );

    // Elbow bends relative to upper arm direction.
    final forearmRad = shoulderRad + (elbowAngle * _degToRad);
    final wristCenter = Offset(
      elbowCenter.dx + forearmLen * math.cos(forearmRad),
      elbowCenter.dy + forearmLen * math.sin(forearmRad),
    );

    // Wrist pitch/rotation (-180..+180 mapped smoothly for end-effector head).
    final wristRad = forearmRad + (wristAngle * 0.5 * _degToRad);
    final gripperBase = Offset(
      wristCenter.dx + wristLen * math.cos(wristRad),
      wristCenter.dy + wristLen * math.sin(wristRad),
    );

    // Draw links back-to-front.
    _drawLinkBar(
      canvas,
      shoulderCenter,
      elbowCenter,
      thickness: minDim * 0.075,
      fillColor: RovexColors.startButtonSurface,
      hasCutout: true,
    );

    _drawLinkBar(
      canvas,
      elbowCenter,
      wristCenter,
      thickness: minDim * 0.056,
      fillColor: RovexColors.resetButtonSurface,
      hasCutout: true,
    );

    // SG90 wrist assembly.
    _drawWristLink(
      canvas,
      wristCenter,
      gripperBase,
      thickness: minDim * 0.038,
    );

    // Articulated 2-jaw gripper.
    _drawGripper(
      canvas,
      gripperBase,
      wristRad,
      minDim * 0.105,
      gripper == GripperState.open,
      accentColor,
    );

    // MG995/MG996R & SG90 servo joint hubs on top.
    _drawServoJointHub(
      canvas,
      shoulderCenter,
      radius: minDim * 0.058,
      accentColor: accentColor,
      isMgMotor: true,
    );
    _drawServoJointHub(
      canvas,
      elbowCenter,
      radius: minDim * 0.045,
      accentColor: accentColor,
      isMgMotor: true,
    );
    _drawServoJointHub(
      canvas,
      wristCenter,
      radius: minDim * 0.032,
      accentColor: accentColor,
      isMgMotor: false,
    );

    // Draw Base yaw azimuth dial in bottom-right corner of the canvas.
    if (showTelemetryOverlay) {
      _drawBaseAzimuthDial(
        canvas,
        Offset(size.width - minDim * 0.16, size.height - minDim * 0.16),
        minDim * 0.115,
        accentColor,
      );
      _drawWristDial(
        canvas,
        Offset(size.width - minDim * 0.16, minDim * 0.16),
        minDim * 0.095,
        accentColor,
      );
    }
  }

  void _drawCadGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = RovexColors.trackGrey.withValues(alpha: 0.22)
      ..strokeWidth = 0.8;

    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Floor datum line.
    final floorY = size.height * 0.84;
    final floorPaint = Paint()
      ..color = RovexColors.trackGrey.withValues(alpha: 0.55)
      ..strokeWidth = 1.4;
    canvas.drawLine(
      Offset(size.width * 0.08, floorY),
      Offset(size.width * 0.92, floorY),
      floorPaint,
    );
  }

  void _drawBasePedestal(
    Canvas canvas,
    Offset baseBottomCenter,
    double baseWidth,
    double pedestalHeight,
    Offset shoulderCenter,
    Color accentColor,
  ) {
    final strokePaint = Paint()
      ..color = RovexColors.darkSlate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    // Heavy lower base plate.
    final basePlateRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(baseBottomCenter.dx, baseBottomCenter.dy - pedestalHeight * 0.28),
        width: baseWidth,
        height: pedestalHeight * 0.56,
      ),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      basePlateRect,
      Paint()..color = RovexColors.darkSlate,
    );

    // Turret collar shifting slightly horizontally with baseAngle to convey yaw rotation.
    final yawRatio = (baseAngle / 180.0).clamp(-1.0, 1.0);
    final turretWidth = baseWidth * 0.64;
    final turretTop = baseBottomCenter.dy - pedestalHeight;
    final turretRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        baseBottomCenter.dx - turretWidth / 2,
        turretTop - pedestalHeight * 0.22,
        turretWidth,
        pedestalHeight * 0.54,
      ),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      turretRect,
      Paint()..color = RovexColors.startButtonSurface,
    );
    canvas.drawRRect(turretRect, strokePaint);

    // Turret rotation tick notch moving across collar with base angle.
    final notchX = baseBottomCenter.dx + yawRatio * (turretWidth * 0.36);
    canvas.drawCircle(
      Offset(notchX, turretTop + pedestalHeight * 0.05),
      3.5,
      Paint()..color = accentColor,
    );

    // Shoulder yoke cradle up to shoulder pivot.
    final yokePath = Path()
      ..moveTo(baseBottomCenter.dx - turretWidth * 0.28, turretTop - pedestalHeight * 0.22)
      ..lineTo(shoulderCenter.dx - turretWidth * 0.16, shoulderCenter.dy)
      ..lineTo(shoulderCenter.dx + turretWidth * 0.16, shoulderCenter.dy)
      ..lineTo(baseBottomCenter.dx + turretWidth * 0.28, turretTop - pedestalHeight * 0.22)
      ..close();

    canvas.drawPath(yokePath, Paint()..color = RovexColors.resetButtonSurface);
    canvas.drawPath(yokePath, strokePaint);
  }

  void _drawShoulderProtractor(Canvas canvas, Offset center, double radius) {
    final arcPaint = Paint()
      ..color = RovexColors.trackGrey.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi,
      math.pi,
      false,
      arcPaint,
    );

    // Tick marks at -90, -45, 0, +45, +90.
    for (int deg = -90; deg <= 90; deg += 45) {
      final rad = (-math.pi / 2) + deg * _degToRad;
      final p1 = Offset(
        center.dx + (radius - 4) * math.cos(rad),
        center.dy + (radius - 4) * math.sin(rad),
      );
      final p2 = Offset(
        center.dx + (radius + 4) * math.cos(rad),
        center.dy + (radius + 4) * math.sin(rad),
      );
      canvas.drawLine(p1, p2, arcPaint);
    }
  }

  void _drawLinkBar(
    Canvas canvas,
    Offset start,
    Offset end, {
    required double thickness,
    required Color fillColor,
    bool hasCutout = false,
  }) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;

    final angle = math.atan2(dy, dx);
    canvas.save();
    canvas.translate(start.dx, start.dy);
    canvas.rotate(angle);

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, -thickness / 2, len, thickness),
      Radius.circular(thickness / 2),
    );

    canvas.drawRRect(rect, Paint()..color = fillColor);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = RovexColors.darkSlate
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    if (hasCutout && len > thickness * 2.2) {
      final slotWidth = len * 0.45;
      final slotHeight = thickness * 0.34;
      final slotRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(len * 0.5, 0),
          width: slotWidth,
          height: slotHeight,
        ),
        Radius.circular(slotHeight / 2),
      );
      canvas.drawRRect(
        slotRect,
        Paint()..color = RovexColors.cardSurface,
      );
      canvas.drawRRect(
        slotRect,
        Paint()
          ..color = RovexColors.trackGrey
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    canvas.restore();
  }

  void _drawWristLink(
    Canvas canvas,
    Offset start,
    Offset end, {
    required double thickness,
  }) {
    _drawLinkBar(
      canvas,
      start,
      end,
      thickness: thickness,
      fillColor: RovexColors.trackGrey,
    );
  }

  void _drawGripper(
    Canvas canvas,
    Offset base,
    double angleRad,
    double jawLength,
    bool isOpen,
    Color accentColor,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angleRad);

    // SG90 gripper actuator block.
    final blockWidth = jawLength * 0.42;
    final blockHeight = jawLength * 0.68;
    final blockRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(blockWidth * 0.25, 0),
        width: blockWidth,
        height: blockHeight,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(blockRect, Paint()..color = RovexColors.darkSlate);

    // Jaw opening spread angle.
    final spread = isOpen ? 0.44 : 0.11;
    final jawStroke = Paint()
      ..color = RovexColors.darkSlate
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3.2, jawLength * 0.16)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final jawHighlight = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    for (final sign in [-1.0, 1.0]) {
      final hinge = Offset(blockWidth * 0.55, sign * blockHeight * 0.28);
      final elbow = Offset(
        hinge.dx + jawLength * 0.55 * math.cos(sign * spread),
        hinge.dy + jawLength * 0.55 * math.sin(sign * spread),
      );
      final tip = Offset(
        elbow.dx + jawLength * 0.45 * math.cos(-sign * 0.18),
        elbow.dy + jawLength * 0.45 * math.sin(-sign * 0.18),
      );

      final path = Path()
        ..moveTo(hinge.dx, hinge.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(tip.dx, tip.dy);
      canvas.drawPath(path, jawStroke);
      canvas.drawLine(elbow, tip, jawHighlight);
    }

    canvas.restore();
  }

  void _drawServoJointHub(
    Canvas canvas,
    Offset center, {
    required double radius,
    required Color accentColor,
    required bool isMgMotor,
  }) {
    // Outer housing ring.
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = isMgMotor ? RovexColors.darkSlate : RovexColors.textSecondary,
    );
    canvas.drawCircle(
      center,
      radius * 0.64,
      Paint()..color = RovexColors.cardSurface,
    );
    canvas.drawCircle(
      center,
      radius * 0.34,
      Paint()..color = accentColor,
    );
  }

  void _drawBaseAzimuthDial(
    Canvas canvas,
    Offset center,
    double radius,
    Color accentColor,
  ) {
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = RovexColors.resetButtonSurface,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = RovexColors.trackGrey
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 0 deg at top (-pi/2); baseAngle -180..+180 sweeps counter-clockwise/clockwise.
    final needleRad = (-math.pi / 2) + baseAngle * _degToRad;
    final tip = Offset(
      center.dx + (radius * 0.78) * math.cos(needleRad),
      center.dy + (radius * 0.78) * math.sin(needleRad),
    );
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = RovexColors.darkSlate
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 3.0, Paint()..color = accentColor);

    _drawMiniLabel(canvas, 'BASE', Offset(center.dx, center.dy + radius + 7));
  }

  void _drawWristDial(
    Canvas canvas,
    Offset center,
    double radius,
    Color accentColor,
  ) {
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = RovexColors.resetButtonSurface,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = RovexColors.trackGrey
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final needleRad = (-math.pi / 2) + wristAngle * _degToRad;
    final tip = Offset(
      center.dx + (radius * 0.76) * math.cos(needleRad),
      center.dy + (radius * 0.76) * math.sin(needleRad),
    );
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = accentColor
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 2.5, Paint()..color = RovexColors.darkSlate);

    _drawMiniLabel(canvas, 'WRIST', Offset(center.dx, center.dy + radius + 7));
  }

  void _drawMiniLabel(Canvas canvas, String text, Offset center) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: RovexColors.textSecondary,
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _RoboticArmPainter oldDelegate) {
    return oldDelegate.baseAngle != baseAngle ||
        oldDelegate.shoulderAngle != shoulderAngle ||
        oldDelegate.elbowAngle != elbowAngle ||
        oldDelegate.wristAngle != wristAngle ||
        oldDelegate.gripper != gripper ||
        oldDelegate.isEstopActive != isEstopActive ||
        oldDelegate.showTelemetryOverlay != showTelemetryOverlay;
  }
}

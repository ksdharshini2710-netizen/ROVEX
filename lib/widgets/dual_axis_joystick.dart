import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../theme/rovex_theme.dart';

/// Interactive dual-axis joystick card displaying live degree readouts for two joints.
class DualAxisJoystickCard extends StatelessWidget {
  const DualAxisJoystickCard({
    super.key,
    required this.title,
    required this.motorTag,
    required this.xAxisLabel,
    required this.yAxisLabel,
    required this.xDegrees,
    required this.yDegrees,
    required this.normalizedX,
    required this.normalizedY,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final String motorTag;
  final String xAxisLabel;
  final String yAxisLabel;
  final int xDegrees;
  final int yDegrees;
  final double normalizedX;
  final double normalizedY;
  final void Function(double x, double y) onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RovexColors.cardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled ? RovexColors.cardBorder : RovexColors.emergencyRed.withValues(alpha: 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: RovexColors.darkSlate.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        children: [
          // Header row
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: RovexColors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: RovexColors.resetButtonSurface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: RovexColors.cardBorder),
                ),
                child: Text(
                  motorTag,
                  style: const TextStyle(
                    color: RovexColors.textSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Responsive circular dual-axis joystick pad
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = math.max(
                  68.0,
                  math.min(constraints.maxWidth, constraints.maxHeight),
                );
                return Center(
                  child: _JoystickPad(
                    size: size,
                    normalizedX: normalizedX,
                    normalizedY: normalizedY,
                    enabled: enabled,
                    onChanged: onChanged,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          // Live degree readouts for both axes
          Row(
            children: [
              Expanded(
                child: _DegreeReadoutPill(
                  label: xAxisLabel,
                  degrees: xDegrees,
                  locked: !enabled,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _DegreeReadoutPill(
                  label: yAxisLabel,
                  degrees: yDegrees,
                  locked: !enabled,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JoystickPad extends StatelessWidget {
  const _JoystickPad({
    required this.size,
    required this.normalizedX,
    required this.normalizedY,
    required this.enabled,
    required this.onChanged,
  });

  final double size;
  final double normalizedX;
  final double normalizedY;
  final bool enabled;
  final void Function(double x, double y) onChanged;

  void _handleLocalPosition(Offset localPosition) {
    if (!enabled) return;
    final center = Offset(size / 2, size / 2);
    final knobRadius = size * 0.17;
    final maxTravel = math.max(1.0, (size / 2) - knobRadius - 4);

    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);

    final scale = dist > maxTravel ? maxTravel / dist : 1.0;
    final nx = ((dx * scale) / maxTravel).clamp(-1.0, 1.0);
    // Screen Y grows downward; +1.0 is UP (top/forward), -1.0 is DOWN (bottom/backward).
    final ny = (-(dy * scale) / maxTravel).clamp(-1.0, 1.0);
    onChanged(nx, ny);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => _handleLocalPosition(details.localPosition),
      onPanUpdate: (details) => _handleLocalPosition(details.localPosition),
      onTapDown: (details) => _handleLocalPosition(details.localPosition),
      onDoubleTap: enabled ? () => onChanged(0.0, 0.0) : null,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _JoystickPadPainter(
            normalizedX: normalizedX,
            normalizedY: normalizedY,
            enabled: enabled,
          ),
        ),
      ),
    );
  }
}

class _JoystickPadPainter extends CustomPainter {
  _JoystickPadPainter({
    required this.normalizedX,
    required this.normalizedY,
    required this.enabled,
  });

  final double normalizedX;
  final double normalizedY;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (math.min(size.width, size.height) / 2) - 2;
    final knobRadius = size.width * 0.17;
    final maxTravel = math.max(1.0, outerRadius - knobRadius - 2);

    // Outer circular track.
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()..color = RovexColors.resetButtonSurface,
    );
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..color = RovexColors.trackGrey
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Inner deadzone reference ring.
    canvas.drawCircle(
      center,
      outerRadius * 0.52,
      Paint()
        ..color = RovexColors.trackGrey.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Crosshairs.
    final axisPaint = Paint()
      ..color = RovexColors.trackGrey.withValues(alpha: 0.65)
      ..strokeWidth = 1.1;
    canvas.drawLine(
      Offset(center.dx - outerRadius + 8, center.dy),
      Offset(center.dx + outerRadius - 8, center.dy),
      axisPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - outerRadius + 8),
      Offset(center.dx, center.dy + outerRadius - 8),
      axisPaint,
    );

    // Compute thumbstick knob center (invert Y back to screen coordinates).
    final knobCenter = Offset(
      center.dx + normalizedX.clamp(-1.0, 1.0) * maxTravel,
      center.dy - normalizedY.clamp(-1.0, 1.0) * maxTravel,
    );

    // Vector guide line from center to knob.
    canvas.drawLine(
      center,
      knobCenter,
      Paint()
        ..color = enabled
            ? RovexColors.activeFill.withValues(alpha: 0.55)
            : RovexColors.emergencyRed.withValues(alpha: 0.45)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    // Subtle knob shadow.
    canvas.drawCircle(
      knobCenter.translate(0, 2),
      knobRadius,
      Paint()..color = RovexColors.darkSlate.withValues(alpha: 0.22),
    );

    // Active thumb fill (#232D38).
    canvas.drawCircle(
      knobCenter,
      knobRadius,
      Paint()
        ..color = enabled
            ? RovexColors.activeFill
            : RovexColors.textSecondary.withValues(alpha: 0.65),
    );

    // Inner tactile ring on thumb puck.
    canvas.drawCircle(
      knobCenter,
      knobRadius * 0.45,
      Paint()
        ..color = enabled ? RovexColors.connectedGreen : RovexColors.emergencyRed
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _JoystickPadPainter oldDelegate) {
    return oldDelegate.normalizedX != normalizedX ||
        oldDelegate.normalizedY != normalizedY ||
        oldDelegate.enabled != enabled;
  }
}

class _DegreeReadoutPill extends StatelessWidget {
  const _DegreeReadoutPill({
    required this.label,
    required this.degrees,
    required this.locked,
  });

  final String label;
  final int degrees;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final formatted = degrees > 0 ? '+$degrees°' : '$degrees°';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: RovexColors.resetButtonSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: RovexColors.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: RovexColors.textSecondary,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            formatted,
            style: TextStyle(
              color: locked ? RovexColors.emergencyRed : RovexColors.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

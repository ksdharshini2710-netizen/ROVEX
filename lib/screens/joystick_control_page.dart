import 'package:material_ui/material_ui.dart';

import '../controllers/rovex_arm_controller.dart';
import '../models/arm_state.dart';
import '../theme/rovex_theme.dart';
import '../widgets/dual_axis_joystick.dart';
import '../widgets/robotic_arm_painter.dart';
import '../widgets/rovex_top_bar.dart';

/// Joystick Control Page (Single-Viewport Landscape Layout).
class JoystickControlPage extends StatelessWidget {
  const JoystickControlPage({super.key, required this.controller});

  final RovexArmController controller;

  void _showStatusSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: RovexColors.darkSlate,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(
            message,
            style: const TextStyle(
              color: RovexColors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RovexColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            RovexTopBar.control(
              controller: controller,
              onBackPressed: () => Navigator.of(context).pop(),
              onNotificationPressed: () => _showStatusSnack(
                context,
                controller.isConnected
                    ? 'Wi-Fi Link Active: ${controller.websocketUrl}'
                    : 'Wi-Fi Offline — Tap Wi-Fi icon to connect to ${controller.apSsid}',
              ),
              onProfilePressed: () => _showStatusSnack(
                context,
                'MG995 (Base/Shoulder/Elbow) • SG90 (Wrist/Gripper)',
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final locked = controller.isEstopActive;

                    return Column(
                      children: [
                        // Upper row: Dual-Axis Joysticks flanking Live Robotic Arm Visual
                        Expanded(
                          child: Row(
                            children: [
                              // Joystick 1: BASE (-180..+180) & SHOULDER (-90..+90)
                              Expanded(
                                flex: 3,
                                child: DualAxisJoystickCard(
                                  title: 'BASE + SHOULDER',
                                  motorTag: 'MG995',
                                  xAxisLabel: 'BASE',
                                  yAxisLabel: 'SHLDR',
                                  xDegrees: controller.baseAngle.round(),
                                  yDegrees: controller.shoulderAngle.round(),
                                  normalizedX: controller.joystick1X,
                                  normalizedY: controller.joystick1Y,
                                  enabled: !locked,
                                  onChanged: controller.setJoystick1,
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Live CustomPainter Articulated Robotic Arm Card
                              Expanded(
                                flex: 4,
                                child: _LiveArmVisualizerCard(
                                  controller: controller,
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Joystick 2: ELBOW (-90..+90) & WRIST (-180..+180)
                              Expanded(
                                flex: 3,
                                child: DualAxisJoystickCard(
                                  title: 'ELBOW + WRIST',
                                  motorTag: 'MG / SG',
                                  xAxisLabel: 'WRIST',
                                  yAxisLabel: 'ELBOW',
                                  xDegrees: controller.wristAngle.round(),
                                  yDegrees: controller.elbowAngle.round(),
                                  normalizedX: controller.joystick2X,
                                  normalizedY: controller.joystick2Y,
                                  enabled: !locked,
                                  onChanged: controller.setJoystick2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Bottom control dock: SPEED slider, GRIPPER toggle, E-STOP, RESET
                        SizedBox(
                          height: 68,
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: _SpeedSliderCard(
                                  speedPercent: controller.speedPercent,
                                  enabled: !locked,
                                  onChanged: controller.setSpeed,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: _GripperToggleCard(
                                  gripper: controller.gripper,
                                  enabled: !locked,
                                  onChanged: controller.setGripper,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: _EmergencyStopButton(
                                  isEstopActive: locked,
                                  onPressed: controller.triggerEmergencyStop,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: _ResetButton(
                                  onPressed: controller.resetArm,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveArmVisualizerCard extends StatelessWidget {
  const _LiveArmVisualizerCard({required this.controller});

  final RovexArmController controller;

  @override
  Widget build(BuildContext context) {
    final locked = controller.isEstopActive;

    return Container(
      decoration: BoxDecoration(
        color: RovexColors.cardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: locked ? RovexColors.emergencyRed : RovexColors.cardBorder,
          width: locked ? 1.8 : 1.2,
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
          Row(
            children: [
              const Expanded(
                child: Text(
                  'LIVE KINEMATIC ARM',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: RovexColors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: locked
                      ? RovexColors.emergencyRed.withValues(alpha: 0.14)
                      : RovexColors.resetButtonSurface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: locked
                        ? RovexColors.emergencyRed
                        : RovexColors.cardBorder,
                  ),
                ),
                child: Text(
                  locked ? 'HALTED' : 'GRIPPER: ${controller.gripper.label}',
                  style: TextStyle(
                    color: locked
                        ? RovexColors.emergencyRed
                        : RovexColors.textPrimary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: RoboticArmCanvas(
                baseAngle: controller.baseAngle,
                shoulderAngle: controller.shoulderAngle,
                elbowAngle: controller.elbowAngle,
                wristAngle: controller.wristAngle,
                gripper: controller.gripper,
                isEstopActive: locked,
                showTelemetryOverlay: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedSliderCard extends StatelessWidget {
  const _SpeedSliderCard({
    required this.speedPercent,
    required this.enabled,
    required this.onChanged,
  });

  final double speedPercent;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final pct = speedPercent.round().clamp(0, 100);
    return Container(
      decoration: BoxDecoration(
        color: RovexColors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RovexColors.cardBorder, width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'SPEED',
                style: TextStyle(
                  color: RovexColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  color: enabled
                      ? RovexColors.textPrimary
                      : RovexColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 28,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: RovexColors.activeFill,
                inactiveTrackColor: RovexColors.trackGrey,
                thumbColor: RovexColors.activeFill,
                disabledActiveTrackColor: RovexColors.trackGrey,
                disabledInactiveTrackColor:
                    RovexColors.trackGrey.withValues(alpha: 0.5),
                disabledThumbColor: RovexColors.textSecondary,
                trackHeight: 5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: speedPercent.clamp(0.0, 100.0),
                min: 0,
                max: 100,
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GripperToggleCard extends StatelessWidget {
  const _GripperToggleCard({
    required this.gripper,
    required this.enabled,
    required this.onChanged,
  });

  final GripperState gripper;
  final bool enabled;
  final ValueChanged<GripperState> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RovexColors.cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RovexColors.cardBorder, width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'GRIPPER',
                style: TextStyle(
                  color: RovexColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              Text(
                'SG90',
                style: TextStyle(
                  color: RovexColors.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _GripperSegmentButton(
                    label: 'OPEN',
                    selected: gripper == GripperState.open,
                    enabled: enabled,
                    onTap: () => onChanged(GripperState.open),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _GripperSegmentButton(
                    label: 'CLOSE',
                    selected: gripper == GripperState.close,
                    enabled: enabled,
                    onTap: () => onChanged(GripperState.close),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GripperSegmentButton extends StatelessWidget {
  const _GripperSegmentButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = selected
        ? (enabled ? RovexColors.darkSlate : RovexColors.textSecondary)
        : RovexColors.resetButtonSurface;
    final fgColor = selected ? RovexColors.white : RovexColors.textPrimary;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? RovexColors.darkSlate : RovexColors.cardBorder,
              width: 1.2,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                label,
                style: TextStyle(
                  color: fgColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmergencyStopButton extends StatelessWidget {
  const _EmergencyStopButton({
    required this.isEstopActive,
    required this.onPressed,
  });

  final bool isEstopActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: RovexColors.emergencyRed,
          foregroundColor: RovexColors.white,
          elevation: isEstopActive ? 0 : 3,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isEstopActive
                  ? RovexColors.white
                  : RovexColors.emergencyRed,
              width: isEstopActive ? 2.0 : 1.0,
            ),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.stop_circle_outlined,
                color: RovexColors.white,
                size: 22,
              ),
              const SizedBox(width: 6),
              Text(
                isEstopActive ? 'E-STOP ACTIVE' : 'EMERGENCY STOP',
                style: const TextStyle(
                  color: RovexColors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetButton extends StatelessWidget {
  const _ResetButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: RovexColors.resetButtonSurface,
          foregroundColor: RovexColors.darkSlate,
          side: const BorderSide(color: RovexColors.darkSlate, width: 1.8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.restart_alt_rounded,
                color: RovexColors.darkSlate,
                size: 20,
              ),
              SizedBox(width: 5),
              Text(
                'RESET',
                style: TextStyle(
                  color: RovexColors.darkSlate,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

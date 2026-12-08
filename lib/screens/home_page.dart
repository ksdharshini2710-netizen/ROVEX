import 'package:material_ui/material_ui.dart';

import '../controllers/rovex_arm_controller.dart';
import '../theme/rovex_theme.dart';
import '../widgets/robotic_arm_painter.dart';
import '../widgets/rovex_top_bar.dart';
import '../widgets/wifi_config_dialog.dart';
import 'joystick_control_page.dart';

/// Home Page of the ROVEX Intelligent Robotic Control System (Landscape Split Layout).
class RovexHomePage extends StatelessWidget {
  const RovexHomePage({super.key, required this.controller});

  final RovexArmController controller;

  void _openJoystickControl(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => JoystickControlPage(controller: controller),
      ),
    );
  }

  void _showInfoMessage(BuildContext context, String title, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: RovexColors.darkSlate,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          content: Text(
            '$title — $message',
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
            RovexTopBar.home(
              controller: controller,
              onMenuPressed: () => showWifiConfigDialog(context, controller),
              onControllerPressed: () => _openJoystickControl(context),
              onNotificationPressed: () => _showInfoMessage(
                context,
                'System Telemetry',
                'Wi-Fi AP "${controller.apSsid}" (${controller.websocketUrl})',
              ),
              onProfilePressed: () => _showInfoMessage(
                context,
                'Operator Console',
                'ROVEX 5-DOF MG995/SG90 Controller Ready',
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    // Left Expanded panel: Elevated light card (#E5EAEF) with CustomPainter arm vector
                    Expanded(
                      flex: 11,
                      child: Container(
                        decoration: BoxDecoration(
                          color: RovexColors.cardSurface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: RovexColors.cardBorder,
                            width: 1.4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: RovexColors.darkSlate.withValues(alpha: 0.09),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(12),
                        child: const ClipRRect(
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                          child: RoboticArmCanvas.showcase(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Right Expanded panel: Title, Subtitle, and single prominent START button (#B6C2CE)
                    Expanded(
                      flex: 9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: RovexColors.cardSurface,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: RovexColors.cardBorder),
                              ),
                              child: const Text(
                                'WI-FI KINEMATIC CONTROLLER',
                                style: TextStyle(
                                  color: RovexColors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'ARTICULATED\nROBOTIC ARM',
                                style: TextStyle(
                                  color: RovexColors.textPrimary,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                  height: 1.08,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'PRECISION MOTION CONTROL SYSTEM',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: RovexColors.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 22),
                            SizedBox(
                              width: 220,
                              height: 52,
                              child: OutlinedButton.icon(
                                onPressed: () => _openJoystickControl(context),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: RovexColors.startButtonSurface,
                                  foregroundColor: RovexColors.darkSlate,
                                  side: const BorderSide(
                                    color: RovexColors.darkSlate,
                                    width: 2.0,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 2,
                                ),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 26,
                                  color: RovexColors.darkSlate,
                                ),
                                label: const Text(
                                  'START',
                                  style: TextStyle(
                                    color: RovexColors.darkSlate,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.6,
                                  ),
                                ),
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
          ],
        ),
      ),
    );
  }
}

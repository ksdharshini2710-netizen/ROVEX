import 'package:material_ui/material_ui.dart';

import '../controllers/rovex_arm_controller.dart';
import '../models/arm_state.dart';
import '../theme/rovex_theme.dart';
import 'wifi_config_dialog.dart';

/// Shared Dark Slate (#232D38) top navigation bar for ROVEX screens.
class RovexTopBar extends StatelessWidget {
  const RovexTopBar.home({
    super.key,
    required this.controller,
    required this.onMenuPressed,
    required this.onControllerPressed,
    required this.onNotificationPressed,
    required this.onProfilePressed,
  })  : isControlPage = false,
        onBackPressed = null;

  const RovexTopBar.control({
    super.key,
    required this.controller,
    required this.onBackPressed,
    required this.onNotificationPressed,
    required this.onProfilePressed,
  })  : isControlPage = true,
        onMenuPressed = null,
        onControllerPressed = null;

  final RovexArmController controller;
  final bool isControlPage;
  final VoidCallback? onMenuPressed;
  final VoidCallback? onBackPressed;
  final VoidCallback? onControllerPressed;
  final VoidCallback onNotificationPressed;
  final VoidCallback onProfilePressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      color: RovexColors.darkSlate,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          if (isControlPage)
            IconButton(
              tooltip: 'Back to Home',
              onPressed: onBackPressed,
              icon: const Icon(Icons.arrow_back, color: RovexColors.white, size: 22),
              visualDensity: VisualDensity.compact,
            )
          else
            IconButton(
              tooltip: 'System Menu',
              onPressed: onMenuPressed,
              icon: const Icon(Icons.menu, color: RovexColors.white, size: 22),
              visualDensity: VisualDensity.compact,
            ),
          const SizedBox(width: 4),
          // Brand title + subtitle
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'ROVEX',
                      style: TextStyle(
                        color: RovexColors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.8,
                        height: 1.05,
                      ),
                    ),
                    if (isControlPage) ...[
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 12,
                        color: RovexColors.trackGrey.withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: Text(
                          'JOYSTICK CONTROL',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: RovexColors.startButtonSurface,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (!isControlPage)
                  const Text(
                    'INTELLIGENT ROBOTIC CONTROL SYSTEM',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: RovexColors.startButtonSurface,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      height: 1.15,
                    ),
                  ),
              ],
            ),
          ),
          // Live Wi-Fi status badge on Joystick Control Page
          if (isControlPage)
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (controller.isEstopActive) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: RovexColors.emergencyRed,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock, color: RovexColors.white, size: 12),
                            SizedBox(width: 4),
                            Text(
                              'E-STOP LOCKED',
                              style: TextStyle(
                                color: RovexColors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _WifiStatusBadge(
                      state: controller.connectionState,
                      onTap: () => showWifiConfigDialog(context, controller),
                    ),
                    const SizedBox(width: 6),
                  ],
                );
              },
            ),
          // Right-side utility icons
          IconButton(
            tooltip: 'Notifications',
            onPressed: onNotificationPressed,
            icon: const Icon(
              Icons.notifications_none,
              color: RovexColors.white,
              size: 21,
            ),
            visualDensity: VisualDensity.compact,
          ),
          if (isControlPage)
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final connected = controller.isConnected;
                return IconButton(
                  tooltip: 'Configure Wi-Fi (${controller.websocketUrl})',
                  onPressed: () => showWifiConfigDialog(context, controller),
                  icon: Icon(
                    connected ? Icons.wifi : Icons.wifi_off,
                    color: connected
                        ? RovexColors.connectedGreen
                        : RovexColors.white,
                    size: 21,
                  ),
                  visualDensity: VisualDensity.compact,
                );
              },
            )
          else
            IconButton(
              tooltip: 'Open Joystick Controller',
              onPressed: onControllerPressed,
              icon: const Icon(
                Icons.gamepad_outlined,
                color: RovexColors.white,
                size: 21,
              ),
              visualDensity: VisualDensity.compact,
            ),
          IconButton(
            tooltip: 'Operator Profile',
            onPressed: onProfilePressed,
            icon: const Icon(
              Icons.person_outline,
              color: RovexColors.white,
              size: 21,
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _WifiStatusBadge extends StatelessWidget {
  const _WifiStatusBadge({
    required this.state,
    required this.onTap,
  });

  final WifiConnectionState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isConnected = state == WifiConnectionState.connected;
    final bool isConnecting = state == WifiConnectionState.connecting;

    final Color bgColor = isConnected
        ? RovexColors.connectedBadgeBg
        : RovexColors.cardSurface;
    final Color indicatorColor = isConnected
        ? RovexColors.connectedGreen
        : (isConnecting ? RovexColors.textSecondary : RovexColors.trackGrey);
    final Color textColor =
        isConnected ? RovexColors.connectedGreen : RovexColors.textPrimary;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isConnected
                  ? RovexColors.connectedGreen
                  : RovexColors.cardBorder,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: indicatorColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                state.label,
                style: TextStyle(
                  color: textColor,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

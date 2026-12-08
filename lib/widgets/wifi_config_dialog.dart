import 'package:material_ui/material_ui.dart';

import '../controllers/rovex_arm_controller.dart';
import '../models/arm_state.dart';
import '../theme/rovex_theme.dart';

/// Opens the tap-to-configure Wi-Fi IP/port dialog for the ROVEX-ARM WebSocket link.
Future<void> showWifiConfigDialog(
  BuildContext context,
  RovexArmController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (context) => _WifiConfigDialog(controller: controller),
  );
}

class _WifiConfigDialog extends StatefulWidget {
  const _WifiConfigDialog({required this.controller});

  final RovexArmController controller;

  @override
  State<_WifiConfigDialog> createState() => _WifiConfigDialogState();
}

class _WifiConfigDialogState extends State<_WifiConfigDialog> {
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _hostController = TextEditingController(text: widget.controller.host);
    _portController = TextEditingController(text: widget.controller.port.toString());
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  void _handleConnect() {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (host.isEmpty) {
      setState(() => _validationError = 'Enter a valid IP address or hostname.');
      return;
    }
    if (port == null || port < 1 || port > 65535) {
      setState(() => _validationError = 'Port must be a number between 1 and 65535.');
      return;
    }
    setState(() => _validationError = null);
    widget.controller.connectWifi(newHost: host, newPort: port);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.connectionState;
        final isConnected = state == WifiConnectionState.connected;

        return AlertDialog(
          backgroundColor: RovexColors.cardSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: RovexColors.cardBorder, width: 1.4),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          title: Row(
            children: [
              const Icon(Icons.wifi, color: RovexColors.darkSlate, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'WI-FI WEBSOCKET LINK',
                  style: TextStyle(
                    color: RovexColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isConnected
                      ? RovexColors.connectedBadgeBg
                      : RovexColors.resetButtonSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isConnected
                        ? RovexColors.connectedGreen
                        : RovexColors.trackGrey,
                  ),
                ),
                child: Text(
                  state.label,
                  style: TextStyle(
                    color: isConnected
                        ? RovexColors.connectedGreen
                        : RovexColors.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: RovexColors.resetButtonSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: RovexColors.cardBorder),
                    ),
                    child: Text(
                      'AP SSID: ${widget.controller.apSsid}  •  ws://${_hostController.text.trim()}:${_portController.text.trim()}',
                      style: const TextStyle(
                        color: RovexColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _hostController,
                          style: const TextStyle(
                            color: RovexColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Controller IP',
                            hintText: '192.168.4.1',
                            isDense: true,
                            filled: true,
                            fillColor: RovexColors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: _portController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                            color: RovexColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Port',
                            hintText: '81',
                            isDense: true,
                            filled: true,
                            fillColor: RovexColors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_validationError != null || widget.controller.lastError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _validationError ?? widget.controller.lastError!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: RovexColors.emergencyRed,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (isConnected)
              TextButton(
                onPressed: () {
                  widget.controller.disconnectWifi();
                  Navigator.of(context).pop();
                },
                child: const Text(
                  'DISCONNECT',
                  style: TextStyle(
                    color: RovexColors.emergencyRed,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'CANCEL',
                style: TextStyle(
                  color: RovexColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: _handleConnect,
              style: ElevatedButton.styleFrom(
                backgroundColor: RovexColors.darkSlate,
                foregroundColor: RovexColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.wifi, size: 16),
              label: Text(
                isConnected ? 'RECONNECT' : 'CONNECT',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }
}

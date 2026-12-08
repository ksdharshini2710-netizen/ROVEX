import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'controllers/rovex_arm_controller.dart';
import 'screens/home_page.dart';
import 'theme/rovex_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const RovexApp());
}

/// Root widget for the ROVEX Intelligent Robotic Control System.
class RovexApp extends StatefulWidget {
  const RovexApp({super.key, this.controller});

  final RovexArmController? controller;

  @override
  State<RovexApp> createState() => _RovexAppState();
}

class _RovexAppState extends State<RovexApp> {
  late final RovexArmController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? RovexArmController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ROVEX',
      debugShowCheckedModeBanner: false,
      theme: buildRovexTheme(),
      home: RovexHomePage(controller: _controller),
    );
  }
}

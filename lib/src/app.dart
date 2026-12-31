import 'package:material_ui/material_ui.dart';

import 'ui/home_screen.dart';
import 'ui/intro_screen.dart';
import 'ui/parts.dart';
import 'ui/theme.dart';

/// The name under the icon and in the App Store.
const appName = 'Color QR 4u';

class ColorQrApp extends StatefulWidget {
  const ColorQrApp({super.key, required this.parts});
  final AppParts parts;

  @override
  State<ColorQrApp> createState() => _ColorQrAppState();
}

class _ColorQrAppState extends State<ColorQrApp> with WidgetsBindingObserver {
  late var _showIntro = !widget.parts.intro.isSeen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.parts.coffee.refresh();
  }

  @override
  Widget build(BuildContext context) => PartsScope(
    parts: widget.parts,
    child: MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: _showIntro
          ? IntroScreen(
              onDone: () {
                widget.parts.intro.markSeen();
                setState(() => _showIntro = false);
              },
            )
          : const HomeScreen(),
    ),
  );
}

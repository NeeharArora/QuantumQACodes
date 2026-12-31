import 'package:material_ui/material_ui.dart';

import '../ui/coffee_screen.dart';
import 'create_page.dart';
import 'menu_screen.dart';
import 'modules.dart';
import 'my_codes_page.dart';
import 'parts.dart';
import 'scan_page.dart';

/// The three tabs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _tab,
      children: [
        for (final (i, page) in const [
          ScanPage(),
          CreatePage(),
          MyCodesPage(),
        ].indexed)
          // Tells the camera when its tab is hidden.
          TickerMode(enabled: i == _tab, child: page),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _tab = i);
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.qr_code_scanner_rounded),
          label: 'Scan',
        ),
        NavigationDestination(
          icon: Icon(Icons.add_box_outlined),
          selectedIcon: Icon(Icons.add_box_rounded),
          label: 'Create',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: 'My codes',
        ),
      ],
    ),
  );
}

/// The row on top of each tab.
class HomeTop extends StatelessWidget {
  const HomeTop({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      CoffeeButton(coffee: PartsScope.of(context).coffee),
      const Spacer(),
      IconButton(
        tooltip: 'Menu',
        iconSize: 28,
        icon: const Icon(Icons.settings_outlined),
        onPressed: () => openScreen<void>(context, const MenuScreen()),
      ),
    ],
  );
}

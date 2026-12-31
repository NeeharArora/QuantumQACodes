import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/data/secret_store.dart';
import 'src/data/vault.dart';
import 'src/services/coffee.dart';
import 'src/services/shop.dart';
import 'src/ui/modules.dart';
import 'src/ui/parts.dart';
import 'src/ui/theme.dart';

/// Builds for the simulator set this, because nothing can be bought there.
/// Never set it for an App Store build.
const _simulatedShop = bool.fromEnvironment('SIMULATED_SHOP');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await _start();
}

Future<void> _start() async {
  try {
    final support = await getApplicationSupportDirectory();
    final vault = await Vault.open(
      folder: Directory('${support.path}/vault'),
      secrets: const KeychainStore(),
    );
    final coffee = Coffee(_simulatedShop ? SimulatedShop() : AppStoreShop())
      ..start();
    runApp(
      ColorQrApp(
        parts: AppParts(
          vault: vault,
          coffee: coffee,
          intro: IntroNote(File('${support.path}/intro_seen')),
        ),
      ),
    );
  } on Exception {
    runApp(const _NotStarted());
  }
}

/// Better than an empty screen, for example when the phone is full.
class _NotStarted extends StatelessWidget {
  const _NotStarted();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: const AppPage(
      title: 'The app could not start',
      intro:
          'Your data could not be opened. Check that the phone has free space, '
          'then try again.',
      top: SizedBox(height: 40),
      footer: FilledButton(onPressed: _start, child: Text('Try again')),
    ),
  );
}

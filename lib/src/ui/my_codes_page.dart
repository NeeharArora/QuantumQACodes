import 'package:material_ui/material_ui.dart';

import 'code_screen.dart';
import 'home_screen.dart';
import 'modules.dart';
import 'parts.dart';
import 'safe_text.dart';
import 'words.dart';

/// The My codes tab: everything made on this phone.
class MyCodesPage extends StatelessWidget {
  const MyCodesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final made = PartsScope.of(context).vault.made;
    return AppPage(
      title: 'My codes',
      intro: made.isEmpty
          ? 'Nothing here yet. The codes you make are kept here, only on this '
                'phone.'
          : null,
      top: const HomeTop(),
      rowCount: made.length,
      rows: (context, i) {
        final code = made[i];
        return LinkTile(
          icon: isBatch(code)
              ? Icons.layers_outlined
              : code.plainText != null
              ? Icons.qr_code_2_rounded
              : Icons.verified_outlined,
          label: safeLine(code.title),
          detail: '${kindOf(code)}\n${dayOf(context, code.madeAt)}',
          onTap: () => openScreen<void>(context, CodeScreen(made: code)),
        );
      },
    );
  }
}

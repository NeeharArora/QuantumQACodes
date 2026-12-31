import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../color/code_image.dart';
import '../core/signer.dart';
import '../data/vault.dart';
import 'code_screen.dart';
import 'maker_screen.dart';
import 'modules.dart';
import 'parts.dart';
import 'words.dart';

/// What the three forms for making codes have in common.
mixin CreateForm<T extends StatefulWidget> on State<T> {
  late final AppParts parts = PartsScope.read(context);

  /// What is going on, or null.
  String? busy;

  /// Makes a code, keeps it and shows it. A problem becomes a message.
  Future<void> make(
    String message,
    String tooLong,
    Future<MadeCode?> Function() job,
  ) async {
    if (busy != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = message);
    try {
      final made = await job();
      if (made == null) return;
      await parts.vault.addMade(made);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => CodeScreen(made: made)),
      );
    } on TooLongException {
      if (mounted) {
        unawaited(explain(context, title: 'Too long', text: tooLong));
      }
    } on Exception {
      if (mounted) {
        unawaited(
          explain(
            context,
            title: 'That did not work',
            text: 'The code was not made. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  /// The key of this phone. The first time, the person makes one. Null if they
  /// changed their mind.
  Future<Signer?> mySigner() async {
    if (parts.vault.me != null) {
      try {
        return await parts.vault.signer();
      } on KeyLostException {
        if (!mounted) return null;
      }
    }
    final isMade = await openScreen<bool>(
      context,
      MakerScreen(isLost: parts.vault.me != null),
    );
    return isMade == true ? parts.vault.signer() : null;
  }
}

/// The optional last day of a code.
class ExpiryTile extends StatelessWidget {
  const ExpiryTile({super.key, required this.day, required this.onChanged});
  final DateTime? day;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _choose(BuildContext context) async {
    final now = PartsScope.read(context).clock();
    final today = DateTime(now.year, now.month, now.day);
    final chosen = await showDatePicker(
      context: context,
      initialDate: day ?? today,
      firstDate: today,
      lastDate: DateTime(now.year + 50, 12, 31),
      // The calendar itself has no room for very large text.
      builder: (_, calendar) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: calendar!,
      ),
    );
    if (chosen != null) onChanged(chosen);
  }

  @override
  Widget build(BuildContext context) => Tile(
    title: 'Last day',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (day) {
          null => 'It never ends. You can choose a last day, if you like.',
          final day => 'Valid until the end of ${dayOf(context, day)}.',
        }, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              style: _tight,
              onPressed: () => _choose(context),
              child: Text(day == null ? 'Choose a day' : 'Change'),
            ),
            if (day != null)
              TextButton(
                style: _tight,
                onPressed: () => onChanged(null),
                child: const Text('Remove'),
              ),
          ],
        ),
      ],
    ),
  );
}

final _tight = TextButton.styleFrom(padding: EdgeInsets.zero);

/// The last second of [day].
DateTime? endOf(DateTime? day) => day == null
    ? null
    : DateTime(
        day.year,
        day.month,
        day.day + 1,
      ).subtract(const Duration(seconds: 1));

/// A text field with its name above it.
class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.error,
    this.onEdit,
    this.lines = 1,
    this.keyboard,
    this.words = TextCapitalization.none,
    this.isExact = false,
  });
  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? error;

  /// Called while the person types, to take the error away.
  final VoidCallback? onEdit;
  final int lines;
  final TextInputType? keyboard;
  final TextCapitalization words;

  /// For addresses and passwords, which must not be "corrected".
  final bool isExact;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: ExcludeSemantics(
          child: Text(label, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      Semantics(
        label: label,
        child: TextField(
          controller: controller,
          onChanged: error == null ? null : (_) => onEdit?.call(),
          minLines: lines,
          maxLines: lines == 1 ? 1 : 12,
          keyboardType:
              keyboard ?? (lines == 1 ? null : TextInputType.multiline),
          textCapitalization: words,
          autocorrect: !isExact,
          enableSuggestions: !isExact,
          smartDashesType: isExact ? SmartDashesType.disabled : null,
          smartQuotesType: isExact ? SmartQuotesType.disabled : null,
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: InputDecoration(hintText: hint, errorText: error),
        ),
      ),
    ],
  );
}

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../l10n/l10n.dart';
import 'game_theme.dart';
import 'widgets.dart';

Future<void> showTerms(BuildContext context) =>
    _show(context, 'terms', 'TERMS.md', context.l10n.termsOfUse, true);

Future<void> showPolicy(BuildContext context) =>
    _show(context, 'policy', 'PRIVACY.md', context.l10n.privacyPolicy);

Future<void> _show(
  BuildContext context,
  String name,
  String file,
  String title, [
  bool licences = false,
]) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    settings: ScreenName(name),
    builder: (_) =>
        DocumentScreen(file: file, title: title, licences: licences),
  ),
);

/// The licences of the fonts, next to those of the software that Flutter
/// collects by itself.
void addFontLicences() => LicenseRegistry.addLicense(() async* {
  for (final font in ['Fredoka', 'Nunito']) {
    final text = await rootBundle.loadString('assets/fonts/$font-OFL.txt');
    yield LicenseEntryWithLineBreaks([font], text);
  }
});

/// The terms or the privacy policy inside the game, so that they can be read
/// offline.
class DocumentScreen extends StatefulWidget {
  const DocumentScreen({
    super.key,
    required this.file,
    required this.title,
    this.licences = false,
  });

  final String file;
  final String title;

  /// Whether the open-source licences can be opened below the text.
  final bool licences;

  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  List<String> _blocks = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_blocks.isEmpty) _load();
  }

  Future<void> _load() async {
    final text = await DefaultAssetBundle.of(context).loadString(widget.file);
    if (!mounted) return;
    // Just enough Markdown for these files: headings, lists, bold, links.
    setState(
      () => _blocks = text
          .replaceAll(RegExp(r'\*\*|[<>]|^_|_$', multiLine: true), '')
          .split(RegExp(r'\n\n+|\n(?=\* )'))
          .skip(1)
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Scaffold(
      body: ThemedBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 640 * s),
              child: Padding(
                padding: EdgeInsets.all(12 * s),
                child: Column(
                  children: [
                    Row(
                      children: [
                        RoundIconButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: context.l10n.back,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        SizedBox(width: 8 * s),
                        Expanded(child: Center(child: TitlePill(widget.title))),
                      ],
                    ),
                    SizedBox(height: 12 * s),
                    Expanded(
                      child: Panel(
                        child: ListView(
                          padding: EdgeInsets.all(8 * s),
                          children: [
                            for (final block in _blocks) _text(block, theme),
                            if (_blocks.isNotEmpty && widget.licences)
                              QuietButton(
                                label: MaterialLocalizations.of(context)
                                    .licensesPageTitle,
                                onPressed: () => showLicensePage(
                                  context: context,
                                  applicationName: context.l10n.appTitle,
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
          ),
        ),
      ),
    );
  }

  Widget _text(String block, GameTheme theme) {
    // These are long: a little smaller than elsewhere, but never tiny.
    final s = max(1.0, uiScale(context));
    final heading = block.startsWith('#');
    return Padding(
      padding: EdgeInsets.only(top: (heading ? 10 : 0) * s, bottom: 8 * s),
      child: Text(
        block
            .replaceFirst(RegExp(r'^#+ '), '')
            .replaceFirst(RegExp(r'^\* '), '\u2022 ')
            .replaceAll(RegExp(r'\s*\n\s*'), ' ')
            .trim(),
        style: TextStyle(
          fontSize: (block.startsWith('## ') ? 17 : 14) * s,
          fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
          color: heading ? theme.text : theme.textSoft,
          height: 1.4,
        ),
      ),
    );
  }
}

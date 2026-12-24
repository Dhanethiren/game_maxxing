import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../l10n/l10n.dart';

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
/// offline. As plain as the pages of other studios (King, Supercell, Playrix):
/// white, dark text in the phone's own font, bold numbered headings, and nothing
/// of the game's look. The text keeps a normal size: tiny print helps nobody.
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
  static const _ink = Color(0xFF222222);
  static const _link = Color(0xFF1A5FB4);

  /// Without a font of its own: that means the phone's.
  static final _plain = ThemeData(
    colorScheme: const ColorScheme.light(
      primary: _link,
      surface: Colors.white,
      onSurface: _ink,
    ),
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: _ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
      shape: Border(bottom: BorderSide(color: Color(0xFFDDDDDD))),
    ),
  );

  static const _body = TextStyle(fontSize: 14, height: 1.5, color: _ink);
  static const _heading = TextStyle(
    fontSize: 16,
    height: 1.4,
    color: _ink,
    fontWeight: FontWeight.w700,
  );

  final _scroll = ScrollController();
  List<String> _blocks = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_blocks.isEmpty) _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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
    return Theme(
      data: _plain,
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            // No tooltip: it would swallow every press longer than half a
            // second (see RoundIconButton).
            leading: IconButton(
              icon: Icon(
                Icons.arrow_back,
                semanticLabel: this.context.l10n.back,
              ),
              onPressed: () {
                AppScope.read(context).tap();
                Navigator.of(context).pop();
              },
            ),
            title: Text(
              widget.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: _ink,
              ),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Scrollbar(
                  controller: _scroll,
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      for (final block in _blocks) _text(block),
                      if (_blocks.isNotEmpty && widget.licences)
                        _licences(context),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _text(String block) {
    final text = block
        .replaceFirst(RegExp(r'^(#+|\*) '), '')
        .replaceAll(RegExp(r'\s*\n\s*'), ' ')
        .trim();
    if (block.startsWith('#')) {
      return Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(
          text,
          style: block.startsWith('## ')
              ? _heading
              : _heading.copyWith(fontSize: 14),
        ),
      );
    }
    if (block.startsWith('* ')) {
      return Padding(
        padding: const EdgeInsets.only(left: 8, bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(width: 14, child: Text('\u2022', style: _body)),
            Expanded(child: Text(text, style: _body)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: _body),
    );
  }

  /// A link like on any web page.
  Widget _licences(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      link: true,
      child: InkWell(
        onTap: () => showLicensePage(
          context: context,
          applicationName: this.context.l10n.appTitle,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            MaterialLocalizations.of(context).licensesPageTitle,
            style: _body.copyWith(
              color: _link,
              decoration: TextDecoration.underline,
              decorationColor: _link,
            ),
          ),
        ),
      ),
    ),
  );
}

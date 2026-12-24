import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// The privacy policy (PRIVACY.md) inside the game, so it can be read offline.
class PolicyScreen extends StatefulWidget {
  const PolicyScreen({super.key});

  @override
  State<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends State<PolicyScreen> {
  List<String> _blocks = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_blocks.isEmpty) _load();
  }

  Future<void> _load() async {
    final text = await DefaultAssetBundle.of(context).loadString('PRIVACY.md');
    if (!mounted) return;
    // Just enough Markdown for this one file: headings, lists, bold, links.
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
                        Expanded(
                          child: Center(
                            child: TitlePill(context.l10n.privacyPolicy),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12 * s),
                    Expanded(
                      child: Panel(
                        child: ListView(
                          padding: EdgeInsets.all(8 * s),
                          children: [
                            for (final block in _blocks) _text(block, s, theme),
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

  Widget _text(String block, double s, GameTheme theme) {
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
          fontSize: (heading ? 18 : 15) * s,
          fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
          color: heading ? theme.text : theme.textSoft,
          height: 1.4,
        ),
      ),
    );
  }
}

import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import 'document_screen.dart';
import 'game_screen.dart';
import 'home_screen.dart';
import 'widgets.dart';

/// The first screen of a new installation, as in most famous games: accept the
/// terms, or leave. Nothing leaves the phone before. It comes back when the
/// terms change (`PlayerProfile.termsVersion`).
///
/// One sentence and two links, no more. Ads and statistics are explained in the
/// privacy policy. Collecting anything a player wouldn't expect from a free game
/// would need a notice right here (Google Play's User Data policy).
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _since = DateTime.now();

  void _accept() {
    final app = AppScope.read(context), p = app.profile;
    if (p.termsAccepted) return;
    final newPlayer = p.gamesPlayed == 0 && !p.hasSavedGame;
    app.acceptTerms(after: DateTime.now().difference(_since));
    // New players go straight into their first game, so this screen costs them
    // no extra tap.
    if (newPlayer) Navigator.of(context).push(gameRoute(const GameScreen()));
  }

  /// Asks once more, because a slip of the thumb here would lose a new player
  /// for good. Then the game closes; the next start shows this screen again.
  Future<void> _decline() async {
    final leave = await showSoftDialog<bool>(context, name: 'decline', (
      context,
    ) {
      final l = context.l10n;
      final s = uiScale(context);
      return DialogFrame(
        title: l.declineTitle,
        children: [
          bodyText(context, l.declineInfo),
          SizedBox(height: 20 * s),
          SoftButton(
            label: l.back,
            onPressed: () => Navigator.pop(context, false),
          ),
          // Apps on iPhone may not close themselves.
          if (defaultTargetPlatform != TargetPlatform.iOS)
            QuietButton(
              label: l.exitGame,
              onPressed: () => Navigator.pop(context, true),
            ),
        ],
      );
    });
    if (!(leave ?? false) || !mounted) return;
    await AppScope.read(context).stats.termsDeclined();
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    return Scaffold(
      body: ThemedBackground(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(20 * s),
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth > box.maxHeight;
                // In a short window the whole card gets a little smaller, so
                // that the button is always there.
                final card = ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: box.maxHeight * (wide ? 1 : 0.76),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: min((wide ? 480 : 350) * s, box.maxWidth),
                      child: _card(context),
                    ),
                  ),
                );
                return Flex(
                  direction: wide ? Axis.horizontal : Axis.vertical,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, room) => Center(
                          child: GameLogo(
                            width: min(
                              min(room.maxWidth, 396 * s),
                              room.maxHeight * 0.9 / GameLogo.aspect,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (wide)
                      Expanded(flex: 2, child: Center(child: card))
                    else
                      card,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final l = context.l10n;
    final link = readableOn(theme.accent, theme.card);
    return PopCard(
      title: l.welcome,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          bodyText(context, l.acceptInfo),
          SizedBox(height: 4 * s),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              QuietButton(
                label: l.termsOfUse,
                color: link,
                onPressed: () => showTerms(context),
              ),
              QuietButton(
                label: l.privacyPolicy,
                color: link,
                onPressed: () => showPolicy(context),
              ),
            ],
          ),
          SizedBox(height: 10 * s),
          SizedBox(
            width: double.infinity,
            child: SoftButton(
              label: l.accept,
              icon: Icons.check_rounded,
              large: true,
              onPressed: _accept,
            ),
          ),
          SizedBox(height: 4 * s),
          QuietButton(label: l.decline, onPressed: _decline),
        ],
      ),
    );
  }
}

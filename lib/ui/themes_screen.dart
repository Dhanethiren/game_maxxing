import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import '../audio/sound_service.dart';
import 'block_painter.dart';
import 'board_painter.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// Ignores a second tap on "free coins" while its ad is playing.
bool _freeAdPlaying = false;

/// Theme shop: spend coins on new colour themes, or watch an ad for coins.
class ThemesScreen extends StatelessWidget {
  const ThemesScreen({super.key});

  static const freeCoinsAmount = 50;

  static Future<void> _freeCoins(AppServices app) async {
    if (_freeAdPlaying) return;
    _freeAdPlaying = true;
    final bool earned;
    try {
      earned = await app.offers.watchAd('freeCoins');
    } finally {
      _freeAdPlaying = false;
    }
    if (!earned) return;
    await app.profile.useFreeCoinAd();
    await app.profile.addCoins(freeCoinsAmount);
    app.sound.play(Sfx.coin);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = app.theme;
    final s = uiScale(context);
    final width = MediaQuery.sizeOf(context).width;
    final columns = width > 900 ? 4 : (width > 560 ? 3 : 2);
    final freeLeft = app.profile.freeCoinAdsLeft;

    return Scaffold(
      body: ThemedBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 900 * s),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(12 * s, 12 * s, 12 * s, 0),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          RoundIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: context.l10n.back,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: Center(
                              child: TitlePill(context.l10n.themes),
                            ),
                          ),
                          const CoinChip(),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.all(12 * s),
                    sliver: SliverToBoxAdapter(
                      child: Panel(
                        child: Row(
                          children: [
                            GameIconView(GameIcon.coin, size: 40 * s),
                            SizedBox(width: 10 * s),
                            Expanded(
                              child: Text(
                                freeLeft > 0
                                    ? context.l10n.freeCoinsOffer(
                                        freeCoinsAmount,
                                        freeLeft,
                                      )
                                    : context.l10n.freeCoinsTomorrow,
                                style: TextStyle(
                                  fontSize: 14 * s,
                                  color: theme.text,
                                ),
                              ),
                            ),
                            SizedBox(width: 8 * s),
                            ListenableBuilder(
                              listenable: app.offers.ads.changes,
                              builder: (context, _) => SoftButton(
                                label: '+$freeCoinsAmount',
                                kind: ButtonKind.reward,
                                onPressed:
                                    freeLeft > 0 && app.offers.ads.isReady
                                    ? () => _freeCoins(app)
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: 12 * s),
                    sliver: SliverGrid.count(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12 * s,
                      crossAxisSpacing: 12 * s,
                      childAspectRatio: 0.72,
                      children: [for (final t in GameTheme.all) _ThemeCard(t)],
                    ),
                  ),
                  SliverToBoxAdapter(child: SizedBox(height: 24 * s)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard(this.t);
  final GameTheme t;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.profile;
    final s = uiScale(context);
    final owned = p.ownedThemes.contains(t.id);
    final selected = p.selectedTheme == t.id;
    final affordable = p.coins >= t.price;

    return Container(
      decoration: BoxDecoration(
        color: selected ? app.theme.action : app.theme.card,
        borderRadius: BorderRadius.circular(26 * s),
        boxShadow: liftShadow(app.theme),
      ),
      padding: EdgeInsets.all(4 * s),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22 * s),
        child: DecoratedBox(
          decoration: t.background,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  t.scene(wide: false),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, 0.6),
                  cacheWidth: 520,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(12 * s),
                child: Column(
                  children: [
                    Expanded(child: Center(child: _Preview(t))),
                    SizedBox(height: 10 * s),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12 * s,
                        vertical: 2 * s,
                      ),
                      decoration: BoxDecoration(
                        color: t.card.withValues(alpha: 0.86),
                        borderRadius: BorderRadius.circular(14 * s),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          t.nameIn(context.l10n),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 16 * s,
                            fontWeight: FontWeight.w700,
                            color: t.text,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 9 * s),
                    SizedBox(
                      width: double.infinity,
                      child: selected
                          ? SoftButton(
                              label: context.l10n.inUse,
                              icon: Icons.check_rounded,
                              onPressed: null,
                            )
                          : owned
                          ? SoftButton(
                              label: context.l10n.use,
                              onPressed: () {
                                p.selectTheme(t.id);
                                app.stats.themeUsed(t.id);
                              },
                            )
                          : SoftButton(
                              label: '${t.price}',
                              picture: GameIcon.coin,
                              kind: ButtonKind.secondary,
                              onPressed: affordable
                                  ? () async {
                                      if (await p.buyTheme(t.id, t.price)) {
                                        app.stats.themeBought(t.id);
                                        app.sound.play(Sfx.levelup);
                                        await p.selectTheme(t.id);
                                      }
                                    }
                                  : null,
                            ),
                    ),
                  ],
                ),
              ),
              if (t.price == 0 && !selected)
                Positioned(
                  left: 10 * s,
                  top: 10 * s,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10 * s,
                      vertical: 3 * s,
                    ),
                    decoration: BoxDecoration(
                      color: tone(Signal.good, -0.13),
                      borderRadius: BorderRadius.circular(12 * s),
                    ),
                    child: Text(
                      context.l10n.free,
                      style: TextStyle(
                        fontSize: 13 * s,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small board in the theme's colours.
class _Preview extends StatelessWidget {
  const _Preview(this.t);
  final GameTheme t;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: CustomPaint(
      painter: _PreviewPainter(t, MediaQuery.devicePixelRatioOf(context)),
    ),
  );
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.t, this.dpr);
  final GameTheme t;
  final double dpr;

  static const _pattern = [
    [-1, -1, -1, 5],
    [3, -1, 5, 5],
    [3, 3, 1, 0],
    [2, 4, 4, 0],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    paintEmptyBoard(canvas, size, t, 4);
    final cell = BoardPainter.cellSize(size.width, 4);
    final pad = cell * BoardPainter.framePadding;
    bool filled(int r, int c) =>
        r >= 0 && c >= 0 && r < 4 && c < 4 && _pattern[r][c] >= 0;
    for (final seams in const [true, false]) {
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          if (!filled(r, c)) continue;
          final rect = Rect.fromLTWH(
            pad + c * cell,
            pad + r * cell,
            cell,
            cell,
          );
          final color = t.blocks[_pattern[r][c]];
          final joins = Joins.at(r, c, filled);
          seams
              ? BlockArt.bridge(canvas, rect, color, dpr, joins)
              : BlockArt.draw(canvas, rect, color, dpr, joins: joins);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => old.t != t || old.dpr != dpr;
}

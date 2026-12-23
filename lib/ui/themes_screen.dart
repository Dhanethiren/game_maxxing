import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import '../audio/sound_service.dart';
import 'block_painter.dart';
import 'cub_art.dart';
import 'game_icons.dart';
import 'game_theme.dart';
import 'scenery.dart';
import 'widgets.dart';

/// Theme shop: spend coins on new colour themes, or watch an ad for coins.
/// Ignores a second tap on "free coins" while its ad is playing.
bool _freeAdPlaying = false;

class ThemesScreen extends StatelessWidget {
  const ThemesScreen({super.key});

  static const freeCoinsAmount = 50;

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
                              child: RibbonTitle(context.l10n.themes),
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
                            SoftButton(
                              label: '+$freeCoinsAmount',
                              icon: Icons.play_circle_outline_rounded,
                              color: const Color(0xFFE9B53F),
                              onPressed: freeLeft > 0 && app.offers.ads.isReady
                                  ? () async {
                                      if (_freeAdPlaying) return;
                                      _freeAdPlaying = true;
                                      final bool earned;
                                      try {
                                        earned = await app.offers.watchAd();
                                      } finally {
                                        _freeAdPlaying = false;
                                      }
                                      if (earned) {
                                        await app.profile.useFreeCoinAd();
                                        await app.profile.addCoins(
                                          freeCoinsAmount,
                                        );
                                        app.sound.play(Sfx.coin);
                                      }
                                    }
                                  : null,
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
        color: selected ? const Color(0xFFFFC928) : Colors.white,
        borderRadius: BorderRadius.circular(24 * s),
        boxShadow: [
          BoxShadow(
            color: selected
                ? const Color(0xFFB86400)
                : Color.lerp(app.theme.accent, app.theme.ink, 0.45)!,
            offset: Offset(0, 5 * s),
          ),
        ],
      ),
      padding: EdgeInsets.all(4 * s),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20 * s),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: SceneryPainter(t)),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(10 * s),
              child: Column(
                children: [
                  Expanded(child: Center(child: _Preview(t))),
                  SizedBox(height: 6 * s),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t.nameIn(context.l10n),
                      maxLines: 1,
                      style: gameText(17 * s, ink: t.ink, outline: 0.09),
                    ),
                  ),
                  SizedBox(height: 6 * s),
                  SizedBox(
                    width: double.infinity,
                    child: selected
                        ? SoftButton(
                            label: context.l10n.inUse,
                            icon: Icons.check_rounded,
                            outlined: true,
                            onPressed: null,
                          )
                        : owned
                        ? SoftButton(
                            label: context.l10n.use,
                            color: const Color(0xFF2FA84F),
                            onPressed: () => p.selectTheme(t.id),
                          )
                        : SoftButton(
                            label: '${t.price}',
                            picture: GameIcon.coin,
                            color: const Color(0xFF7A45E6),
                            onPressed: affordable
                                ? () async {
                                    if (await p.buyTheme(t.id, t.price)) {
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
            if (t.price == 0)
              Positioned(
                left: 0,
                top: 10 * s,
                child: Container(
                  padding: EdgeInsets.fromLTRB(9 * s, 2 * s, 11 * s, 3 * s),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53950),
                    borderRadius: BorderRadius.horizontal(
                      right: Radius.circular(11 * s),
                    ),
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
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview(this.t);
  final GameTheme t;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _PreviewPainter(t, dpr)),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.t, this.dpr);
  final GameTheme t;
  final double dpr;

  static const _cubs = {
    (0, 2): CubMood.asleep,
    (1, 1): CubMood.awake,
    (3, 0): CubMood.joy,
    (2, 3): CubMood.asleep,
  };
  static const _pattern = [
    [0, -1, 2, 2],
    [0, 1, 1, -1],
    [-1, 4, 3, 3],
    [5, 4, -1, 6],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width * 0.09),
    );
    canvas
      ..drawRRect(frame, Paint()..color = shiftColor(t.board, -0.22))
      ..drawRRect(
        frame.deflate(1.5),
        Paint()..color = Color.lerp(t.board, Colors.white, 0.5)!,
      )
      ..drawRRect(frame.deflate(4), Paint()..color = t.board);
    canvas.translate(6, 6);
    final cell = (size.width - 12) / 4;
    final gap = cell * 0.08;
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        final rect = Rect.fromLTWH(
          c * cell + gap / 2,
          r * cell + gap / 2,
          cell - gap,
          cell - gap,
        );
        final k = _pattern[r][c];
        if (k < 0) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.2)),
            Paint()..color = t.emptyCell,
          );
        } else {
          BlockArt.draw(
            canvas,
            rect,
            t.blocks[k],
            dpr,
            variant: BlockArt.variantFor(r, c),
          );
          if (_cubs[(r, c)] case final mood?) {
            CubArt.drawFace(canvas, rect, mood, dpr);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter old) => old.t != t;
}

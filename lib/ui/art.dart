import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';

/// The small pictures of the game (rendered by tool/art): soft clay toys that
/// go with the blocks.
enum GameIcon {
  coin,
  star,
  starEmpty('star_empty'),
  gift,
  wheel,
  target,
  palette,
  map,
  trophy,
  gem,
  heart,
  lock,
  video,

  /// Google's own sign for Google Play Games: plain white, so it can take the
  /// colour of the text beside it.
  playGames('play_games');

  const GameIcon([this._file]);
  final String? _file;

  String get asset => 'assets/art/icon_${_file ?? name}.webp';
}

/// Decodes the pictures once at start-up, so they can be painted at any time
/// without waiting.
abstract final class Art {
  static final _images = <GameIcon, ui.Image>{};

  /// The game's name: a white tray and the five letters that lie in it.
  static ui.Image? logoTray, logoLetters;

  /// Changes when pictures have arrived.
  static final loaded = ValueNotifier(0);

  static ui.Image? of(GameIcon icon) => _images[icon];

  static Future<void> load() async {
    await Future.wait([
      for (final icon in GameIcon.values)
        if (!_images.containsKey(icon))
          _load(icon.asset, (image) => _images[icon] = image),
      if (logoTray == null)
        _load('assets/art/logo_tray.webp', (image) => logoTray = image),
      if (logoLetters == null)
        _load('assets/art/logo_letters.webp', (image) => logoLetters = image),
    ]);
    loaded.value++;
  }

  static Future<void> _load(String asset, ValueSetter<ui.Image> keep) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      keep((await codec.getNextFrame()).image);
      codec.dispose();
    } catch (e) {
      // A missing picture must never stop the game.
      debugPrint('Picture $asset: $e');
    }
  }

  static void paint(
    Canvas canvas,
    Rect box,
    GameIcon icon, {
    double opacity = 1,
  }) {
    final image = _images[icon];
    if (image == null) {
      // Never invisible, even if the picture is missing: a gem is a goal.
      canvas.drawCircle(
        box.center,
        box.width * 0.38,
        Paint()..color = const Color(0xFFF0D077),
      );
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      box,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..filterQuality = FilterQuality.medium,
    );
  }
}

class GameIconView extends StatelessWidget {
  const GameIconView(this.icon, {super.key, required this.size});
  final GameIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    // A star that isn't won yet is a hole on white cards. On dark ones it
    // would shine brighter than a won star.
    final dim = icon == GameIcon.starEmpty && AppScope.of(context).theme.dark;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _IconPainter(icon, dim ? 0.28 : 1),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.opacity) : super(repaint: Art.loaded);
  final GameIcon icon;
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) =>
      Art.paint(canvas, Offset.zero & size, icon, opacity: opacity);
  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.opacity != opacity;
}

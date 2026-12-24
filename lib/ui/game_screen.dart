import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../audio/sound_service.dart';
import '../game/board.dart';
import '../game/game_state.dart';
import '../game/level.dart';
import '../game/piece.dart';
import '../l10n/l10n.dart';
import '../services/phone.dart';
import '../services/reward_offers.dart';
import '../services/achievements.dart';
import '../services/progression.dart';
import 'block_painter.dart';
import 'board_painter.dart';
import 'dialogs.dart';
import 'effects.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// The way into every game.
Route<void> gameRoute(GameScreen screen) => PageRouteBuilder<void>(
  settings: const ScreenName('game'),
  transitionDuration: const Duration(milliseconds: 320),
  pageBuilder: (_, _, _) => screen,
  transitionsBuilder: (_, anim, _, child) =>
      FadeTransition(opacity: anim, child: child),
);

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, this.game, this.resume = false, this.level});

  /// Injected in tests.
  final GameState? game;

  /// Continue the saved game instead of starting a new one.
  final bool resume;

  /// Play this Journey level instead of Classic.
  final LevelSpec? level;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  late AppServices app;
  late GameState game;
  bool _initialised = false;

  final _stackKey = GlobalKey();
  final _boardKey = GlobalKey();
  final _effects = EffectsController();

  // Dragging.
  int? _dragIndex;
  int? _dragFinger; // pointer id: a second finger must not move the piece
  Offset? _dragPointer; // global
  int? _hoverRow, _hoverCol;
  Set<Cell> _previewClear = {};

  // Animations.

  /// Lines on their way out. Each clear has its own clock, so a quick next
  /// one never cuts it short.
  final _clears = <Clearing, AnimationController>{};

  /// The placed piece glides home, then light runs along its seams.
  late final _landAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  late final _lossAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  // A piece rises to the finger when picked up, and glides back to its slot
  // when it is not placed.
  late final _liftAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  );
  late final _returnAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
  );
  int? _returnIndex;
  Offset? _returnFrom; // global top-left where the finger let go
  final _slotKeys = List.generate(GameState.traySize, (_) => GlobalKey());
  final _trayKey = GlobalKey();
  final _scoreKey = GlobalKey();

  /// Bumped on every drag move and every frame of a clear, so only the board
  /// and the floating piece repaint (not the whole screen).
  final _repaint = ValueNotifier<int>(0);
  bool _noMoves = false;

  /// The revive pop-up is open: the "No more moves" banner steps aside.
  bool _asking = false;
  double _trayCell = 0;
  bool _prewarmed = false;
  Set<Cell> _landing = {};
  Offset _landingFrom = Offset.zero;

  /// Where the piece was let go, relative to the place it takes.
  Offset? _drop;
  int _lastEventId = 0;

  // Game over.
  bool _busy = false;
  bool _showGameOver = false;
  bool _newBest = false;
  int _coinsEarned = 0;
  bool _coinsDoubled = false;
  List<int> _levelsReached = [];
  OfferDecision? _doubleDecision;
  bool _doubleShown = false;
  bool _doubleAnswered = false;
  bool _watchingAd = false;

  /// Set while leaving the result panel, so a double tap can't act twice
  /// (it could close the home screen too, or skip a level).
  bool _leaving = false;

  // Messages: text, picture, whether it plays the coin sound.
  final _toasts = <(String, GameIcon?, bool)>[];
  (String, GameIcon?, bool)? _toastNow;
  Timer? _toastTimer;

  /// Runs while a clear has its moment. Messages wait until it is over.
  Timer? _hush;

  /// Things about to happen in this game. They stop when it is left or
  /// started again.
  final _soon = <Timer>{};

  // Journey.
  bool get _journey => game.level != null;
  bool _levelWon = false;
  int _stars = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    app = AppScope.read(context);
    game =
        widget.game ??
        (widget.level != null ? _savedLevel() ?? _newLevel() : null) ??
        (widget.resume ? GameState.fromJson(app.profile.savedGame) : null) ??
        GameState(rules: app.profile.rules);
    if (!_journey && widget.game == null) _setLevel();
    if (!_journey) game.bestBefore ??= app.profile.bestScore;
    _lastEventId = game.lastEvent?.id ?? 0;
    game.addListener(_onGameChanged);
    app.profile.onGameStarted();
    app.stats.gameStart(game, saved: game.movesMade > 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prewarm());
    if (game.levelComplete) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleLevelComplete(),
      );
    } else if (game.isGameOver) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleGameOver());
    }
  }

  /// Classic: the difficulty follows how this player usually does, never ads.
  void _setLevel() => game
    ..assist = app.profile.assistLevel
    ..skill = app.profile.skill;

  GameState _newLevel() =>
      GameState(level: widget.level, rules: app.profile.rules);

  /// This level as the player left it, if it is the one that was saved.
  GameState? _savedLevel() {
    final saved = GameState.fromJson(
      app.profile.savedLevel(widget.level!.number),
    );
    return saved?.level?.number == widget.level!.number ? saved : null;
  }

  @override
  void dispose() {
    Phone.freeEdges(this);
    game.removeListener(_onGameChanged);
    _stopClears();
    _landAnim.dispose();
    _lossAnim.dispose();
    _liftAnim.dispose();
    _returnAnim.dispose();
    _cancelSoon();
    _toastTimer?.cancel();
    _hush?.cancel();
    _repaint.dispose();
    _effects.dispose();
    super.dispose();
  }

  void _later(Duration delay, VoidCallback run) {
    late final Timer timer;
    timer = Timer(delay, () {
      _soon.remove(timer);
      run();
    });
    _soon.add(timer);
  }

  void _cancelSoon() {
    for (final timer in _soon) {
      timer.cancel();
    }
    _soon.clear();
  }

  void _onGameChanged() {
    final e = game.lastEvent;
    if (e != null && e.id != _lastEventId) {
      _lastEventId = e.id;
      _onPlaced(e);
    }
    setState(() {});
    if (_busy || _showGameOver) return;
    if (game.levelComplete) {
      _handleLevelComplete();
    } else if (game.isGameOver) {
      _handleGameOver();
    }
  }

  // ------------------------------------------------------------ placement fx

  void _onPlaced(PlaceEvent e) {
    app.sound.place();
    if (e.lines == 0) app.lightHaptic();
    _landing = e.placedCells;
    _landingFrom = _drop ?? Offset.zero;
    _drop = null;
    _landAnim.forward(from: 0);
    // A quick move while earlier lines are still on their way out: they make
    // room for the new piece.
    for (final clear in _clears.keys) {
      clear.cells.removeWhere((c, _) => !game.board.isEmpty(c.row, c.col));
    }

    if (e.lines > 0) {
      final n = game.boardSize;
      bool full(Cell Function(int) at) =>
          List.generate(n, at).every(e.clearedColors.containsKey);
      // Three lines or more are the big moments: one long wave of light, in
      // step with the sound. The board never shakes, and there is one buzz.
      final wave = SoundService.isBig(e.lines, perfect: e.perfect);
      final clear = Clearing(
        {...e.clearedColors},
        from: _bounds(e.placedCells),
        wave: wave,
        rows: [
          for (var r = 0; r < n; r++)
            if (full((c) => Cell(r, c))) r,
        ],
        cols: [
          for (var c = 0; c < n; c++)
            if (full((r) => Cell(r, c))) c,
        ],
      );
      final time = wave
          ? SoundService.after(e.lines, perfect: e.perfect)
          : const Duration(milliseconds: 750);
      _startClear(clear, time);
      app.sound.clear(lines: e.lines, combo: e.combo, perfect: e.perfect);
      if (e.perfect) app.sound.play(Sfx.perfect);
      wave ? app.heavyHaptic() : app.mediumHaptic();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _spawnClearEffects(e, clear, time),
      );
    }

    if (e.lines > 0) {
      _hush?.cancel();
      _hush = Timer(_moment(e), () {
        if (_toastTimer == null) _nextToast();
      });
    }
    final missions = app.profile.missions();
    final done = [...missions.onPlace(e), ...missions.onScore(game.score)];
    app.profile.commitMissions(done);
    _announceMissions(done);

    if (e.gemsCollected.isNotEmpty) {
      _later(
        SoundService.gemDelay,
        () => app.sound.play(Sfx.coin, volume: SoundService.gemVolume),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => _spawnGemEffects(e));
    }

    _trackAchievements(e);

    if (!app.profile.tutorialDone) {
      app.profile.setTutorialDone();
      app.stats.firstMove(game.played);
    }
    _save();
    if (!_journey) _trackBest(e);
  }

  /// How long a move needs before the next thing may happen.
  static Duration _moment(PlaceEvent? e) => e == null || e.lines == 0
      ? Duration.zero
      : SoundService.after(e.lines, perfect: e.perfect);

  void _startClear(Clearing clear, Duration time) {
    final clock = _clears[clear] = AnimationController(
      vsync: this,
      duration: time,
    );
    clock
      ..addListener(() {
        clear.progress = clock.value;
        if (clock.isCompleted) _clears.remove(clear)?.dispose();
        _repaint.value++;
      })
      ..forward();
  }

  void _stopClears() {
    for (final clock in _clears.values) {
      clock.dispose();
    }
    _clears.clear();
  }

  /// The place of [cells] on the board, in cells.
  static Rect _bounds(Iterable<Cell> cells) => cells
      .map((c) => Rect.fromLTWH(c.col.toDouble(), c.row.toDouble(), 1, 1))
      .reduce((a, b) => a.expandToInclude(b));

  /// Saved after every move, also when it was the last one: closing the app
  /// at "No more moves" must neither undo that move nor lose the result.
  void _save() => _journey
      ? app.profile.saveLevel(game.level!.number, game.toJson())
      : app.profile.saveGame(game.toJson());

  /// The best score follows the game live, so it can't be lost. Passing the
  /// old best is celebrated once, at the moment it happens.
  void _trackBest(PlaceEvent e) {
    app.profile.submitScore(game.score);
    final best = game.bestBefore ?? 0;
    if (best <= 0 || game.score <= best || game.score - e.points > best) return;
    _later(_moment(e), () {
      app.sound.play(Sfx.levelup);
      app.mediumHaptic();
      _celebrateAt(_scoreKey);
    });
  }

  void _celebrateAt(GlobalKey key) {
    final box = _box(key), stack = _box(_stackKey);
    if (box == null || stack == null || !box.hasSize) return;
    final center = stack.globalToLocal(
      box.localToGlobal(box.size.center(Offset.zero)),
    );
    final colors = [const Color(0xFFF2C14E), ...app.theme.blocks];
    for (var i = 0; i < 24; i++) {
      _effects.burst(center, colors[i % colors.length], count: 1, speed: 300);
    }
  }

  /// This game has beaten the best score the player had before it.
  bool get _beatBest =>
      !_journey && game.bestBefore != null && game.score > game.bestBefore!;

  void _spawnGemEffects(PlaceEvent e) {
    final cellCenter = _cellCenterInStack();
    if (cellCenter == null) return;
    for (final gem in e.gemsCollected) {
      final c = cellCenter(gem);
      _effects.burst(c, const Color(0xFF5BC8F5), count: 8, speed: 260);
      _effects.burst(c, Colors.white, count: 4, speed: 200);
    }
  }

  /// Sparks and the points of a clear that takes [time].
  void _spawnClearEffects(PlaceEvent e, Clearing clear, Duration time) {
    final cellCenter = _cellCenterInStack(), board = _boardRectInStack();
    if (cellCenter == null || board == null) return;
    final theme = app.theme;
    final still = MediaQuery.disableAnimationsOf(context);
    final perCell = e.clearedColors.length > 14 ? 2 : 3;
    var sum = Offset.zero;
    for (final MapEntry(key: cell, value: color) in e.clearedColors.entries) {
      final center = cellCenter(cell);
      sum += center;
      if (still) continue;
      if (clear.wave) {
        // Each block turns into sparks as the light reaches it.
        _effects.sparks(
          center,
          theme.blocks[color],
          _boardCell,
          delay: time * (clear.arrival(cell) + Clearing.melt * 0.3),
        );
      } else {
        _effects.burst(center, theme.blocks[color], count: perCell);
      }
    }
    if (e.perfect && !still) {
      final n = game.boardSize;
      for (var i = 0; i < n * n; i += 2) {
        final cell = Cell(i ~/ n, (i + i ~/ n) % n);
        _effects.sparks(
          cellCenter(cell),
          theme.blocks[i % theme.blocks.length],
          _boardCell,
          count: 1,
          delay: time * (clear.arrival(cell) + Clearing.melt * 0.4),
        );
      }
    }
    final s = uiScale(context);
    Sticker sticker(List<(String, double)> lines) => Sticker(
      lines,
      theme.dark ? theme.action : theme.accent,
      MediaQuery.devicePixelRatioOf(context),
      maxWidth: board.width,
    );
    final points = sticker([('+${e.points}', 26 * s)]);
    // The points float up from the middle of the lines, but never through the
    // word in the middle of the board: then they start above it.
    var at = sum / e.clearedColors.length.toDouble();
    if (_praiseWords(e) case final lines when lines.isNotEmpty) {
      final size = _praiseSize(e) * s;
      final word = sticker([
        (lines.first, size),
        for (final l in lines.skip(1)) (l, size * 0.56),
      ]);
      _effects.praise(
        lines.join(' '),
        word,
        board.center,
        calm: clear.wave,
        still: still,
      );
      final apart = (word.size.height + points.size.height) / 2;
      final below = at.dy - board.center.dy;
      if (below > -apart &&
          below < apart + EffectsController.rise * points.size.height) {
        at = Offset(at.dx, board.center.dy - apart);
      }
    }
    _effects.points(points, at);
  }

  /// The words for a clear, one line each. One line cleared is its own reward
  /// (light, sound, points); words are for more.
  List<String> _praiseWords(PlaceEvent e) => [
    if (e.lines > 1 || e.perfect) ?e.praiseIn(context.l10n),
    if (e.combo > 1) context.l10n.comboSub(e.combo),
  ];

  /// Bigger words for bigger clears.
  static double _praiseSize(PlaceEvent e) => switch (e) {
    PlaceEvent(perfect: true) => 46,
    PlaceEvent(lines: 1) => 26,
    PlaceEvent(lines: 2) => 34,
    PlaceEvent(lines: 3) => 41,
    PlaceEvent(:final lines) => 46 + 2 * (min(lines, 6) - 4),
  };

  Future<void> _trackAchievements(PlaceEvent e) async {
    await app.profile.addLifetime(lines: e.lines, gems: e.gemsCollected.length);
    final fresh = await app.profile.unlock({
      ...AchievementRules.onPlace(e, game.score),
      ...AchievementRules.fromStats(app.profile.achievementStats),
    });
    _announceAchievements(fresh);
  }

  void _announceAchievements(List<Achievement> fresh) {
    for (final a in fresh) {
      app.stats.achievement(a.id);
    }
    if (!mounted) return;
    for (final a in fresh) {
      _toast(
        context.l10n.achievementToast(
          a.titleIn(context.l10n),
          Achievement.reward,
        ),
        picture: GameIcon.trophy,
      );
    }
  }

  void _announceMissions(List<Mission> done) {
    for (final m in done) {
      app.stats.goalDone(m.type.name);
    }
    if (!mounted) return;
    for (final m in done) {
      _toast(
        context.l10n.missionToast(m.titleIn(context.l10n), m.reward),
        picture: GameIcon.target,
      );
    }
  }

  /// A short message at the bottom. Messages wait their turn, and touches go
  /// straight through them: they must never block a piece or a button.
  void _toast(String text, {GameIcon? picture, bool coin = true}) {
    _toasts.add((text, picture, coin));
    if (_toastTimer == null) _nextToast();
  }

  void _nextToast() {
    _toastTimer = null;
    if (!mounted) return;
    final wait = _toasts.isEmpty || (_hush?.isActive ?? false);
    setState(() => _toastNow = wait ? null : _toasts.removeAt(0));
    final now = _toastNow;
    if (now == null) return;
    if (now.$3) app.sound.play(Sfx.coin);
    _toastTimer = Timer(const Duration(milliseconds: 1900), _nextToast);
  }

  Widget _toastView() {
    final now = _toastNow;
    final theme = app.theme;
    final s = uiScale(context);
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: now == null
            ? const SizedBox.shrink()
            : Container(
                key: ValueKey(now),
                constraints: BoxConstraints(maxWidth: 420 * s),
                padding: EdgeInsets.symmetric(
                  horizontal: 16 * s,
                  vertical: 8 * s,
                ),
                decoration: floatingDecoration(theme, 22 * s),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (now.$2 != null) ...[
                      GameIconView(now.$2!, size: 24 * s),
                      SizedBox(width: 8 * s),
                    ],
                    Flexible(
                      child: Text(
                        now.$1,
                        style: TextStyle(
                          fontSize: 14 * s,
                          fontWeight: FontWeight.w500,
                          color: theme.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  // ----------------------------------------------------------- geometry

  RenderBox? _box(GlobalKey key) =>
      key.currentContext?.findRenderObject() as RenderBox?;

  Rect? _boardRectInStack() {
    final board = _box(_boardKey), stack = _box(_stackKey);
    if (board == null || stack == null || !board.hasSize) return null;
    final topLeft = stack.globalToLocal(board.localToGlobal(Offset.zero));
    return topLeft & board.size;
  }

  double get _boardCell {
    final board = _box(_boardKey);
    if (board == null || !board.hasSize) return 40;
    return BoardPainter.cellSize(board.size.width, game.boardSize);
  }

  Offset Function(Cell)? _cellCenterInStack() {
    final rect = _boardRectInStack();
    if (rect == null) return null;
    final cell = BoardPainter.cellSize(rect.width, game.boardSize);
    final pad = cell * BoardPainter.framePadding;
    return (c) =>
        rect.topLeft +
        Offset(pad + (c.col + 0.5) * cell, pad + (c.row + 0.5) * cell);
  }

  /// Top-left of the dragged piece, in global coordinates. The piece floats
  /// above the finger so the player can see where it will land.
  Offset _dragTopLeft(Piece piece, Offset pointer) {
    final cell = _boardCell;
    final lift = cell * 0.9;
    return pointer - Offset(piece.cols * cell / 2, piece.rows * cell + lift);
  }

  // ------------------------------------------------------------- dragging

  void _dragStart(int index, int finger, Offset pointer) {
    if (_busy || _dragIndex != null || game.tray[index] == null) return;
    app.sound.play(Sfx.pickup);
    app.lightHaptic();
    setState(() {
      _returnIndex = null;
      _dragIndex = index;
      _dragFinger = finger;
      _dragPointer = pointer;
    });
    _liftAnim.forward(from: 0);
    _updateHover();
  }

  /// Global top-left of the piece resting in tray slot [index].
  Offset? _slotTopLeft(int index) {
    final box = _box(_slotKeys[index]), piece = game.tray[index];
    if (box == null || piece == null || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero)) -
        Offset(piece.cols * _trayCell / 2, piece.rows * _trayCell / 2);
  }

  void _dragMove(int finger, Offset pointer) {
    if (_dragIndex == null || _dragFinger != finger) return;
    _dragPointer = pointer;
    _updateHover();
    _repaint.value++;
  }

  void _updateHover() {
    final index = _dragIndex, pointer = _dragPointer;
    final board = _box(_boardKey);
    if (index == null || pointer == null || board == null) return;
    final piece = game.tray[index]!;
    final cell = _boardCell;
    final pad = cell * BoardPainter.framePadding;
    final local =
        board.globalToLocal(_dragTopLeft(piece, pointer)) - Offset(pad, pad);
    final rf = local.dy / cell, cf = local.dx / cell;

    // Forgiving snap: try the nearest grid positions, closest first.
    final candidates =
        <(int, int)>{
          (rf.floor(), cf.floor()),
          (rf.floor(), cf.ceil()),
          (rf.ceil(), cf.floor()),
          (rf.ceil(), cf.ceil()),
        }.toList()..sort(
          (a, b) => (pow(a.$1 - rf, 2) + pow(a.$2 - cf, 2)).compareTo(
            pow(b.$1 - rf, 2) + pow(b.$2 - cf, 2),
          ),
        );
    int? row, col;
    for (final (r, c) in candidates) {
      if ((r - rf).abs() < 0.8 &&
          (c - cf).abs() < 0.8 &&
          game.canPlace(index, r, c)) {
        row = r;
        col = c;
        break;
      }
    }

    var preview = <Cell>{};
    if (row != null && col != null && (row != _hoverRow || col != _hoverCol)) {
      preview = Board.fromCells(
        game.boardSize,
        game.board.cells,
      ).place(piece, row, col).clearedCells;
    } else if (row != null) {
      preview = _previewClear;
    }
    _hoverRow = row;
    _hoverCol = col;
    // A tick in the hand: letting go here completes a line.
    if (preview.isNotEmpty && _previewClear.isEmpty) app.lightHaptic();
    _previewClear = preview;
    _repaint.value++;
  }

  /// The finger lifted, or the system took the touch away ([cancelled], e.g.
  /// a call, the notification shade): then the piece just goes back.
  void _dragEnd(int finger, {bool cancelled = false}) {
    final index = _dragIndex;
    if (index == null || _dragFinger != finger) return;
    final row = _hoverRow, col = _hoverCol;
    final overBoard = _isPointerOverBoard();
    final placing = !cancelled && row != null && col != null;
    if (placing && !MediaQuery.disableAnimationsOf(context)) {
      _drop = _offsetTo(row, col, game.tray[index]!, _dragPointer!);
    }
    setState(() {
      if (!placing) {
        _returnIndex = index;
        _returnFrom = _dragTopLeft(game.tray[index]!, _dragPointer!);
        _returnAnim.forward(from: 0).whenComplete(() {
          if (mounted) setState(() => _returnIndex = null);
        });
      }
      _dragIndex = null;
      _dragFinger = null;
      _dragPointer = null;
      _hoverRow = _hoverCol = null;
      _previewClear = {};
    });
    if (cancelled) return;
    if (row != null && col != null) {
      game.place(index, row, col);
    } else if (overBoard) {
      app.sound.play(Sfx.invalid);
      game.misses++;
    }
  }

  /// How far the held piece is from its place at [row], [col].
  Offset? _offsetTo(int row, int col, Piece piece, Offset pointer) {
    final board = _box(_boardKey);
    if (board == null) return null;
    final cell = _boardCell, pad = cell * BoardPainter.framePadding;
    return board.globalToLocal(_dragTopLeft(piece, pointer)) -
        Offset(pad + col * cell, pad + row * cell);
  }

  bool _isPointerOverBoard() {
    final pointer = _dragPointer, board = _box(_boardKey), index = _dragIndex;
    if (pointer == null || board == null || index == null) return false;
    final topLeft = board.globalToLocal(
      _dragTopLeft(game.tray[index]!, pointer),
    );
    return (Offset.zero & board.size).inflate(_boardCell).contains(topLeft);
  }

  // ------------------------------------------------------ game over / revive

  /// Out of moves: the board fades to grey in a gentle wave, "No more moves"
  /// appears with a soft sound, then the revive offer or the loss menu.
  Future<void> _handleGameOver() async {
    setState(() => _busy = true);
    // The last move may have cleared lines: let that finish first.
    final clear = _moment(game.lastEvent);
    if (clear > Duration.zero) await Future<void>.delayed(clear);
    if (!mounted) return;
    setState(() {
      _noMoves = true;
      _asking = false;
    });
    _effects.endPraise();
    app.sound.play(Sfx.gameover);
    app.mediumHaptic();
    _lossAnim.forward(from: 0);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (!mounted) return;

    try {
      if (await _offerRevive()) return;
    } catch (e) {
      // An ad problem must never leave the player stuck on a dead board.
      debugPrint('Revive offer: $e');
    }
    if (mounted) await _finishGame();
  }

  /// Offers one more chance for an ad. True if the game goes on.
  Future<bool> _offerRevive() async {
    game.extraRevive = app.offers.secondRevive(game);
    // A losing streak: this one is a present, no ad.
    if (!_journey &&
        game.canRevive &&
        game.revivesUsed == 0 &&
        game.movesMade >= GameState.worthKeepingMoves &&
        app.profile.freeReviveDue()) {
      await app.profile.useFreeRevive();
      if (!mounted) return false;
      setState(() => _asking = true);
      final yes = await showFreeRevive(context);
      app.stats.freeRevive(yes: yes);
      if (yes && mounted) _revive();
      return yes && mounted;
    }
    if (game.canRevive && !app.offers.ads.isReady) {
      app.stats.offerMissed(OfferPlacement.revive.name, 'no_ad');
    }
    if (game.canRevive &&
        app.offers.ads.isReady &&
        app.offers.shouldOfferRevive(game)) {
      final decision = app.offers.decide(OfferPlacement.revive, game);
      if (decision.variant == OfferVariant.calm) {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (!mounted) return false;
      }
      setState(() => _asking = true);
      final accepted = await showReviveOffer(
        context,
        variant: decision.variant,
        score: game.score,
        bestScore: game.bestBefore ?? app.profile.bestScore,
        goal: _journey ? game.goalProgress : null,
      );
      await app.offers.recordAnswer(decision, accepted: accepted);
      if (accepted) {
        final earned = await app.offers.watchAd(decision.placement.name);
        if (!mounted) return false;
        if (earned) {
          _revive();
          return true;
        }
        _toast(context.l10n.adNotFinished, coin: false);
      }
    }
    return false;
  }

  void _revive() {
    final before = game.board.cells;
    final cleared = game.revive();
    final n = game.boardSize;
    _startClear(
      Clearing(
        {for (final c in cleared) c: before[c.row * n + c.col] ?? 0},
        from: Rect.fromLTWH(n / 2 - 1, n / 2 - 1, 2, 2),
        wave: true,
      ),
      SoundService.after(3),
    );
    app.sound.play(Sfx.revive);
    app.mediumHaptic();
    _lossAnim.reverse();
    _save();
    setState(() {
      _busy = false;
      _noMoves = false;
    });
    if (game.levelComplete) _handleLevelComplete();
  }

  Future<void> _finishGame() async {
    final p = app.profile;
    app.stats.gameEnd(game, 'lost');
    if (_journey) {
      await p.failLevel(game.level!.number);
      await p.clearSavedLevel(game.level!.number);
      await _endOfGameBookkeeping();
      _coinsEarned = 0;
      _doubleDecision = null;
      if (!mounted) return;
      setState(() {
        _levelWon = false;
        _showGameOver = true;
        _busy = false;
      });
      return;
    }
    final best = game.bestBefore ?? p.bestScore;
    _newBest = game.score > best;
    await p.recordClassicResult(game.score);
    await p.submitScore(game.score);
    await p.clearSavedGame();
    _coinsEarned = Progression.coinsForGame(game.score, game.linesClearedTotal);
    await p.addCoins(_coinsEarned);
    await _endOfGameBookkeeping();
    _offerDouble();
    if (!mounted) return;
    if (_levelsReached.isNotEmpty || _newBest) _fanfare();
    setState(() {
      _showGameOver = true;
      _busy = false;
    });
    _askForReviewLater(happy: _newBest);
  }

  /// A rating request, if appropriate, once the result panel has settled.
  void _askForReviewLater({required bool happy}) {
    if (!happy) return;
    _later(
      const Duration(milliseconds: 1800),
      () => app.maybeAskForReview(happyMoment: true),
    );
  }

  /// Plays as the result panel settles.
  void _fanfare() => _later(
    const Duration(milliseconds: 900),
    () => app.sound.play(Sfx.levelup),
  );

  /// Journey: the goal was reached. Celebrate, rate with stars, pay coins.
  Future<void> _handleLevelComplete() async {
    final level = game.level!;
    setState(() => _busy = true);
    await Future<void>.delayed(
      _moment(game.lastEvent) + const Duration(milliseconds: 250),
    );
    if (!mounted) return;
    app.sound.play(Sfx.perfect);
    app.heavyHaptic();
    final board = _boardRectInStack();
    if (board != null) {
      for (var i = 0; i < 48; i++) {
        _effects.burst(
          board.center,
          app.theme.blocks[i % app.theme.blocks.length],
          count: 1,
          speed: 460,
        );
      }
    }
    _stars = level.starsFor(game.movesMade);
    app.stats.gameEnd(game, 'won', stars: _stars);
    _coinsEarned = await app.profile.completeLevel(level.number, _stars);
    await app.profile.clearSavedLevel(game.level!.number);
    _announceAchievements(await app.checkStatAchievements());
    await _endOfGameBookkeeping();
    _offerDouble();
    if (!mounted) return;
    _fanfare();
    setState(() {
      _levelWon = true;
      _showGameOver = true;
      _busy = false;
    });
    _askForReviewLater(happy: _stars == 3);
  }

  /// XP, missions and counters shared by every way a game can end.
  Future<void> _endOfGameBookkeeping() async {
    final p = app.profile;
    _levelsReached = await p.addXp(game.score);
    if (_levelsReached.isNotEmpty) app.stats.levelUp(_levelsReached.last);
    final missions = p.missions();
    final done = missions.onGameEnd(game.score);
    await p.commitMissions(done);
    _announceMissions(done);
    await p.onGameFinished(game.played);
  }

  /// Prepares the "double your coins" button of the result panel.
  void _offerDouble() {
    _doubleDecision = app.offers.decide(OfferPlacement.doubleCoins, game);
    _doubleShown = _doubleAnswered = _coinsDoubled = false;
  }

  Future<void> _nextLevel() async {
    if (!await _leaveGameOver()) return;
    if (!mounted) return;
    final next = LevelSpec.generate(game.level!.number + 1);
    Navigator.of(context).pushReplacement(gameRoute(GameScreen(level: next)));
  }

  Future<void> _doubleCoins() async {
    final decision = _doubleDecision;
    if (decision == null || _doubleAnswered) return;
    _doubleAnswered = true;
    await app.offers.recordAnswer(decision, accepted: true);
    _watchingAd = true; // "Try again" must wait for the ad
    var earned = false;
    try {
      earned = await app.offers.watchAd(decision.placement.name);
    } finally {
      _watchingAd = false;
    }
    if (earned) {
      await app.profile.addCoins(_coinsEarned);
      app.sound.play(Sfx.coin);
    }
    if (mounted) setState(() => _coinsDoubled = earned);
  }

  /// Leaving the game-over screen is a natural break, the only place an
  /// interstitial may appear (and only if the policy allows it). Returns
  /// false if the player is already leaving.
  Future<bool> _leaveGameOver() async {
    if (_leaving || _watchingAd) return false;
    _leaving = true;
    try {
      final decision = _doubleDecision;
      // Only an offer the player saw teaches the wording anything.
      if (decision != null && _doubleShown && !_doubleAnswered) {
        _doubleAnswered = true;
        await app.offers.recordAnswer(decision, accepted: false);
      }
      await app.offers.maybeShowInterstitial(justSetNewBest: _newBest);
    } catch (e) {
      // An ad or storage problem must never trap the player here.
      debugPrint('Leaving the result panel: $e');
    }
    return true;
  }

  Future<void> _playAgain() async {
    if (!await _leaveGameOver()) return;
    if (!mounted) return;
    _leaving = false;
    _startFresh();
  }

  /// A clean board with nothing left over from the last game: no effects,
  /// no held piece, no old result.
  void _startFresh() {
    _cancelSoon();
    _stopClears();
    _effects.endPraise();
    _lossAnim.value = _landAnim.value = 0;
    setState(() {
      _showGameOver = _newBest = _levelWon = _noMoves = false;
      _landing = {};
      _returnIndex = null;
      _levelsReached = [];
      _doubleDecision = null;
    });
    app.profile.onGameStarted();
    if (!_journey) _setLevel();
    game
      ..rules = app.profile.rules
      ..newGame();
    if (!_journey) game.bestBefore = app.profile.bestScore;
    app.stats.gameStart(game, saved: false);
  }

  Future<void> _goHome() async {
    if (_showGameOver && !await _leaveGameOver()) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pause() async {
    if (_busy || _showGameOver) return;
    final choice = await showPauseMenu(context);
    if (!mounted) return;
    switch (choice) {
      case PauseChoice.resume:
        break;
      case PauseChoice.restart:
        if (game.movesMade >= GameState.worthKeepingMoves) {
          final l = context.l10n;
          final yes = await confirmDiscard(
            context,
            title: _journey ? l.restartLevelTitle : l.newGameTitle,
            body: _journey ? l.restartLevelBody : l.newGameBody,
            action: l.restart,
          );
          if (!yes || !mounted) return;
        }
        if (game.movesMade > 0) app.stats.gameEnd(game, 'given_up');
        if (_journey) {
          await app.profile.clearSavedLevel(game.level!.number);
        } else {
          await app.profile.bankAbandonedGame(
            score: game.score,
            lines: game.linesClearedTotal,
          );
        }
        if (mounted) _startFresh();
      case PauseChoice.home:
        // Every move is already saved. A game without a move is not worth
        // a "Continue" button.
        if (mounted) Navigator.of(context).pop();
    }
  }

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // rebuild when the theme or settings change
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _showGameOver ? _goHome() : _pause();
      },
      child: Scaffold(
        body: ThemedBackground(
          quiet: true,
          child: SafeArea(
            child: Stack(
              key: _stackKey,
              children: [
                LayoutBuilder(builder: (context, c) => _layout(c)),
                Positioned.fill(child: EffectsLayer(controller: _effects)),
                if (_dragIndex != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([_repaint, _liftAnim]),
                        builder: (context, _) =>
                            Stack(children: [_draggedPiece()]),
                      ),
                    ),
                  ),
                if (_returnIndex != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _returnAnim,
                        builder: (context, _) =>
                            Stack(children: [_returningPiece()]),
                      ),
                    ),
                  ),
                if (_showGameOver) Positioned.fill(child: _gameOverPanel()),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 8,
                  child: Center(child: _toastView()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  (double, double)? _keptEdges;

  /// The tray reaches to the sides of the screen, where Android's "back" swipe
  /// starts. Without this a block taken there could fall back into the tray,
  /// and the pause menu would open by itself.
  void _keepEdges() {
    if (!mounted) return;
    final tray = _box(_trayKey), stack = _box(_stackKey);
    if (tray == null || stack == null) return;
    // Measured inside the screen: it may still be sliding in.
    final top =
        tray.localToGlobal(Offset.zero, ancestor: stack).dy +
        MediaQuery.paddingOf(context).top;
    final edges = (top, top + tray.size.height);
    if (edges == _keptEdges) return;
    _keptEdges = edges;
    final real = MediaQuery.devicePixelRatioOf(context);
    Phone.keepEdges(this, edges.$1 * real, edges.$2 * real);
  }

  Widget _layout(BoxConstraints c) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _keepEdges());
    final s = uiScale(context);
    final w = c.maxWidth, h = c.maxHeight;
    var topBar = 72.0 * s;
    final hint = _hintVisible ? 30.0 * s : 0.0;
    final minTray = 92.0 * s;
    // The blocks lie below the board or beside it, whichever leaves the bigger
    // board. Beside it the score needs its room too.
    final below = min(w - 24 * s, h - topBar - minTray - hint - 12 * s);
    final beside = min(min(h - 24 * s, w * 0.6), w - 238 * s);

    if (below >= beside) {
      // Portrait phone / tablet. Budget the height so everything always fits,
      // from 320x568 phones up to tablets.
      final boardSide = below.clamp(130.0, 820.0);
      final cell = BoardPainter.cellSize(boardSide, game.boardSize);
      final trayHeight = max(
        60.0,
        min(cell * 3.0, h - topBar - boardSide - hint - 12 * s),
      );
      // Tall phones have room to spare: the score grows into it.
      final spare = h - topBar - boardSide - trayHeight - hint - 12 * s;
      topBar += (spare * 0.4).clamp(0.0, 40.0 * s);
      return Column(
        children: [
          _topBar(topBar),
          const Spacer(),
          _boardArea(boardSide),
          // Pieces sit close under the board (like the genre leaders), with
          // the spare room below rather than in between.
          SizedBox(height: min(cell * 0.3, 12 * s)),
          SizedBox(
            height: trayHeight,
            width: min(w, boardSide + 48 * s),
            child: _tray(Axis.horizontal, cell),
          ),
          SizedBox(height: hint, child: _tutorialHint()),
          const Spacer(),
        ],
      );
    }

    // Landscape: tablets, foldables and large screens (Android 16 ignores
    // portrait-only locks on big screens, so this must work too).
    final boardSide = min(beside, 820.0);
    final cell = BoardPainter.cellSize(boardSide, game.boardSize);
    return Row(
      children: [
        const Spacer(),
        _boardArea(boardSide),
        SizedBox(width: 24 * s),
        SizedBox(
          width: min(w - boardSide - 48 * s, max(cell * 4.5, 190 * s)),
          child: Column(
            children: [
              _topBar(topBar),
              Expanded(child: _tray(Axis.vertical, cell)),
              if (_hintVisible)
                SizedBox(height: 30 * s, child: _tutorialHint()),
            ],
          ),
        ),
        const Spacer(),
      ],
    );
  }

  Widget _topBar(double height) {
    final theme = app.theme;
    final s = uiScale(context);
    // The points of a big clear come in along with its wave.
    final moment = _moment(game.lastEvent);
    final time = moment > Duration.zero
        ? moment
        : const Duration(milliseconds: 450);
    final bar = Padding(
      padding: EdgeInsets.symmetric(horizontal: 12 * s),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.pause_rounded,
            label: context.l10n.pause,
            onPressed: _pause,
          ),
          SizedBox(width: 8 * s),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CountUp(
                    game.score,
                    key: _scoreKey,
                    time: time,
                    style: TextStyle(
                      fontSize: height * 0.58,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                  if (_journey)
                    _goalChip(time)
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GameIconView(GameIcon.trophy, size: 19 * s),
                        SizedBox(width: 4 * s),
                        if (_beatBest && game.bestBefore! > 0)
                          Text(
                            context.l10n.newBest,
                            style: TextStyle(
                              fontSize: 16 * s,
                              fontWeight: FontWeight.w700,
                              color: theme.text,
                            ),
                          )
                        else
                          Text(
                            '${max(app.profile.bestScore, game.score)}',
                            style: TextStyle(
                              fontSize: 16 * s,
                              fontWeight: FontWeight.w700,
                              color: theme.text,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          SizedBox(width: 8 * s),
          SizedBox(
            width: 48 * s,
            child: game.combo >= 2
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '×${game.combo}',
                        style: TextStyle(
                          fontSize: 23 * s,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                      SizedBox(height: 3 * s),
                      // Moves left to clear a line and keep the combo.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < GameState.comboGraceMoves; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: EdgeInsets.symmetric(horizontal: 1.5 * s),
                              width: 6 * s,
                              height: 6 * s,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: theme.text.withValues(
                                  alpha: i < game.comboMovesLeft ? 1 : 0.22,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  )
                : null,
          ),
        ],
      ),
    );
    // A fixed size and its own layer: while the score counts, only the bar is
    // laid out and painted again, not the whole page.
    return SizedBox(
      width: double.infinity,
      height: height,
      child: RepaintBoundary(child: bar),
    );
  }

  /// Journey goal: "Level 7 · 120/300" or "Level 9 · 💎 2/6" with a bar that
  /// fills up in [time].
  Widget _goalChip(Duration time) {
    final level = game.level!;
    final theme = app.theme;
    final s = uiScale(context);
    final gems = level.goal == LevelGoal.gems;
    final done = gems ? game.gemsCollected : min(game.score, level.target);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${context.l10n.levelLabel(level.number)}  ·  ',
              style: TextStyle(
                fontSize: 15 * s,
                fontWeight: FontWeight.w700,
                color: theme.text,
              ),
            ),
            if (gems) ...[
              GameIconView(GameIcon.gem, size: 18 * s),
              SizedBox(width: 4 * s),
            ],
            Text(
              '$done / ${level.target}',
              style: TextStyle(
                fontSize: 15 * s,
                fontWeight: FontWeight.w700,
                color: theme.text,
              ),
            ),
          ],
        ),
        SizedBox(height: 4 * s),
        TweenAnimationBuilder<double>(
          tween: Tween(end: game.goalProgress),
          duration: time,
          curve: Curves.easeOutCubic,
          builder: (context, v, _) =>
              SoftProgress(value: v, width: 150 * s, height: 9 * s),
        ),
      ],
    );
  }

  BoardVisuals _visuals() {
    final hoverPiece = _dragIndex == null ? null : game.tray[_dragIndex!];
    final ghost = <Cell>{
      if (hoverPiece != null && _hoverRow != null)
        for (final c in hoverPiece.cells)
          Cell(_hoverRow! + c.row, _hoverCol! + c.col),
    };
    return BoardVisuals(
      ghost: ghost,
      ghostColor: ghost.isEmpty ? null : hoverPiece!.colorIndex,
      previewClear: ghost.isEmpty ? const {} : _previewClear,
      clears: _clears.keys,
      landing: _landing,
      landingFrom: _landingFrom,
      landProgress: _landAnim.isAnimating ? _landAnim.value : 1,
      gems: game.gems,
      lossProgress: _lossAnim.value,
    );
  }

  Widget _boardArea(double side) {
    final theme = app.theme;
    final s = uiScale(context);
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                BoardPainter.cornerRadius(side, game.boardSize),
              ),
              boxShadow: [
                BoxShadow(
                  color: theme.shade.withValues(alpha: theme.dark ? 0.5 : 0.15),
                  blurRadius: 26 * s,
                  offset: Offset(0, side * 0.032),
                ),
                BoxShadow(
                  color: theme.cardEdge,
                  offset: Offset(0, side * 0.013),
                ),
              ],
            ),
            child: RepaintBoundary(
              child: CustomPaint(
                key: _boardKey,
                size: Size.square(side),
                painter: BoardPainter(
                  board: game.board,
                  theme: app.theme,
                  dpr: MediaQuery.devicePixelRatioOf(context),
                  visualsOf: _visuals,
                  repaint: Listenable.merge([_landAnim, _lossAnim, _repaint]),
                ),
              ),
            ),
          ),
          if (_noMoves && !_showGameOver)
            AnimatedOpacity(
              opacity: _asking ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: _NoMovesBanner(theme: theme, fontSize: 28 * s),
            ),
        ],
      ),
    );
  }

  Widget _tray(Axis axis, double boardCell) {
    return LayoutBuilder(
      key: _trayKey,
      builder: (context, c) {
        final slots = GameState.traySize;
        final slotW = axis == Axis.horizontal ? c.maxWidth / slots : c.maxWidth;
        final slotH = axis == Axis.horizontal
            ? c.maxHeight
            : c.maxHeight / slots;
        final trayCell = min(boardCell * 0.62, min(slotW, slotH) / 5.15);
        _trayCell = trayCell;
        final children = [
          for (var i = 0; i < slots; i++)
            SizedBox(
              width: slotW,
              height: slotH,
              child: _traySlot(i, trayCell),
            ),
        ];
        return axis == Axis.horizontal
            ? Row(children: children)
            : Column(children: children);
      },
    );
  }

  Widget _traySlot(int index, double trayCell) {
    final piece = game.tray[index];
    final away = _dragIndex == index || _returnIndex == index;
    final fits = piece != null && game.board.fitsAnywhere(piece);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _dragStart(index, e.pointer, e.position),
      onPointerMove: (e) => _dragMove(e.pointer, e.position),
      onPointerUp: (e) => _dragEnd(e.pointer),
      onPointerCancel: (e) => _dragEnd(e.pointer, cancelled: true),
      child: Center(
        key: _slotKeys[index],
        child: piece == null
            ? const SizedBox.shrink()
            // A new piece pops in softly, one slot after the other. It stays
            // in the tree while held, so it doesn't pop again on return.
            : TweenAnimationBuilder<double>(
                key: ObjectKey(piece),
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 220 + index * 60),
                curve: Interval(index * 0.15, 1, curve: Curves.easeOutBack),
                builder: (context, v, child) => Transform.scale(
                  scale: 0.6 + 0.4 * v,
                  child: Opacity(
                    opacity: away ? 0 : v.clamp(0.0, 1.0),
                    child: child,
                  ),
                ),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: fits ? 1 : 0.4,
                  child: PieceArt(
                    cells: [for (final c in piece.cells) (c.row, c.col)],
                    color: app.theme.blocks[piece.colorIndex],
                    cellSize: trayCell,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _draggedPiece() {
    final piece = game.tray[_dragIndex!];
    final pointer = _dragPointer;
    final stack = _box(_stackKey);
    if (piece == null || pointer == null || stack == null) {
      return const SizedBox.shrink();
    }
    final held = _dragTopLeft(piece, pointer);
    final t = Curves.easeOut.transform(_liftAnim.value);
    return _floatingPiece(
      piece,
      Offset.lerp(_slotTopLeft(_dragIndex!) ?? held, held, t)!,
      t,
    );
  }

  Widget _returningPiece() {
    final piece = game.tray[_returnIndex!];
    final slot = _slotTopLeft(_returnIndex!), from = _returnFrom;
    if (piece == null || slot == null || from == null) {
      return const SizedBox.shrink();
    }
    final t = Curves.easeOutCubic.transform(_returnAnim.value);
    return _floatingPiece(piece, Offset.lerp(from, slot, t)!, 1 - t);
  }

  /// [size] 0 = as small as in the tray, 1 = as big as on the board.
  Widget _floatingPiece(Piece piece, Offset globalTopLeft, double size) {
    final topLeft = _box(_stackKey)!.globalToLocal(globalTopLeft);
    final cell = _boardCell, small = _trayCell / cell;
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: Transform.scale(
        alignment: Alignment.topLeft,
        scale: small + (1 - small) * size,
        child: PieceArt(
          cells: [for (final c in piece.cells) (c.row, c.col)],
          color: app.theme.blocks[piece.colorIndex],
          cellSize: cell,
          lift: 1 + size,
        ),
      ),
    );
  }

  /// Draws every block and spark this screen needs during the first frames, a
  /// few per frame, so the first clears and drags never stutter on slow phones.
  Future<void> _prewarm() async {
    if (_prewarmed || !mounted) return;
    _prewarmed = true;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final sizes = {_boardCell, if (_trayCell > 0) _trayCell};
    var n = 0;
    for (final color in app.theme.blocks) {
      EffectsLayer.prewarm(color);
      for (var joins = 0; joins < 16; joins++) {
        for (final size in sizes) {
          BlockArt.image(color, size, dpr, joins);
          if (++n % 12 == 0) {
            await WidgetsBinding.instance.endOfFrame;
            if (!mounted) return;
          }
        }
      }
    }
  }

  bool get _hintVisible =>
      !app.profile.tutorialDone && game.movesMade == 0 && !_showGameOver;

  Widget _tutorialHint() {
    if (!_hintVisible) return const SizedBox.shrink();
    final s = uiScale(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1),
      duration: const Duration(milliseconds: 900),
      builder: (context, v, child) => Opacity(opacity: v, child: child),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          context.l10n.dragHint,
          style: TextStyle(
            fontSize: 17 * s,
            color: app.theme.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _gameOverPanel() {
    final theme = app.theme;
    final s = uiScale(context);
    final decision = _doubleDecision;
    // AdMob policy: say that an ad plays and what it gives, before it plays.
    final l = context.l10n;
    final doubleLabel = switch (decision?.variant) {
      OfferVariant.progress => l.doubleCoinsProgress(_coinsEarned),
      OfferVariant.calm => l.doubleCoinsCalm,
      _ => l.doubleCoinsQuick,
    };
    return ColoredBox(
      color: theme.scrim,
      child: SettlesFirst(
        child: PopupRoom(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.85, end: 1),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: PopCard(
              title: _journey && _levelWon
                  ? l.levelComplete(game.level!.number)
                  : l.noMoreMoves,
              picture: _newBest ? GameIcon.trophy : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_journey)
                    ..._levelResultHeader(s)
                  else ...[
                    Text(
                      _newBest ? l.newBest : l.wellPlayed,
                      style: TextStyle(
                        fontSize: 15 * s,
                        fontWeight: _newBest
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: _newBest
                            ? readableOn(theme.accent, theme.card)
                            : theme.textSoft,
                      ),
                    ),
                    SizedBox(height: 6 * s),
                    CountUp(
                      game.score,
                      from: 0,
                      time: const Duration(milliseconds: 900),
                      style: TextStyle(
                        fontSize: 64 * s,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: readableOn(theme.accent, theme.card),
                      ),
                    ),
                    SizedBox(height: 8 * s),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6 * s,
                      runSpacing: 6 * s,
                      children: [
                        for (final fact in [
                          if (!_newBest) l.summaryBest(app.profile.bestScore),
                          l.summaryLines(game.linesClearedTotal),
                          if (game.maxCombo >= 2) l.summaryCombo(game.maxCombo),
                        ])
                          TintBox(
                            child: Text(
                              fact,
                              style: TextStyle(
                                fontSize: 14 * s,
                                fontWeight: FontWeight.w500,
                                color: theme.text,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  SizedBox(height: 14 * s),
                  if (!_journey || _levelWon)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GameIconView(GameIcon.coin, size: 32 * s),
                        SizedBox(width: 6 * s),
                        Text(
                          '+${_coinsDoubled ? _coinsEarned * 2 : _coinsEarned}',
                          style: TextStyle(
                            fontSize: 22 * s,
                            fontWeight: FontWeight.w800,
                            color: theme.text,
                          ),
                        ),
                      ],
                    ),
                  if (_levelsReached.isNotEmpty) ...[
                    SizedBox(height: 6 * s),
                    Text(
                      l.levelUpLine(
                        _levelsReached.last,
                        _levelsReached
                            .map(Progression.levelUpReward)
                            .reduce((a, b) => a + b),
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15 * s,
                        fontWeight: FontWeight.w700,
                        color: readableOn(theme.accent, theme.card),
                      ),
                    ),
                  ],
                  SizedBox(height: 18 * s),
                  // The ad may arrive while the panel is open.
                  if (_doubleDecision != null)
                    ListenableBuilder(
                      listenable: app.offers.ads.changes,
                      builder: (context, _) {
                        if (_doubleAnswered || !app.offers.ads.isReady) {
                          return const SizedBox.shrink();
                        }
                        _doubleShown = true;
                        return Padding(
                          padding: EdgeInsets.only(bottom: 12 * s),
                          child: SizedBox(
                            width: double.infinity,
                            child: SoftButton(
                              label: doubleLabel,
                              kind: ButtonKind.reward,
                              large: true,
                              onPressed: _doubleCoins,
                            ),
                          ),
                        );
                      },
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: _journey && _levelWon
                        ? SoftButton(
                            label: l.nextLevel,
                            icon: Icons.arrow_forward_rounded,
                            large: true,
                            onPressed: _nextLevel,
                          )
                        : SoftButton(
                            label: l.tryAgain,
                            icon: Icons.replay_rounded,
                            large: true,
                            onPressed: _playAgain,
                          ),
                  ),
                  SizedBox(height: 4 * s),
                  QuietButton(
                    label: _journey ? l.map : l.home,
                    icon: _journey ? Icons.map_rounded : Icons.home_rounded,
                    onPressed: _goHome,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _levelResultHeader(double s) {
    final theme = app.theme;
    final level = game.level!;
    return [
      if (_levelWon)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 400 + i * 250),
                curve: Curves.elasticOut,
                builder: (context, v, _) => Transform.scale(
                  scale: i < _stars ? v : 1,
                  child: GameIconView(
                    i < _stars ? GameIcon.star : GameIcon.starEmpty,
                    size: (i == 1 ? 76 : 58) * s,
                  ),
                ),
              ),
          ],
        )
      else
        Text(
          '${context.l10n.noPiecesFit}\n'
          '${context.l10n.goalProgress(level.goalTextIn(context.l10n), (game.goalProgress * 100).round())}',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15 * s,
            color: theme.textSoft,
            height: 1.35,
          ),
        ),
      if (_levelWon && app.profile.journeyWinStreak > 1) ...[
        SizedBox(height: 6 * s),
        Text(
          context.l10n.winStreakBonus(app.profile.journeyWinStreak),
          style: TextStyle(
            fontSize: 14 * s,
            fontWeight: FontWeight.w700,
            color: readableOn(theme.accent, theme.card),
          ),
        ),
      ],
    ];
  }
}

/// "No more moves" banner that fades and drops in over the greyed board.
class _NoMovesBanner extends StatelessWidget {
  const _NoMovesBanner({required this.theme, required this.fontSize});
  final GameTheme theme;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutBack,
        builder: (context, v, child) => Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - v) * -24),
            child: child,
          ),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: fontSize * 0.8,
            vertical: fontSize * 0.45,
          ),
          decoration: floatingDecoration(theme, fontSize),
          child: Text(
            context.l10n.noMoreMoves,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
        ),
      ),
    );
  }
}

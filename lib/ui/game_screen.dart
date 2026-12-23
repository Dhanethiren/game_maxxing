import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../audio/sound_service.dart';
import '../game/board.dart';
import '../game/game_state.dart';
import '../game/level.dart';
import '../game/piece.dart';
import '../l10n/l10n.dart';
import '../services/reward_offers.dart';
import '../services/achievements.dart';
import '../services/progression.dart';
import 'block_face.dart';
import 'block_painter.dart';
import 'board_painter.dart';
import 'dialogs.dart';
import 'game_icons.dart';
import 'effects.dart';
import 'widgets.dart';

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
  late final _clearAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  late final _settleAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  late final _shakeAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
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
  final _scoreKey = GlobalKey();

  /// Bumped on every drag move so only the board and the floating piece
  /// repaint (not the whole screen): keeps dragging smooth.
  final _repaint = ValueNotifier<int>(0);
  List<int> _sweepRows = [], _sweepCols = [];
  bool _noMoves = false;
  double _trayCell = 0;
  bool _prewarmed = false;
  Timer? _reviewTimer;
  Map<Cell, int> _clearing = {};
  Set<Cell> _clearedFaces = const {};

  // The faces on the board blink and glance around by themselves.
  final _random = Random();
  Timer? _lifeTimer;
  Set<Cell> _blinking = const {};
  Map<Cell, Offset> _glances = const {};
  Cell? _clearOrigin;
  Set<Cell> _settling = {};
  double _shakeAmp = 0;
  PlaceEvent? _praise;
  int _lastEventId = 0;

  // Game over.
  bool _busy = false;
  bool _showGameOver = false;
  bool _newBest = false;
  int _coinsEarned = 0;
  bool _coinsDoubled = false;
  List<int> _levelsReached = [];
  OfferDecision? _doubleDecision;
  bool _doubleAnswered = false;
  bool _watchingAd = false;

  /// Set while leaving the result panel, so a double tap can't act twice
  /// (it could close the home screen too, or skip a level).
  bool _leaving = false;

  // Messages: text, icon, whether it plays the coin sound.
  final _toasts = <(String, IconData?, bool)>[];
  (String, IconData?, bool)? _toastNow;
  Timer? _toastTimer;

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
        GameState();
    if (!_journey && widget.game == null) game.assist = app.profile.assistLevel;
    if (!_journey) game.bestBefore ??= app.profile.bestScore;
    _lastEventId = game.lastEvent?.id ?? 0;
    game.addListener(_onGameChanged);
    app.profile.onGameStarted();
    _live();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prewarm());
    if (game.levelComplete) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleLevelComplete(),
      );
    } else if (game.isGameOver) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleGameOver());
    }
  }

  GameState _newLevel() => GameState(level: widget.level);

  /// This level as the player left it, if it is the one that was saved.
  GameState? _savedLevel() {
    final saved = GameState.fromJson(
      app.profile.savedLevel(widget.level!.number),
    );
    return saved?.level?.number == widget.level!.number ? saved : null;
  }

  @override
  void dispose() {
    game.removeListener(_onGameChanged);
    _clearAnim.dispose();
    _settleAnim.dispose();
    _shakeAnim.dispose();
    _lossAnim.dispose();
    _liftAnim.dispose();
    _returnAnim.dispose();
    _reviewTimer?.cancel();
    _lifeTimer?.cancel();
    _toastTimer?.cancel();
    _repaint.dispose();
    _effects.dispose();
    super.dispose();
  }

  /// Every second or two a few faces blink or look somewhere else. Nothing is
  /// redrawn in between.
  void _live() {
    _lifeTimer = Timer(
      Duration(
        milliseconds: _blinking.isEmpty ? 700 + _random.nextInt(1300) : 130,
      ),
      () {
        final playing =
            TickerMode.valuesOf(context).enabled &&
            _dragIndex == null &&
            !_noMoves &&
            !_showGameOver;
        final faces = game.faces.toList()..shuffle(_random);
        if (_blinking.isNotEmpty) {
          _blinking = const {};
          _repaint.value++;
        } else if (playing && faces.isNotEmpty) {
          if (_random.nextDouble() < 0.6) {
            _blinking = faces.take(1 + faces.length ~/ 6).toSet();
          } else {
            _glances = {
              for (final cell in faces.take(1 + faces.length ~/ 4))
                cell: Offset.fromDirection(_random.nextDouble() * 2 * pi, 0.9),
            };
          }
          _repaint.value++;
        }
        _live();
      },
    );
  }

  /// Centre of the held piece in the board's coordinates: what faces watch.
  Offset? _heldCentre(Piece? piece) {
    final pointer = _dragPointer, board = _box(_boardKey);
    if (piece == null || pointer == null || board == null) return null;
    return board.globalToLocal(
      _dragTopLeft(piece, pointer) +
          Offset(piece.cols / 2, piece.rows / 2) * _boardCell,
    );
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
    app.lightHaptic();
    _settling = e.placedCells;
    _settleAnim.forward(from: 0);

    if (e.lines > 0) {
      final cleared = e.clearedColors.keys.toSet();
      final n = game.boardSize;
      _sweepRows = [
        for (var r = 0; r < n; r++)
          if (List.generate(
            n,
            (c) => cleared.contains(Cell(r, c)),
          ).every((x) => x))
            r,
      ];
      _sweepCols = [
        for (var c = 0; c < n; c++)
          if (List.generate(
            n,
            (r) => cleared.contains(Cell(r, c)),
          ).every((x) => x))
            c,
      ];
      _clearing = e.clearedColors;
      _clearedFaces = e.clearedFaces;
      _clearOrigin = e.origin;
      _clearAnim.forward(from: 0);
      app.sound.clear(lines: e.lines, combo: e.combo, perfect: e.perfect);
      if (e.perfect) app.sound.play(Sfx.perfect);
      // Feel grows with the moment: a firmer tap from 3 lines at once.
      if (e.perfect || e.lines >= 3) {
        app.heavyHaptic();
      } else {
        app.mediumHaptic();
      }
      _praise = e;
      if (e.lines >= 2 || e.perfect) {
        _shakeAmp = e.perfect ? 7 : min(3.0 + (e.lines - 2) * 1.5, 7);
        _shakeAnim.forward(from: 0);
      }
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _spawnClearEffects(e),
      );
    }

    final missions = app.profile.missions();
    final done = [...missions.onPlace(e), ...missions.onScore(game.score)];
    app.profile.commitMissions(done);
    _announceMissions(done);

    if (e.gemsCollected.isNotEmpty) {
      app.sound.play(Sfx.coin);
      WidgetsBinding.instance.addPostFrameCallback((_) => _spawnGemEffects(e));
    }

    _trackAchievements(e);

    if (!app.profile.tutorialDone) app.profile.setTutorialDone();
    _save();
    if (!_journey) _trackBest(e);
  }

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
    // Just after the landing or clear sound, so both can be heard.
    Future<void>.delayed(const Duration(milliseconds: 420), () {
      if (!mounted) return;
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

  void _spawnClearEffects(PlaceEvent e) {
    final cellCenter = _cellCenterInStack();
    if (cellCenter == null) return;
    final theme = app.theme;
    final perCell = e.clearedColors.length > 14 ? 2 : 3;
    var sum = Offset.zero;
    for (final MapEntry(key: cell, value: color) in e.clearedColors.entries) {
      final center = cellCenter(cell);
      sum += center;
      _effects.burst(center, theme.blocks[color], count: perCell);
    }
    if (e.perfect) {
      final board = _boardRectInStack();
      if (board != null) {
        for (var i = 0; i < 36; i++) {
          _effects.burst(
            board.center,
            theme.blocks[i % theme.blocks.length],
            count: 1,
            speed: 420,
          );
        }
      }
    }
    final centroid = sum / e.clearedColors.length.toDouble();
    _effects.floatText(
      '+${e.points}',
      centroid,
      theme.accent,
      26 * uiScale(context),
    );
  }

  Future<void> _trackAchievements(PlaceEvent e) async {
    await app.profile.addLifetime(lines: e.lines, gems: e.gemsCollected.length);
    final fresh = await app.profile.unlock({
      ...AchievementRules.onPlace(e, game.score),
      ...AchievementRules.fromStats(app.profile.achievementStats),
    });
    _announceAchievements(fresh);
  }

  void _announceAchievements(List<Achievement> fresh) {
    if (!mounted) return;
    for (final a in fresh) {
      _toast(
        context.l10n.achievementToast(
          a.titleIn(context.l10n),
          Achievement.reward,
        ),
        icon: Icons.emoji_events_rounded,
      );
    }
  }

  void _announceMissions(List<Mission> done) {
    if (!mounted) return;
    for (final m in done) {
      _toast(
        context.l10n.missionToast(m.titleIn(context.l10n), m.reward),
        icon: Icons.flag_rounded,
      );
    }
  }

  /// A short message at the bottom. Messages wait their turn, and touches go
  /// straight through them: they must never block a piece or a button.
  void _toast(String text, {IconData? icon, bool coin = true}) {
    _toasts.add((text, icon, coin));
    if (_toastTimer == null) _nextToast();
  }

  void _nextToast() {
    _toastTimer = null;
    if (!mounted) return;
    setState(() => _toastNow = _toasts.isEmpty ? null : _toasts.removeAt(0));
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
                  vertical: 9 * s,
                ),
                decoration: BoxDecoration(
                  color: theme.text.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(22 * s),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (now.$2 != null) ...[
                      Icon(
                        now.$2,
                        size: 18 * s,
                        color: theme.dark
                            ? theme.backgroundTop
                            : const Color(0xFFF2C14E),
                      ),
                      SizedBox(width: 8 * s),
                    ],
                    Flexible(
                      child: Text(
                        now.$1,
                        style: TextStyle(
                          fontSize: 14 * s,
                          fontWeight: FontWeight.w600,
                          color: theme.dark
                              ? theme.backgroundTop
                              : Colors.white,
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
    }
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
    setState(() {
      _busy = true;
      _noMoves = true;
    });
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
    if (game.canRevive &&
        app.offers.ads.isReady &&
        app.offers.shouldOfferRevive(game)) {
      final decision = app.offers.decide(OfferPlacement.revive, game);
      if (decision.variant == OfferVariant.calm) {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (!mounted) return false;
      }
      final accepted = await showReviveOffer(
        context,
        variant: decision.variant,
        score: game.score,
        bestScore: game.bestBefore ?? app.profile.bestScore,
      );
      await app.offers.recordAnswer(decision, accepted: accepted);
      if (accepted) {
        final earned = await app.offers.watchAd();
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
    _clearing = {
      for (final c in cleared) c: before[c.row * game.boardSize + c.col] ?? 0,
    };
    _clearOrigin = Cell(game.boardSize ~/ 2, game.boardSize ~/ 2);
    _sweepRows = _sweepCols = const []; // not the last clear's light bands
    _clearAnim.forward(from: 0);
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
    if (_journey) {
      await p.failLevel(game.level!.number);
      await p.clearSavedLevel(game.level!.number);
      await _endOfGameBookkeeping(saveScore: false);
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
    await p.submitScore(game.score);
    await p.clearSavedGame();
    await p.recordClassicResult(game.score, best: best);
    _coinsEarned = Progression.coinsForGame(game.score, game.linesClearedTotal);
    await p.addCoins(_coinsEarned);
    _levelsReached = await p.addXp(game.score);
    final missions = p.missions();
    final done = missions.onGameEnd(game.score);
    await p.commitMissions(done);
    _announceMissions(done);
    await p.onGameFinished();
    _doubleDecision = app.offers.decide(OfferPlacement.doubleCoins, game);
    _doubleAnswered = false;
    _coinsDoubled = false;
    if (_levelsReached.isNotEmpty || _newBest) {
      Future<void>.delayed(
        const Duration(milliseconds: 900),
        () => app.sound.play(Sfx.levelup),
      );
    }
    if (!mounted) return;
    setState(() {
      _showGameOver = true;
      _busy = false;
    });
    _askForReviewLater(happy: _newBest);
  }

  /// A rating request, if appropriate, once the result panel has settled.
  void _askForReviewLater({required bool happy}) {
    if (!happy) return;
    _reviewTimer?.cancel();
    _reviewTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _showGameOver) {
        app.maybeAskForReview(happyMoment: true);
      }
    });
  }

  /// Journey: the goal was reached. Celebrate, rate with stars, pay coins.
  Future<void> _handleLevelComplete() async {
    final level = game.level!;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 700));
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
    _coinsEarned = await app.profile.completeLevel(level.number, _stars);
    await app.profile.clearSavedLevel(game.level!.number);
    _announceAchievements(await app.checkStatAchievements());
    await _endOfGameBookkeeping(saveScore: false);
    _doubleDecision = app.offers.decide(OfferPlacement.doubleCoins, game);
    _doubleAnswered = false;
    _coinsDoubled = false;
    Future<void>.delayed(
      const Duration(milliseconds: 900),
      () => app.sound.play(Sfx.levelup),
    );
    if (!mounted) return;
    setState(() {
      _levelWon = true;
      _showGameOver = true;
      _busy = false;
    });
    _askForReviewLater(happy: _stars == 3);
  }

  /// XP, missions and counters shared by every way a game can end.
  Future<void> _endOfGameBookkeeping({required bool saveScore}) async {
    final p = app.profile;
    _levelsReached = await p.addXp(game.score);
    final missions = p.missions();
    final done = missions.onGameEnd(game.score);
    await p.commitMissions(done);
    _announceMissions(done);
    await p.onGameFinished();
  }

  Future<void> _nextLevel() async {
    if (!await _leaveGameOver()) return;
    if (!mounted) return;
    final next = LevelSpec.generate(game.level!.number + 1);
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => GameScreen(level: next),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  Future<void> _doubleCoins() async {
    final decision = _doubleDecision;
    if (decision == null || _doubleAnswered) return;
    _doubleAnswered = true;
    await app.offers.recordAnswer(decision, accepted: true);
    _watchingAd = true; // "Try again" must wait for the ad
    var earned = false;
    try {
      earned = await app.offers.watchAd();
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
      if (decision != null && !_doubleAnswered && app.offers.ads.isReady) {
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
    _reviewTimer?.cancel();
    for (final a in [_lossAnim, _clearAnim, _settleAnim, _shakeAnim]) {
      a.value = 0;
    }
    setState(() {
      _showGameOver = _newBest = _levelWon = _noMoves = false;
      _praise = null;
      _clearing = {};
      _settling = {};
      _sweepRows = _sweepCols = const [];
      _returnIndex = null;
      _levelsReached = [];
      _doubleDecision = null;
    });
    app.profile.onGameStarted();
    if (!_journey) game.assist = app.profile.assistLevel;
    game.newGame();
    if (!_journey) game.bestBefore = app.profile.bestScore;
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

  Widget _layout(BoxConstraints c) {
    final s = uiScale(context);
    final w = c.maxWidth, h = c.maxHeight;
    final topBar = 72.0 * s;
    final wide = w > h * 0.95;

    // Only the board shakes, driven by its own AnimatedBuilder.
    Widget shaking(Widget board) => AnimatedBuilder(
      animation: _shakeAnim,
      builder: (context, child) => Transform.translate(
        offset: _shakeAnim.isAnimating
            ? Offset(
                sin(_shakeAnim.value * pi * 10) *
                    _shakeAmp *
                    (1 - _shakeAnim.value),
                0,
              )
            : Offset.zero,
        child: child,
      ),
      child: board,
    );

    if (!wide) {
      // Portrait phone / tablet. Budget the height so everything always fits,
      // from 320x568 phones up to tablets.
      final hint = _hintVisible ? 30.0 * s : 0.0;
      final minTray = 92.0 * s;
      final boardSide = max(
        160.0,
        min(min(w - 24 * s, h - topBar - minTray - hint - 12 * s), 820.0),
      );
      final cell = BoardPainter.cellSize(boardSide, game.boardSize);
      final trayHeight = max(
        60.0,
        min(cell * 3.0, h - topBar - boardSide - hint - 12 * s),
      );
      return Column(
        children: [
          SizedBox(height: topBar, child: _topBar()),
          const Spacer(),
          shaking(_boardArea(boardSide)),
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
    final boardSide = min(min(h - 24 * s, w * 0.6), 820.0);
    final cell = BoardPainter.cellSize(boardSide, game.boardSize);
    return Row(
      children: [
        const Spacer(),
        shaking(_boardArea(boardSide)),
        SizedBox(width: 24 * s),
        SizedBox(
          width: min(w - boardSide - 48 * s, cell * 4.5),
          child: Column(
            children: [
              SizedBox(height: topBar, child: _topBar()),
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

  Widget _topBar() {
    final theme = app.theme;
    final s = uiScale(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12 * s),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.pause_rounded,
            tooltip: context.l10n.pause,
            onPressed: _pause,
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TweenAnimationBuilder<double>(
                    key: _scoreKey,
                    tween: Tween(end: game.score.toDouble()),
                    duration: const Duration(milliseconds: 450),
                    builder: (context, v, _) => Text(
                      '${v.round()}',
                      style: TextStyle(
                        fontSize: 42 * s,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                  if (_journey)
                    _goalChip()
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
  }

  /// Journey goal: "Level 7 · 120/300" or "Level 9 · 💎 2/6" with a bar.
  Widget _goalChip() {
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
              CustomPaint(
                size: Size.square(16 * s),
                painter: _GemIconPainter(),
              ),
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
          duration: const Duration(milliseconds: 400),
          builder: (context, v, _) => SoftProgress(
            value: v,
            width: 150 * s,
            height: 9 * s,
            color: gems ? const Color(0xFF1E9BE0) : ActionColor.play,
          ),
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
      clearing: _clearing,
      clearOrigin: _clearOrigin,
      clearProgress: _clearAnim.isAnimating ? _clearAnim.value : 1,
      settling: _settling,
      settleProgress: _settleAnim.isAnimating ? _settleAnim.value : 1,
      gems: game.gems,
      faces: game.faces,
      clearedFaces: _clearedFaces,
      blinking: _blinking,
      glances: _glances,
      watch: _heldCentre(hoverPiece),
      sweepRows: _sweepRows,
      sweepCols: _sweepCols,
      lossProgress: _lossAnim.value,
    );
  }

  Widget _boardArea(double side) {
    final praise = _praise;
    final s = uiScale(context);
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(side * 0.048),
              boxShadow: [
                BoxShadow(
                  color: shiftColor(app.theme.board, -0.3),
                  offset: Offset(0, side * 0.016),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 20,
                  offset: Offset(0, side * 0.035),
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
                  repaint: Listenable.merge([
                    _clearAnim,
                    _settleAnim,
                    _lossAnim,
                    _repaint,
                  ]),
                ),
              ),
            ),
          ),
          if (praise?.praiseIn(context.l10n) != null && !_noMoves)
            PraiseBanner(
              key: ValueKey(praise!.id),
              text: praise.praiseIn(context.l10n)!,
              sub: praise.combo >= 2
                  ? context.l10n.comboSub(praise.combo)
                  : null,
              color: praise.lines >= 3 || praise.perfect
                  ? const Color(0xFFFFD23C)
                  : Colors.white,
              outline: app.theme.ink,
              // Bigger words for bigger clears: 4 lines and up grow to 40.
              fontSize:
                  (praise.perfect
                          ? 40
                          : 34 + 2 * (praise.lines - 3).clamp(0, 3))
                      .toDouble() *
                  s,
            ),
          if (_noMoves && !_showGameOver)
            _NoMovesBanner(
              color: app.theme.text,
              background: app.theme.card.withValues(alpha: 0.94),
              fontSize: 32 * s,
            ),
        ],
      ),
    );
  }

  Widget _tray(Axis axis, double boardCell) {
    return LayoutBuilder(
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
                  child: Living(
                    offset: index,
                    builder: (_, closed, gaze) => PieceArt(
                      cells: [for (final c in piece.cells) (c.row, c.col)],
                      color: app.theme.blocks[piece.colorIndex],
                      cellSize: trayCell,
                      face: (piece.faceCell.row, piece.faceCell.col),
                      look: piece.colorIndex,
                      mood: closed
                          ? FaceMood.blink
                          : fits
                          ? FaceMood.awake
                          : FaceMood.sad,
                      gaze: gaze,
                    ),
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
      opacity: _hoverRow == null ? 0.85 : 1,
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
  Widget _floatingPiece(
    Piece piece,
    Offset globalTopLeft,
    double size, {
    double opacity = 1,
  }) {
    final topLeft = _box(_stackKey)!.globalToLocal(globalTopLeft);
    final cell = _boardCell, small = _trayCell / cell;
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: Transform.scale(
        alignment: Alignment.topLeft,
        scale: small + (1 - small) * size,
        child: Opacity(
          opacity: opacity,
          child: PieceArt(
            cells: [for (final c in piece.cells) (c.row, c.col)],
            color: app.theme.blocks[piece.colorIndex],
            cellSize: cell,
            lift: 2,
            face: (piece.faceCell.row, piece.faceCell.col),
            look: piece.colorIndex,
            // Delighted when it is about to clear a line.
            mood: _dragIndex != null && _previewClear.isNotEmpty
                ? FaceMood.joy
                : FaceMood.awake,
          ),
        ),
      ),
    );
  }

  /// Draws every tile image this screen needs during the first frames, a few
  /// per frame, so the first clears and drags never stutter on slow phones.
  Future<void> _prewarm() async {
    if (_prewarmed || !mounted) return;
    _prewarmed = true;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final sizes = {_boardCell * 0.94, if (_trayCell > 0) _trayCell * 0.94};
    var n = 0;
    for (final color in app.theme.blocks) {
      for (var v = 0; v < BlockArt.variants; v++) {
        for (final size in sizes) {
          BlockArt.image(color, size, dpr, v);
          if (++n % 6 == 0) {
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
    return Container(
      color: const Color(0xFF1C0F33).withValues(alpha: 0.55),
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(20 * s),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 400 * s),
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
                tint: _levelWon || _newBest ? ActionColor.reward : null,
                peek: Peek(
                  mood: _levelWon || _newBest ? FaceMood.joy : FaceMood.asleep,
                ),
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
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: game.score.toDouble()),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => Text(
                          '${v.round()}',
                          style: TextStyle(
                            fontSize: 64 * s,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            color: readableOn(theme.accent, theme.card),
                          ),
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
                            if (game.maxCombo >= 2)
                              l.summaryCombo(game.maxCombo),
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
                          color: theme.accent,
                        ),
                      ),
                    ],
                    SizedBox(height: 18 * s),
                    if (_doubleDecision != null &&
                        !_coinsDoubled &&
                        !_doubleAnswered &&
                        app.offers.ads.isReady) ...[
                      SoftButton(
                        minWidth: 250,
                        label: doubleLabel,
                        icon: Icons.play_circle_rounded,
                        color: ActionColor.reward,
                        onPressed: _doubleCoins,
                      ),
                      SizedBox(height: 10 * s),
                    ],
                    if (_journey && _levelWon)
                      SoftButton(
                        minWidth: 250,
                        label: l.nextLevel,
                        color: ActionColor.play,
                        icon: Icons.arrow_forward_rounded,
                        large: true,
                        onPressed: _nextLevel,
                      )
                    else
                      SoftButton(
                        minWidth: 250,
                        label: l.tryAgain,
                        color: ActionColor.play,
                        icon: Icons.replay_rounded,
                        large: true,
                        onPressed: _playAgain,
                      ),
                    SizedBox(height: 10 * s),
                    SoftButton(
                      minWidth: 250,
                      label: _journey ? l.map : l.home,
                      icon: _journey ? Icons.map_rounded : Icons.home_rounded,
                      outlined: true,
                      onPressed: _goHome,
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
            color: theme.accent,
          ),
        ),
      ],
    ];
  }
}

class _GemIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => paintGem(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_GemIconPainter old) => false;
}

/// "No more moves" banner that fades and drops in over the greyed board.
class _NoMovesBanner extends StatelessWidget {
  const _NoMovesBanner({
    required this.color,
    required this.background,
    required this.fontSize,
  });
  final Color background;
  final Color color;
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
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(fontSize),
            boxShadow: liftShadow(color),
          ),
          child: Text(
            context.l10n.noMoreMoves,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

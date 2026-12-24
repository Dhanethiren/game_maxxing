import 'dart:math';

import 'package:flutter/foundation.dart';

import 'board.dart';
import 'dealer.dart';
import 'game_record.dart';
import 'level.dart';
import 'piece.dart';
import 'rules.dart';

/// Everything that happened in one placement, so the UI can play the right
/// animation and sound.
class PlaceEvent {
  const PlaceEvent({
    required this.id,
    required this.placedCells,
    required this.colorIndex,
    required this.clearedColors,
    required this.lines,
    required this.combo,
    required this.points,
    required this.perfect,
    required this.origin,
    this.gemsCollected = const {},
  });

  final int id;
  final Set<Cell> placedCells;
  final int colorIndex;

  /// Cleared cell -> the colour it had.
  final Map<Cell, int> clearedColors;
  final int lines;
  final int combo;
  final int points;

  /// The whole board was emptied.
  final bool perfect;

  /// Where the piece landed (top-left), for effects that radiate outwards.
  final Cell origin;

  /// Gems freed by this move (Journey gem levels).
  final Set<Cell> gemsCollected;

  /// Short praise shown on screen, or null for a plain placement.
  String? get praise {
    if (perfect) return 'Perfect Clear!';
    return switch (lines) {
      0 => null,
      1 => 'Nice',
      2 => 'Great!',
      3 => 'Excellent!',
      4 => 'Amazing!',
      5 => 'Incredible!',
      _ => 'Legendary!',
    };
  }
}

/// All game rules and scoring. UI-free so it can be unit tested.
class GameState extends ChangeNotifier {
  GameState({Random? random, this.boardSize = 8, this.level, Rules? rules})
    : _dealer = Dealer(random, rules),
      board = Board(size: boardSize) {
    _loadLevelBoard();
    _dealTray();
  }

  /// The Journey level being played, or null for Classic mode.
  final LevelSpec? level;

  /// Gems still on the board (Journey gem levels).
  final Set<Cell> gems = {};
  int gemsCollected = 0;

  /// Journey: the level's goal has been reached.
  bool get levelComplete {
    final l = level;
    if (l == null) return false;
    return l.goal == LevelGoal.score
        ? score >= l.target
        : gemsCollected >= l.target;
  }

  /// 0..1 progress towards the level goal.
  double get goalProgress {
    final l = level;
    if (l == null) return 0;
    final done = l.goal == LevelGoal.score ? score : gemsCollected;
    return (done / l.target).clamp(0, 1).toDouble();
  }

  void _loadLevelBoard() {
    final l = level;
    gems.clear();
    gemsCollected = 0;
    if (l == null) return;
    for (var i = 0; i < l.cells.length; i++) {
      board.setCell(i ~/ boardSize, i % boardSize, l.cells[i]);
    }
    gems.addAll(l.gems);
  }

  static const int traySize = 3;

  /// How many times a player may revive within one game.
  static const int maxRevivesPerGame = 1;

  /// One more revive in this very good game (see RewardOffers.secondRevive).
  bool extraRevive = false;

  /// A combo survives this many placements without a clear, so players can
  /// set up the next line without losing their streak.
  static const int comboGraceMoves = 3;

  static const int perfectClearBonus = 300;

  /// From this many moves a game is worth a "are you sure?" before it is
  /// thrown away by Restart or New game.
  static const int worthKeepingMoves = 5;

  final Dealer _dealer;
  final int boardSize;

  /// The numbers this game is played with. Change them only before [newGame]:
  /// a game keeps its rules to the end.
  Rules get rules => _dealer.rules;
  set rules(Rules r) => _dealer.rules = r;

  final Board board;

  /// Pieces waiting to be placed; `null` once a slot has been used.
  final List<Piece?> tray = List.filled(traySize, null);

  int score = 0;
  int combo = 0;
  int maxCombo = 0;
  int linesClearedTotal = 0;
  int movesMade = 0;
  int perfectClears = 0;

  /// The most lines one block has cleared, and how often it was 3 or more.
  int mostLines = 0;
  int bigClears = 0;

  /// Pieces let go over the board where they did not fit.
  int misses = 0;

  /// Time spent playing. A long pause between two moves counts as
  /// [longestThought], so a phone put aside doesn't.
  Duration played = Duration.zero;
  static const longestThought = Duration(seconds: 60);
  DateTime _lastMove = DateTime.now();

  int revivesUsed = 0;
  bool isGameOver = false;

  /// 0-2: how much the dealer helps after a run of poor games (see
  /// PlayerProfile.assistLevel). It changes the odds only: the dealer never
  /// chooses a hand to make the player lose, at any level.
  int assist = 0;

  /// 0 (new) to 1 (strong): how well this player usually does in Classic (see
  /// PlayerProfile.skill). Better players meet harder pieces sooner.
  double skill = 0;

  /// Hands dealt so far.
  int hands = 0;

  /// Every block so far and where it went, or null if this game was begun in
  /// a version that didn't write it down.
  String? get record => _record?.read(tray);
  GameRecord? _record = GameRecord();

  /// How demanding the next hand is, 0 to 1. Journey stays even: there the
  /// levels themselves get harder.
  double get challenge => level != null
      ? rules[Knob.hardJourney].toDouble()
      : Dealer.challenge(
          score: score,
          hands: hands,
          skill: skill,
          assist: assist,
          rules: rules,
        );

  /// The player's best score when this game began (Classic). The stored best
  /// follows the score live, so this is what "new best" is measured against.
  /// Null until the game screen sets it.
  int? bestBefore;
  int _movesSinceClear = 0;
  int _eventId = 0;

  PlaceEvent? lastEvent;

  bool get canRevive =>
      isGameOver && revivesUsed < maxRevivesPerGame + (extraRevive ? 1 : 0);

  /// Placements left to clear a line before the combo runs out (0 = none).
  int get comboMovesLeft => combo > 0 ? comboGraceMoves - _movesSinceClear : 0;

  /// Points a clear of [lines] lines is worth at combo level [combo].
  static int clearPoints(int lines, int combo) =>
      lines == 0 ? 0 : 10 * lines * (lines + 1) ~/ 2 * max(combo, 1);

  void newGame() {
    board.clear();
    _loadLevelBoard();
    score = 0;
    combo = 0;
    maxCombo = 0;
    linesClearedTotal = 0;
    movesMade = 0;
    hands = 0;
    _record = GameRecord();
    perfectClears = 0;
    mostLines = 0;
    bigClears = 0;
    misses = 0;
    played = Duration.zero;
    _lastMove = DateTime.now();
    revivesUsed = 0;
    extraRevive = false;
    bestBefore = null;
    isGameOver = false;
    _movesSinceClear = 0;
    lastEvent = null;
    _dealTray();
    notifyListeners();
  }

  bool canPlace(int trayIndex, int row, int col) {
    final piece = tray[trayIndex];
    return piece != null &&
        !isGameOver &&
        !levelComplete &&
        board.canPlace(piece, row, col);
  }

  /// Places the tray piece. Returns false if the move is illegal.
  bool place(int trayIndex, int row, int col) {
    if (!canPlace(trayIndex, row, col)) return false;
    final piece = tray[trayIndex]!;
    final result = board.place(piece, row, col);
    tray[trayIndex] = null;
    movesMade++;
    final now = DateTime.now(), thought = now.difference(_lastMove);
    _lastMove = now;
    if (!thought.isNegative) {
      played += thought < longestThought ? thought : longestThought;
    }
    _record?.placed(piece, row, col, thought);

    var points = piece.size;
    final lines = result.linesCleared;
    if (lines > 0) {
      combo = (combo > 0 && _movesSinceClear < comboGraceMoves) ? combo + 1 : 1;
      maxCombo = max(maxCombo, combo);
      _movesSinceClear = 0;
      linesClearedTotal += lines;
      mostLines = max(mostLines, lines);
      if (lines >= 3) bigClears++;
      points += clearPoints(lines, combo);
    } else {
      _movesSinceClear++;
      if (_movesSinceClear >= comboGraceMoves) combo = 0;
    }
    final perfect = lines > 0 && board.filledCount == 0;
    if (perfect) {
      perfectClears++;
      points += perfectClearBonus;
    }
    score += points;

    final freed = gems.intersection(result.clearedCells);
    gems.removeAll(freed);
    gemsCollected += freed.length;

    lastEvent = PlaceEvent(
      id: ++_eventId,
      placedCells: {
        for (final c in piece.cells) Cell(row + c.row, col + c.col),
      },
      colorIndex: piece.colorIndex,
      clearedColors: result.clearedColors,
      lines: lines,
      combo: lines > 0 ? combo : 0,
      points: points,
      perfect: perfect,
      origin: Cell(row, col),
      gemsCollected: freed,
    );

    if (tray.every((p) => p == null)) _dealTray();
    _checkGameOver();
    notifyListeners();
    return true;
  }

  /// Gives the player a second chance: empties the fullest rows and deals a
  /// fresh tray that is guaranteed to fit.
  Set<Cell> revive() {
    if (!canRevive) return {};
    revivesUsed++;
    _record?.revived(tray);
    final cleared = board.clearFullestRows(rules[Knob.reviveRows].round());
    // Gems in the cleared rows count as collected, never lost.
    final freed = gems.intersection(cleared);
    gems.removeAll(freed);
    gemsCollected += freed.length;
    isGameOver = false;
    combo = 0;
    _movesSinceClear = 0;
    _dealTray();
    _checkGameOver();
    notifyListeners();
    return cleared;
  }

  /// Deals 3 new pieces (see [Dealer]: fair, never cruel).
  void _dealTray() {
    hands++;
    tray.setAll(0, _dealer.hand(board, challenge));
  }

  void _checkGameOver() {
    if (levelComplete) {
      isGameOver = false;
      return;
    }
    final remaining = tray.whereType<Piece>();
    isGameOver = remaining.isNotEmpty && !remaining.any(board.fitsAnywhere);
  }

  // ------------------------------------------------------------ save/restore

  Map<String, dynamic> toJson() => {
    'v': 1,
    'size': boardSize,
    'board': board.cells,
    'tray': [for (final p in tray) p?.toJson()],
    'score': score,
    'combo': combo,
    'maxCombo': maxCombo,
    'lines': linesClearedTotal,
    'moves': movesMade,
    'perfect': perfectClears,
    'most': mostLines,
    'hands': hands,
    'misses': misses,
    'big': bigClears,
    'ms': played.inMilliseconds,
    'revives': revivesUsed,
    'sinceClear': _movesSinceClear,
    'record': ?_record?.saved,
    if (rules != Rules.usual) 'rules': rules.toJson(),
    if (bestBefore != null) 'bestBefore': bestBefore,
    if (level != null) ...{
      'level': level!.number,
      'gems': [
        for (final g in gems) [g.row, g.col],
      ],
      'gemsCollected': gemsCollected,
    },
  };

  /// Restores a saved game. Returns null if the data is missing or invalid.
  static GameState? fromJson(Map<String, dynamic>? json, {Random? random}) {
    if (json == null || json['v'] != 1) return null;
    try {
      final size = json['size'] as int;
      final number = json['level'] as int?;
      final g = GameState(
        random: random,
        boardSize: size,
        level: number == null ? null : LevelSpec.generate(number),
        rules: Rules.read(json['rules'] as Map<String, dynamic>?),
      );
      // Without it the game was begun in an older version.
      final record = json['record'] as String?;
      g._record = record == null ? null : GameRecord(record);
      if (number != null) {
        g.gems
          ..clear()
          ..addAll([
            for (final c in json['gems'] as List)
              Cell((c as List)[0] as int, c[1] as int),
          ]);
        g.gemsCollected = json['gemsCollected'] as int;
      }
      g.bestBefore = json['bestBefore'] as int?;
      final cells = [for (final v in json['board'] as List) v as int?];
      if (cells.length != size * size) return null;
      for (var i = 0; i < cells.length; i++) {
        g.board.setCell(i ~/ size, i % size, cells[i]);
      }
      final tray = json['tray'] as List;
      for (var i = 0; i < traySize; i++) {
        g.tray[i] = tray[i] == null
            ? null
            : Piece.fromJson(tray[i] as Map<String, dynamic>);
      }
      if (g.tray.every((p) => p == null)) g._dealTray();
      g
        ..score = json['score'] as int
        ..combo = json['combo'] as int
        ..maxCombo = json['maxCombo'] as int
        ..linesClearedTotal = json['lines'] as int
        ..movesMade = json['moves'] as int
        ..perfectClears = json['perfect'] as int
        ..mostLines = json['most'] as int? ?? 0
        ..hands = json['hands'] as int? ?? (json['moves'] as int) ~/ 3 + 1
        ..bigClears = json['big'] as int? ?? 0
        ..misses = json['misses'] as int? ?? 0
        ..played = Duration(milliseconds: json['ms'] as int? ?? 0)
        ..revivesUsed = json['revives'] as int
        .._movesSinceClear = json['sinceClear'] as int;
      g._checkGameOver();
      return g;
    } catch (_) {
      return null;
    }
  }
}

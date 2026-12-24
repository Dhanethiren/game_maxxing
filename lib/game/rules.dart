import 'piece.dart';

/// The numbers of the game that can be tried out with a small group of
/// players: the usual value, and the lowest and highest one a test may use.
/// The names are those in the Firebase console (docs/EXPERIMENTS.md).
///
/// The limits keep a test harmless, whatever is typed into the console:
/// test/rules_test.dart plays the game at both ends of each of them.
enum Knob {
  // How often each kind of block comes: 1 is usual, 2 twice as often. Same
  // order as [BlockKind].
  mixSingle('mix_single', 1, 0.4, 2),
  mixTwo('mix_two', 1, 0.4, 2),
  mixThree('mix_three', 1, 0.4, 2),
  mixFour('mix_four', 1, 0.4, 2),
  mixFive('mix_five', 1, 0, 2),
  mixSquare('mix_square', 1, 0.4, 2),
  mixBigSquare('mix_big_square', 1, 0, 2),
  mixCorner('mix_corner', 1, 0.4, 2),
  mixL('mix_l', 1, 0.4, 2),
  mixT('mix_t', 1, 0.4, 2),
  mixZ('mix_z', 1, 0, 2),

  /// How often one of the three blocks can finish a line at once. On a nearly
  /// full board it is twice as often.
  lineHelp('line_help', 0.45, 0.3, 0.8),

  /// The difficulty in Classic, see [Dealer.challenge]: at the start, the most
  /// for new and for strong players, and the points until most of it is there.
  hardStart('hard_start', 0.15, 0, 0.3),
  hardNew('hard_new', 0.6, 0.45, 0.7),
  hardStrong('hard_strong', 1, 0.8, 1),
  hardPointsNew('hard_points_new', 1500, 1000, 3000),
  hardPointsStrong('hard_points_strong', 700, 500, 1500),

  /// Harder stretches and rests: how much, and how many hands from one to the
  /// next.
  waveSize('wave_size', 0.12, 0, 0.2),
  waveHands('wave_hands', 9, 5, 18),

  /// How much easier it gets after poor games (once or twice this).
  helpStep('help_step', 0.15, 0.1, 0.3),
  hardJourney('hard_journey', 0.5, 0.35, 0.6),

  // Second chances.
  secondRevive('second_revive', 0, 0, 1),
  reviveRows('revive_rows', 3, 3, 5),

  /// Poor games in a row before a revive is a present.
  giftAfter('gift_after', 3, 2, 4),

  // Full-screen ads. Never more than this, whatever a test says.
  adsFirstGames('ads_first_games', 3, 3, 20),
  adsGamesBetween('ads_games_between', 3, 2, 8),
  adsMinutesBetween('ads_minutes_between', 3, 2, 10),
  adsPerVisit('ads_per_visit', 4, 0, 5);

  const Knob(this.id, this.usual, this.low, this.high);
  final String id;
  final num usual, low, high;
}

/// The numbers a game is played with: the usual ones, or those of a test. A
/// game keeps its rules from the first block to the last.
class Rules {
  Rules._(this._changed, this._wrong);

  static final usual = Rules._(const {}, const []);

  /// Takes what the Firebase console says. A value that is no number or
  /// outside its limits is not used, so a typing mistake can't spoil a game;
  /// [label] shows it.
  factory Rules.read(Map<String, Object?>? values) {
    final changed = <Knob, num>{}, wrong = <Knob>[];
    for (final knob in Knob.values) {
      final text = '${values?[knob.id] ?? ''}'.trim();
      if (text.isEmpty) continue;
      final n = num.tryParse(text);
      if (n == null || !(n >= knob.low && n <= knob.high)) {
        wrong.add(knob);
      } else if (n != knob.usual) {
        changed[knob] = n;
      }
    }
    return changed.isEmpty && wrong.isEmpty ? usual : Rules._(changed, wrong);
  }

  final Map<Knob, num> _changed;
  final List<Knob> _wrong;

  num operator [](Knob knob) => _changed[knob] ?? knob.usual;

  /// How often each of [kShapes] is dealt, before the difficulty.
  late final List<double> weights = [
    for (final (i, (_, weight)) in kShapes.indexed)
      weight * this[Knob.values[kKinds[i].index]].toDouble(),
  ];

  /// For the saved game and the player's memory; empty for the usual rules.
  Map<String, Object> toJson() => {
    for (final e in _changed.entries) e.key.id: e.value,
    for (final k in _wrong) k.id: 'wrong',
  };

  /// What is different, for the statistics: `usual`, or e.g. `line_help=0.6`.
  late final String label = _changed.isEmpty && _wrong.isEmpty
      ? 'usual'
      : [
          for (final e in _changed.entries) '${e.key.id}=${_short(e.value)}',
          for (final k in _wrong) '${k.id}=wrong',
        ].join(' ');

  static String _short(num n) => n == n.round() ? '${n.round()}' : '$n';
}

import 'package:flutter_test/flutter_test.dart';

import 'package:hockey_stats_app/models/data_models.dart';
import 'package:hockey_stats_app/services/goalie_guardrail.dart';

Player goalie(String id, int jersey) {
  return Player(
    id: id,
    jerseyNumber: jersey,
    teamId: 'waxersu13a',
    position: 'G',
  );
}

GameEvent shot(String id, String gameId, String? goalieOnIceId,
    {String team = 'opponent'}) {
  return GameEvent(
    id: id,
    gameId: gameId,
    timestamp: DateTime(2026, 12, 19),
    period: 1,
    eventType: 'Shot',
    team: team,
    primaryPlayerId: '',
    isGoal: false,
    goalieOnIceId: goalieOnIceId,
  );
}

void main() {
  final g31 = goalie('player_116', 31);
  final g72 = goalie('player_108', 72);
  // The screen sorts goalies by jersey, so #31 is first — the old
  // default that caused both December mix-ups.
  final goalies = [g31, g72];

  group('resolveDefaultGoalie', () {
    // The teams alternate starters game to game: with two goalies the
    // expected starter is the one who did NOT start last game.
    test('two goalies: the other goalie is expected after #72 started',
        () {
      expect(
          GoalieGuardrail.resolveDefaultGoalie(goalies, 'player_108'), g31);
    });

    test('two goalies: the other goalie is expected after #31 started',
        () {
      expect(
          GoalieGuardrail.resolveDefaultGoalie(goalies, 'player_116'), g72);
    });

    test('no memory falls back to the first goalie', () {
      expect(GoalieGuardrail.resolveDefaultGoalie(goalies, null), g31);
    });

    test('last starter no longer on the roster falls back to first', () {
      expect(
          GoalieGuardrail.resolveDefaultGoalie(goalies, 'player_gone'), g31);
    });

    test('three or more goalies: the last starter is repeated', () {
      final three = [g31, g72, goalie('player_130', 1)];
      expect(GoalieGuardrail.resolveDefaultGoalie(three, 'player_108'), g72);
    });

    test('no goalies resolves to null', () {
      expect(GoalieGuardrail.resolveDefaultGoalie([], 'player_108'), null);
    });
  });

  group('rememberedIdFor', () {
    test('a roster goalie is remembered as himself', () {
      expect(GoalieGuardrail.rememberedIdFor(g72), 'player_108');
    });

    test('an AP stand-in goalie is remembered as the goalie he replaces',
        () {
      final ap = goalie('ap_player_108', 0);
      expect(GoalieGuardrail.rememberedIdFor(ap), 'player_108');
    });
  });

  group('teamGoalieIds', () {
    test('contains roster IDs and their AP stand-in forms only', () {
      final ids = GoalieGuardrail.teamGoalieIds(goalies);
      expect(
          ids,
          containsAll(
              ['player_116', 'player_108', 'ap_player_116', 'ap_player_108']));
      expect(ids.contains('opponent_g'), isFalse);
      expect(ids.contains(''), isFalse);
    });
  });

  group('eventsToFlip / goalieEventCounts', () {
    final ids = GoalieGuardrail.teamGoalieIds(goalies);
    final events = [
      shot('e1', '247', 'player_116'),
      shot('e2', '247', 'player_116'),
      shot('e3', '247', 'player_108'),
      shot('e4', '247', 'opponent_g', team: 'waxersu13a'),
      shot('e5', '247', null),
      shot('e6', '248', 'player_116'), // a different game
      shot('e7', '247', 'ap_player_116'), // AP stand-in for #31
    ];

    test('counts only this game\'s team-goalie events', () {
      final counts = GoalieGuardrail.goalieEventCounts(events, '247', ids);
      expect(counts, {'player_116': 2, 'player_108': 1, 'ap_player_116': 1});
    });

    test('flip moves every non-target team-goalie event in the game', () {
      final flip = GoalieGuardrail.eventsToFlip(events,
          gameId: '247', goalieIds: ids, targetGoalieId: 'player_108');
      expect(flip.map((e) => e.id), containsAll(['e1', 'e2', 'e7']));
      expect(flip.length, 3);
    });

    test('flip to the AP stand-in moves the real goalie\'s events', () {
      final flip = GoalieGuardrail.eventsToFlip(events,
          gameId: '247', goalieIds: ids, targetGoalieId: 'ap_player_108');
      expect(flip.map((e) => e.id), containsAll(['e1', 'e2', 'e3', 'e7']));
    });

    test('nothing to flip when the target already has the whole game', () {
      final settled = [shot('s1', '247', 'player_108')];
      expect(
          GoalieGuardrail.eventsToFlip(settled,
              gameId: '247', goalieIds: ids, targetGoalieId: 'player_108'),
          isEmpty);
    });
  });
}

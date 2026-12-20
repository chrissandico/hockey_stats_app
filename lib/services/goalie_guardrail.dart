import '../models/data_models.dart';
import 'ap_players.dart';

/// Guardrails against logging a game against the wrong goalie.
///
/// The Track Stats screen used to preselect the lowest-numbered goalie
/// and never ask. Twice in six days (Dec 13 and Dec 19, 2026) a keeper
/// logged the start of a game against the wrong goalie that way, and
/// both times the fix had to be made by hand on the backend because the
/// app could only correct a goalie shot-by-shot. These helpers back the
/// three-part fix: track who started the last game, confirm the starter
/// before a fresh game, and flip a whole game's events to the right
/// goalie in one action.
///
/// These teams normally alternate starters game to game, so the
/// expected starter is the goalie who did NOT start last game — the
/// preselection predicts the rotation instead of repeating last game.
///
/// Stats are derived from each event's goalieOnIceId, so moving the ID
/// is the whole fix — team score never depends on it.
class GoalieGuardrail {
  /// The goalie to preselect as this game's expected starter.
  ///
  /// With two goalies and a known last starter, the OTHER goalie is
  /// expected (the rotation alternates game to game). With any other
  /// roster shape the last starter is repeated when he is still on the
  /// roster. Falls back to the first goalie, and to null when the team
  /// has no goalies.
  static Player? resolveDefaultGoalie(
      List<Player> goalies, String? lastStarterId) {
    if (goalies.isEmpty) return null;
    if (lastStarterId != null) {
      final lastStarter =
          goalies.where((g) => g.id == lastStarterId).firstOrNull;
      if (lastStarter != null) {
        if (goalies.length == 2) {
          return goalies.firstWhere((g) => g.id != lastStarterId);
        }
        return lastStarter;
      }
    }
    return goalies.first;
  }

  /// The ID to remember for a starting [goalie]. An AP stand-in is
  /// remembered as the roster goalie it replaces: stand-ins are rebuilt
  /// per game, so remembering the stand-in ID itself would never match
  /// next game.
  static String rememberedIdFor(Player goalie) =>
      ApPlayers.replacedPlayerId(goalie.id) ?? goalie.id;

  /// Every ID that means "one of our goalies" on an event: the roster
  /// goalies' own IDs plus the AP stand-in form of each (an AP goalie's
  /// events carry the stand-in ID, as the Dec 2026 retro-fixes wrote
  /// them). The opponent-goalie placeholder ('opponent_g') and blanks
  /// are deliberately NOT in this set — they are not our goalie.
  static Set<String> teamGoalieIds(Iterable<Player> rosterGoalies) {
    final ids = <String>{};
    for (final goalie in rosterGoalies) {
      ids.add(goalie.id);
      ids.add(ApPlayers.standInIdFor(goalie.id));
    }
    return ids;
  }

  /// How many of [gameId]'s events currently carry each team goalie —
  /// the split the fix dialog shows the keeper ("#31: 6 · #72: 10").
  static Map<String, int> goalieEventCounts(
      Iterable<GameEvent> events, String gameId, Set<String> goalieIds) {
    final counts = <String, int>{};
    for (final event in events) {
      if (event.gameId != gameId) continue;
      final goalieId = event.goalieOnIceId;
      if (goalieId != null && goalieIds.contains(goalieId)) {
        counts[goalieId] = (counts[goalieId] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// The events a whole-game flip must move to [targetGoalieId]: this
  /// game's events credited to a DIFFERENT team goalie. Events already
  /// on the target, other games' events, blanks, and the opponent
  /// placeholder are never touched.
  static List<GameEvent> eventsToFlip(Iterable<GameEvent> events,
      {required String gameId,
      required Set<String> goalieIds,
      required String targetGoalieId}) {
    return events
        .where((event) =>
            event.gameId == gameId &&
            event.goalieOnIceId != null &&
            event.goalieOnIceId != targetGoalieId &&
            goalieIds.contains(event.goalieOnIceId))
        .toList();
  }
}

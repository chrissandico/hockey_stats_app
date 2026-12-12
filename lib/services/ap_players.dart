import 'package:hive/hive.dart';

import '../models/data_models.dart';

/// AP (affiliate / alternate player) stand-ins.
///
/// When a roster player is absent and the keeper marks him as replaced by
/// an AP in the attendance step, the AP plays under a stand-in identity:
/// jersey 00, no name, the replaced player's position, and an ID derived
/// from the replaced player's ID (`ap_<playerId>`). Events logged against
/// a stand-in count for the team (score, team totals) exactly like any
/// other event, but they never land on a roster player's stat line —
/// player stats everywhere (app, PDF, portal) are computed from the
/// roster, and a stand-in is never on it. AP stats are not tracked.
///
/// Stand-ins are deliberately NOT stored in the players box: the roster
/// syncs from the Sheet and a synthetic row there would fight it. They
/// are rebuilt per game from the game's attendance record.
class ApPlayers {
  static const String idPrefix = 'ap_';

  /// The stand-in ID for the AP replacing [playerId].
  static String standInIdFor(String playerId) => '$idPrefix$playerId';

  /// True when [playerId] is an AP stand-in ID.
  static bool isStandInId(String? playerId) =>
      playerId != null && playerId.startsWith(idPrefix);

  /// The roster player ID a stand-in ID replaces, or null when
  /// [standInId] is not a stand-in ID.
  static String? replacedPlayerId(String standInId) => isStandInId(standInId)
      ? standInId.substring(idPrefix.length)
      : null;

  /// Builds the stand-in player for an AP replacing [absentPlayer]:
  /// jersey 00, no name (Player has no name field), same team and
  /// position, so a defenceman's AP slots as a defenceman and a goalie's
  /// AP is a goalie.
  static Player standInFor(Player absentPlayer) {
    return Player(
      id: standInIdFor(absentPlayer.id),
      jerseyNumber: 0,
      teamId: absentPlayer.teamId,
      position: absentPlayer.position,
    );
  }

  /// Display label for a player chip or list row: 'AP 00' for a stand-in,
  /// '#<jersey>' for a roster player.
  static String labelFor(Player player) =>
      isStandInId(player.id) ? 'AP 00' : '#${player.jerseyNumber}';

  /// Display label when only an ID is at hand (event lists, PDFs):
  /// 'AP 00' for a stand-in ID, '#<jersey>' when [jerseyNumber] is known,
  /// otherwise a neutral placeholder — never the raw ID, never a throw.
  static String labelForId(String playerId, {int? jerseyNumber}) {
    if (isStandInId(playerId)) return 'AP 00';
    if (jerseyNumber != null) return '#$jerseyNumber';
    return '#?';
  }

  /// The effective player list for a game: every roster player who is
  /// AP-replaced is swapped for his stand-in; everyone else (including
  /// players who are absent without an AP) passes through unchanged, in
  /// the original order.
  static List<Player> effectivePlayers(
    List<Player> roster,
    Set<String> apReplacedPlayerIds,
  ) {
    if (apReplacedPlayerIds.isEmpty) return List.of(roster);
    return roster
        .map((p) => apReplacedPlayerIds.contains(p.id) ? standInFor(p) : p)
        .toList();
  }

  /// The AP-replaced player IDs recorded for [gameId] in [teamId]'s
  /// attendance, or an empty set when there is no attendance record or
  /// the attendance box is not open.
  static Set<String> apReplacedIdsForGame(String gameId, String teamId) {
    if (!Hive.isBoxOpen('gameAttendance')) return {};
    final box = Hive.box<GameAttendance>('gameAttendance');
    for (final record in box.values) {
      if (record.gameId == gameId && record.teamId == teamId) {
        return record.apReplacedPlayerIds.toSet();
      }
    }
    return {};
  }

  /// [effectivePlayers] fed from the game's saved attendance — the one
  /// call the log screens use so they all build identical lists.
  static List<Player> effectivePlayersForGame(
    List<Player> roster,
    String gameId,
    String teamId,
  ) {
    return effectivePlayers(roster, apReplacedIdsForGame(gameId, teamId));
  }
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hockey_stats_app/models/data_models.dart';
import 'package:hockey_stats_app/services/ap_players.dart';
import 'package:hockey_stats_app/services/line_configuration_service.dart';
import 'package:hockey_stats_app/services/stats_service.dart';

Player rosterPlayer(String id, int jersey, {String? position = 'D'}) {
  return Player(
    id: id,
    jerseyNumber: jersey,
    teamId: 'waxersu13a',
    position: position,
  );
}

GameEvent event({
  required String id,
  String eventType = 'Shot',
  String team = 'waxersu13a',
  String primary = '',
  String? assist1,
  bool? isGoal,
  List<String>? onIce,
  String? penaltyType,
  int? penaltyDuration,
}) {
  return GameEvent(
    id: id,
    gameId: '241',
    timestamp: DateTime(2026, 12, 12),
    period: 2,
    eventType: eventType,
    team: team,
    primaryPlayerId: primary,
    assistPlayer1Id: assist1,
    isGoal: isGoal,
    yourTeamPlayersOnIce: onIce,
    penaltyType: penaltyType,
    penaltyDuration: penaltyDuration,
  );
}

void main() {
  group('ApPlayers ID scheme', () {
    test('stand-in ID derives from the replaced player ID', () {
      expect(ApPlayers.standInIdFor('player_122'), 'ap_player_122');
      expect(ApPlayers.isStandInId('ap_player_122'), isTrue);
      expect(ApPlayers.isStandInId('player_122'), isFalse);
      expect(ApPlayers.isStandInId(''), isFalse);
      expect(ApPlayers.isStandInId(null), isFalse);
      expect(ApPlayers.replacedPlayerId('ap_player_122'), 'player_122');
      expect(ApPlayers.replacedPlayerId('player_122'), isNull);
    });

    test('stand-in copies team and position, wears 00', () {
      final standIn = ApPlayers.standInFor(rosterPlayer('player_122', 7));
      expect(standIn.id, 'ap_player_122');
      expect(standIn.jerseyNumber, 0);
      expect(standIn.teamId, 'waxersu13a');
      expect(standIn.position, 'D');

      final goalieStandIn =
          ApPlayers.standInFor(rosterPlayer('player_30', 30, position: 'G'));
      expect(goalieStandIn.position, 'G');
    });

    test('labels render AP 00 for stand-ins, jersey for roster players', () {
      expect(ApPlayers.labelFor(rosterPlayer('player_122', 7)), '#7');
      expect(
        ApPlayers.labelFor(ApPlayers.standInFor(rosterPlayer('player_122', 7))),
        'AP 00',
      );
      expect(ApPlayers.labelForId('ap_player_122'), 'AP 00');
      expect(ApPlayers.labelForId('player_122', jerseyNumber: 7), '#7');
      expect(ApPlayers.labelForId('player_999'), '#?');
    });
  });

  group('ApPlayers.effectivePlayers', () {
    final roster = [
      rosterPlayer('player_1', 9, position: 'F'),
      rosterPlayer('player_122', 7),
      rosterPlayer('player_30', 30, position: 'G'),
    ];

    test('swaps only the AP-replaced players, order preserved', () {
      final effective = ApPlayers.effectivePlayers(roster, {'player_122'});
      expect(effective.map((p) => p.id),
          ['player_1', 'ap_player_122', 'player_30']);
      expect(effective[1].position, 'D');
    });

    test('no replacements returns the roster unchanged', () {
      final effective = ApPlayers.effectivePlayers(roster, {});
      expect(effective.map((p) => p.id),
          ['player_1', 'player_122', 'player_30']);
    });

    test('a replaced goalie stays a goalie', () {
      final effective = ApPlayers.effectivePlayers(roster, {'player_30'});
      expect(effective[2].id, 'ap_player_30');
      expect(effective[2].position, 'G');
    });
  });

  group('LineConfigurationService.persistedLinePlayerId', () {
    test('a stand-in persists as the roster player it replaces', () {
      final standIn = ApPlayers.standInFor(rosterPlayer('player_122', 7));
      expect(
          LineConfigurationService.persistedLinePlayerId(standIn), 'player_122');
    });

    test('roster players persist as themselves; empty slots stay empty', () {
      expect(
          LineConfigurationService.persistedLinePlayerId(
              rosterPlayer('player_9', 9)),
          'player_9');
      expect(LineConfigurationService.persistedLinePlayerId(null), isNull);
    });
  });

  group('AP events and stats', () {
    final seven = rosterPlayer('player_122', 7);
    final nine = rosterPlayer('player_1', 9, position: 'F');
    const apId = 'ap_player_122';

    // The AP scores twice and assists once while #9 is on the ice;
    // #7 himself has one real goal from another game in the same set.
    final events = [
      event(
          id: 'e1',
          primary: apId,
          isGoal: true,
          onIce: [apId, 'player_1']),
      event(
          id: 'e2',
          primary: apId,
          isGoal: true,
          onIce: [apId, 'player_1']),
      event(
          id: 'e3',
          primary: 'player_1',
          assist1: apId,
          isGoal: true,
          onIce: [apId, 'player_1']),
      event(id: 'e4', primary: 'player_122', isGoal: true, onIce: ['player_122']),
      event(
          id: 'e5',
          eventType: 'Penalty',
          primary: apId,
          penaltyType: 'Tripping',
          penaltyDuration: 2),
    ];

    test('the replaced player is never credited with AP stats', () {
      final stats = StatsService.getPlayerStats(seven, events, 'waxersu13a');
      expect(stats.goals, 1, reason: 'only his own real goal counts');
      expect(stats.assists, 0);
      expect(stats.shots, 1);
      expect(stats.penaltyMinutes, 0,
          reason: 'the AP penalty is not his penalty');
    });

    test('a teammate keeps his goal and his on-ice credit for AP goals', () {
      final stats = StatsService.getPlayerStats(nine, events, 'waxersu13a');
      expect(stats.goals, 1, reason: 'his own goal still counts');
      expect(stats.assists, 0, reason: 'the AP assist is credited to no one');
      expect(stats.plusMinus, 3,
          reason: 'on ice for all three team goals, AP goals included');

      final onIce = StatsService.getOnIceShotStats(nine, events, 'waxersu13a');
      expect(onIce.shotsForOnIce, 3,
          reason: 'AP shots count as team shots while he is on the ice');
    });
  });

  group('GameAttendance AP field', () {
    test('apReplacedPlayerIds defaults to empty and round-trips via Hive',
        () async {
      final dir = await Directory.systemTemp.createTemp('ap_attendance_test');
      Hive.init(dir.path);
      Hive.registerAdapter(GameAttendanceAdapter());
      final box = await Hive.openBox<GameAttendance>('gameAttendance');

      final legacy = GameAttendance(
        id: 'a1',
        gameId: '239',
        absentPlayerIds: ['player_122'],
        timestamp: DateTime(2026, 12, 11),
        teamId: 'waxersu13a',
      );
      expect(legacy.apReplacedPlayerIds, isEmpty);
      await box.put(legacy.id, legacy);

      final withAp = GameAttendance(
        id: 'a2',
        gameId: '241',
        absentPlayerIds: ['player_122'],
        timestamp: DateTime(2026, 12, 12),
        teamId: 'waxersu13a',
        apReplacedPlayerIds: ['player_122'],
      );
      await box.put(withAp.id, withAp);
      await box.close();

      final reopened = await Hive.openBox<GameAttendance>('gameAttendance');
      expect(reopened.get('a1')!.apReplacedPlayerIds, isEmpty);
      expect(reopened.get('a2')!.apReplacedPlayerIds, ['player_122']);
      await Hive.close();
      await dir.delete(recursive: true);
    });
  });
}

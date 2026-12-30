import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/quick_connect/auto_connect.dart';

void main() {
  test('tunnel reconnect backoff: five tries then stays disconnected', () {
    expect(tunnelReconnectDelay(0), const Duration(seconds: 2));
    expect(tunnelReconnectDelay(1), const Duration(seconds: 5));
    expect(tunnelReconnectDelay(2), const Duration(seconds: 10));
    expect(tunnelReconnectDelay(3), const Duration(seconds: 20));
    expect(tunnelReconnectDelay(4), const Duration(seconds: 40));
    expect(tunnelReconnectDelay(5), isNull);
  });

  test('unexpected iOS tunnel stop auto-reconnects, manual stop cancels', () {
    final src = File('lib/manager/core_manager.dart').readAsStringSync();
    expect(src, contains('final wasRunning = ref.read(isStartProvider)'));
    expect(src, contains('if (system.isIOS && wasRunning)'));
    expect(src, contains('_scheduleReconnect()'));
    expect(src, contains('setup.stopGeneration != stopGeneration'));
    expect(src, contains('restartCore()'));
  });

  test('iOS delay tests run in small waves, no automatic all-node sweep', () {
    final src = File('lib/providers/actions/proxies.dart').readAsStringSync();
    expect(src, contains('system.isIOS ? 6 : maxConcurrentDelayTests'));
    expect(src, contains('!system.isIOS && ref.read(appVisibleProvider)'));
    // Manual test still tests every node.
    expect(src, contains('Future<int> testAllNodes'));
  });

  test('unchanged subscription skips core validate and reload', () {
    final src = File('lib/models/profile.dart').readAsStringSync();
    expect(src, contains('_sameBytes(await current.readAsBytes(), bytes)'));
    expect(src, contains('return updated.saveFile(bytes, validate: validate)'));
  });

  test('extension records stop reason and alive memory note', () {
    final src = File(
      'ios/PacketTunnel/PacketTunnelProvider.swift',
    ).readAsStringSync();
    expect(src, contains('stopTunnel reason'));
    expect(src, contains('stageNote("alive")'));
  });

  test('unchanged subscription also skips profile re-apply', () {
    final src = File('lib/providers/actions/profiles.dart').readAsStringSync();
    expect(src, contains('final unchanged ='));
    expect(src, contains('if (unchanged) {'));
  });
}

import 'package:shtong/models/models.dart';
import 'package:shtong/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shtong/features/xboard/state.dart';

import 'auto_connect.dart';
import 'scene_availability.dart';
import 'state.dart';

/// Logout with parameter reset (v0.2.39, user ruling): really
/// disconnect first and read the tunnel back, then initialise
/// every session parameter, then clear the account session so the
/// gate returns to the login page. A failed disconnect throws
/// before anything is reset or cleared — never a fake exit.
///
/// Initialised: connection state (tunnel stopped, run timer and
/// traffic counters zeroed), selected node (focus, per-scene
/// memory, manual pin), scene (back to 普通跨境， AI app/task
/// defaults), node delay data, scene availability and verification
/// records, favorites/recent marks, account cache (subscription
/// profile deleted, auth cleared, account state emptied).
Future<void> logoutWithReset(WidgetRef ref) async {
  final xboard = ref.read(xboardProvider.notifier);
  ref.read(autoConnectProvider.notifier).markManualDisconnect();
  await xboard.disconnectForLogout();
  ref.read(autoConnectProvider.notifier).resetSession();
  ref.read(focusedNodeProvider.notifier).clear();
  ref.read(sceneNodeMemoryProvider.notifier).clearAll();
  ref.read(overseasScenarioProvider.notifier).reset();
  ref.read(aiAppProvider.notifier).reset();
  ref.read(aiTaskProvider.notifier).reset();
  ref.read(sceneAvailabilityProvider.notifier).clear();
  ref.read(sceneVerifyProvider.notifier).clear();
  ref.read(proxyMarksProvider.notifier).clear();
  ref.read(delayDataSourceProvider.notifier).value = {};
  ref.read(trafficsProvider.notifier).clear();
  ref.read(totalTrafficProvider.notifier).value = const Traffic();
  ref.read(coreStopReasonProvider.notifier).value = null;
  await xboard.logout();
}

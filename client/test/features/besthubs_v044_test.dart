import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/common/request.dart';
import 'package:shtong/features/xboard/scheme3.dart';
import 'package:shtong/features/xboard/scheme4.dart';
import 'package:shtong/views/main_tabs/home_view.dart';

void main() {
  test('register 503 is maintenance, never paused-opening copy', () {
    final notice = authErrorNotice('HTTP 503', isRegister: true);
    expect(notice, contains('服务端维护'));
    expect(notice, isNot(contains('暂停开放')));
    expect(authErrorNotice('HTTP 503', isRegister: false), contains('服务端维护'));
  });

  test(
    'startup subscription load: authed immediate, manual-off still loads',
    () {
      expect(
        shouldLoadSubscriptionNow(authed: true, manualDisconnected: false),
        isTrue,
      );
      expect(
        shouldLoadSubscriptionNow(authed: true, manualDisconnected: true),
        isTrue,
      );
      expect(
        shouldLoadSubscriptionNow(authed: false, manualDisconnected: false),
        isFalse,
      );
    },
  );

  test('probe gate: disconnected runs, login/no-nodes named first', () {
    expect(probeGate(authed: true, hasNodes: true), ProbeGate.run);
    expect(probeGate(authed: false, hasNodes: true), ProbeGate.loginFirst);
    expect(probeGate(authed: true, hasNodes: false), ProbeGate.noNodes);
    final offline = probeVerdict(
      measured: 0,
      hasNodes: true,
      authed: true,
      networkOk: false,
    );
    expect(offline.text, contains('网络不可用'));
    expect(offline.text, isNot(contains('先连接')));
    final ok = probeVerdict(measured: 82, hasNodes: true, authed: true);
    expect(ok.ok, isTrue);
    expect(ok.text, contains('82'));
    final verdict = connectivityVerdict(measured: 0, hasNodes: true);
    expect(verdict.text, isNot(contains('先连接VPN')));
  });

  test('sync status shows last time and failure reason, any connection', () {
    expect(shouldSyncNow(authed: true, connected: false), isTrue);
    expect(shouldSyncNow(authed: true, connected: true), isTrue);
    expect(shouldSyncNow(authed: false, connected: false), isFalse);
    final at = DateTime(2027, 1, 1, 19, 5);
    expect(
      syncStatusText(busy: false, lastSyncAt: at, syncError: null),
      contains('19:05'),
    );
    expect(
      syncStatusText(busy: false, lastSyncAt: at, syncError: 'timeout'),
      contains('timeout'),
    );
    expect(
      syncStatusText(busy: true, lastSyncAt: null, syncError: null),
      contains('正在同步'),
    );
    expect(
      syncStatusText(busy: false, lastSyncAt: null, syncError: null),
      contains('尚未同步'),
    );
  });

  test('subscription fallback hosts include api2', () {
    expect(officialPanelHosts, contains('api2.getbesthubs.com'));
    final urls = officialFallbackUrls('https://aaa.getbesthubs.com/s/token');
    expect(urls.any((url) => url.contains('api2.getbesthubs.com')), isTrue);
    final fromApi2 = officialFallbackUrls(
      'https://api2.getbesthubs.com/s/token',
    );
    expect(fromApi2.length, officialPanelHosts.length);
  });
}

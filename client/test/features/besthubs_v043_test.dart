import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/xboard/scheme3.dart';

void main() {
  test('account parse: email, bare CN phone, intl phone, invalid', () {
    expect(parseAccount('a@b.com').kind, AccountKind.email);
    expect(parseAccount('13800138000').normalized, '+8613800138000');
    expect(parseAccount('+852 9123 4567').normalized, '+85291234567');
    expect(parseAccount('+1-415-555-0132').normalized, '+14155550132');
    expect(parseAccount('12345').isValid, isFalse);
    expect(parseAccount('').isValid, isFalse);
    expect(parseAccount('13800138000').masked, contains('****'));
  });

  test('recovery downgrade never fakes a code', () {
    expect(recoveryCodeEnabled(null, AccountKind.phone), isFalse);
    expect(
      recoveryCodeEnabled({'sms_enabled': false}, AccountKind.phone),
      isFalse,
    );
    expect(
      recoveryCodeEnabled({'sms_enabled': true}, AccountKind.phone),
      isTrue,
    );
    expect(recoveryNotice(null), contains('工单'));
    expect(
      authErrorNotice('HTTP 503 paused', isRegister: true),
      contains('注册暂时暂停'),
    );
    expect(
      authErrorNotice('phone_exists', isRegister: true),
      contains('已被注册'),
    );
  });

  test('api failover rewrites only panel hosts and remembers backup', () {
    final failover = ApiHostFailover();
    final uri = Uri.parse('https://aaa.getbesthubs.com/api/v1/user/info');
    expect(failover.rewrite(uri).host, 'aaa.getbesthubs.com');
    expect(failover.markPrimaryFailed(uri), isTrue);
    expect(failover.rewrite(uri).host, 'api2.getbesthubs.com');
    final other = Uri.parse('https://example.com/x');
    expect(failover.rewrite(other).host, 'example.com');
    expect(failover.markPrimaryFailed(other), isFalse);
  });

  test('deduper shares one in-flight run; etag cache round-trips', () async {
    final deduper = RequestDeduper();
    var runs = 0;
    Future<int> task() async {
      runs++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return 7;
    }

    final results = await Future.wait([
      deduper.run('k', task),
      deduper.run('k', task),
    ]);
    expect(results, [7, 7]);
    expect(runs, 1);
    final cache = EtagCache();
    cache.store('/x', '"abc"', {'a': 1});
    expect(cache.etagOf('/x'), '"abc"');
    expect(cache.bodyOf('/x'), {'a': 1});
  });

  test('timing log summary p50/p95', () {
    final log = ApiTimingLog();
    for (var i = 1; i <= 100; i++) {
      log.record('/api', 200, i, 10);
    }
    final summary = log.summary();
    expect(summary.count, 100);
    expect(summary.ok, 100);
    expect(summary.p95, greaterThan(summary.p50));
    expect(log.exportText(), contains('p95='));
  });

  test('alipay orderStr self-check names missing fields', () {
    String orderStr(Map<String, Object?> biz) {
      final encoded = Uri.encodeComponent(jsonEncode(biz));
      return 'app_id=2021007133693060&method=alipay.trade.app.pay'
          '&sign=abc&biz_content=$encoded';
    }

    final good = orderStr({
      'out_trade_no': 'KE123',
      'total_amount': '1.00',
      'subject': '充值',
      'product_code': 'QUICK_MSECURITY_PAY',
    });
    expect(alipayOrderStrIssues(good, expectedAmountCents: 100), isNull);
    expect(
      alipayOrderStrIssues(good, expectedAmountCents: 200),
      contains('biz_content.total_amount_mismatch'),
    );
    expect(alipayOrderStrIssues(''), contains('order_str'));
    expect(alipayOrderStrIssues('app_id=1'), contains('app_id'));
    expect(alipayOrderStrIssues('app_id=1'), contains('method'));
  });

  test('import gate, preview, source suffix, account profile', () {
    expect(importFileGate('a.yaml', 100), isNull);
    expect(importFileGate('a.zip', 100), isNull);
    expect(importFileGate('a.exe', 100), ImportFailure.formatUnknown);
    expect(
      importFileGate('a.yaml', importMaxBytes + 1),
      ImportFailure.tooLarge,
    );
    final preview = importPreviewOf(
      'proxies:\n  - name: n1\n  - name: n2\n'
      'proxy-groups:\n  - name: G1\nrules:\n  - MATCH,G1\n',
    );
    expect(preview.nodeCount, 2);
    expect(preview.groupNames, ['G1']);
    expect(importLabelWithSource('a.yaml', {'a.yaml'}), contains('手动导入'));
    expect(
      isAccountSubscriptionUrl('https://aaa.getbesthubs.com/s/abc123'),
      isTrue,
    );
    expect(isAccountSubscriptionUrl('https://example.com/s/abc'), isFalse);
  });

  test('startup auto decision and groups failure classes', () {
    expect(
      startupAutoAction(
        authed: true,
        manualDisconnected: true,
        accountStatus: 'active',
        knownNodeCount: 10,
      ),
      StartupAutoAction.respectManualDisconnect,
    );
    expect(
      startupAutoAction(
        authed: true,
        manualDisconnected: false,
        accountStatus: 'insufficient_balance',
        knownNodeCount: 10,
      ),
      StartupAutoAction.accountBlocked,
    );
    expect(
      startupAutoAction(
        authed: false,
        manualDisconnected: false,
        accountStatus: '',
        knownNodeCount: 0,
      ),
      StartupAutoAction.loginFirst,
    );
    expect(
      classifyGroupsFailure('HTTP 500', authed: true),
      GroupsLoadFailure.server,
    );
    expect(
      classifyGroupsFailure('socket', authed: true),
      GroupsLoadFailure.network,
    );
    expect(groupsFailureNotice(GroupsLoadFailure.network, hasCache: true),
        contains('显示上次数据'));
    expect(loginPhaseText('nodes'), contains('加载节点'));
  });
}

import 'dart:io';

import 'package:shtong/views/main_tabs/home_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('verdict: measured nodes report tested and sorted', () {
    final v = connectivityVerdict(measured: 82, hasNodes: true);
    expect(v.ok, isTrue);
    expect(v.text, contains('82'));
    expect(v.text, contains('按延迟从短到长排序'));
  });

  test('verdict: no nodes never claims tested all (v0.2.32 outage)', () {
    final v = connectivityVerdict(measured: 0, hasNodes: false);
    expect(v.ok, isFalse);
    expect(v.text, contains('订阅未加载'));
    expect(v.text, isNot(contains('已测试全部')));
    expect(v.text, isNot(contains('暂无可用延迟数据')));
  });

  test('verdict: nodes but probes failed, no connect-first demand', () {
    final v = connectivityVerdict(measured: 0, hasNodes: true);
    expect(v.ok, isFalse);
    expect(v.text, isNot(contains('先连接VPN')));
    expect(v.text, isNot(contains('已测试全部')));
  });

  test('home test resyncs subscription when no groups loaded', () {
    final home = File('lib/views/main_tabs/home_view.dart').readAsStringSync();
    expect(home, contains('正在刷新订阅'));
    expect(home, contains('syncAccount()'));
    expect(home, isNot(contains('暂无可用延迟数据')));
  });

  test('testAllNodes returns recorded measurements, not node count', () {
    final proxies = File(
      'lib/providers/actions/proxies.dart',
    ).readAsStringSync();
    expect(proxies, contains('return delayTest(proxies)'));
    expect(proxies, contains('return job.results.length'));
    expect(proxies, isNot(contains('return proxies.length')));
  });
}

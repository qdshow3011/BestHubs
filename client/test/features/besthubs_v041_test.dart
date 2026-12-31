import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/common/request.dart';
import 'package:shtong/common/task.dart';
import 'package:shtong/features/xboard/alipay_pay.dart';
import 'package:shtong/features/xboard/balance_view.dart';
import 'package:shtong/features/xboard/models.dart';
import 'package:shtong/features/xboard/traffic_report.dart';

void main() {
  const orderStr =
      'app_id=2021000000000000&method=alipay.trade.app.pay'
      '&biz_content=%7B%22out_trade_no%22%3A%22T1%22%7D&sign=ABC';

  test('aliapp row is Alipay APP, never WeChat despite mode app', () {
    const aliapp = XboardPaymentMethod(id: 4, payType: 'aliapp', mode: 'app');
    expect(aliapp.isAlipayApp, isTrue);
    expect(aliapp.isWeChatApp, isFalse);
    expect(paymentMethodLabel(aliapp, isPhone: true), '支付宝APP支付');
  });

  test('orderStr parses bare and wrapped, rejects web payloads', () {
    expect(
      XboardCheckoutResult.fromJson({'type': 4, 'data': orderStr}).aliOrderStr,
      orderStr,
    );
    expect(
      XboardCheckoutResult.fromJson({
        'type': 2,
        'pay_type': 'aliapp',
        'mode': 'app',
        'data': {'orderStr': orderStr},
      }).isAlipayApp,
      isTrue,
    );
    expect(
      XboardCheckoutResult.fromJson({
        'type': 2,
        'data': {'order_str': orderStr},
      }).aliOrderStr,
      orderStr,
    );
    // Website pay / gateway URLs never launch the SDK.
    expect(
      XboardCheckoutResult.fromJson({
        'type': 1,
        'data': 'https://pay.open-hubs.com/submit?app_id=1&sign=x',
      }).aliOrderStr,
      isNull,
    );
    expect(
      XboardCheckoutResult.fromJson({
        'type': 4,
        'data': 'app_id=1',
      }).aliOrderStr,
      isNull,
    );
    expect(
      XboardCheckoutResult.fromJson({
        'type': 3,
        'data': {'orderStr': orderStr},
      }).aliOrderStr,
      isNull,
    );
  });

  test('alipay resultStatus mapping keeps polling truth', () {
    expect(alipayResultMessage('9000'), isNull);
    expect(alipayResultMessage(8000), isNull);
    expect(alipayResultMessage('6001'), contains('已取消'));
    expect(alipayResultMessage('4000'), contains('个人中心'));
    expect(alipayAppIdOf(orderStr), '2021000000000000');
    expect(alipayAppPayStatusPromptText(0, timedOut: false), contains('支付宝'));
    expect(
      alipayAppPayStatusPromptText(0, timedOut: false),
      isNot(contains('扫码')),
    );
  });

  test('annual recharge tiers and 0.95 fallback price', () {
    expect(rechargeAnnualTiersCents, [24000, 45600, 84000]);
    expect(rechargeAnnualTierLabel(45600), contains('主推'));
    expect(rechargeAnnualTierLabel(10000), isEmpty);
    expect(const XboardPricing().trafficCnyPerGbOrDefault, 0.95);
    expect(xboardTrafficPriceLine(null), contains('¥0.95/GB'));
    expect(
      const XboardPricing().rechargeTiersCentsOrDefault,
      rechargeAnnualTiersCents,
    );
  });

  test('traffic report backoff doubles and caps', () {
    expect(trafficReportBackoff(0), const Duration(seconds: 60));
    expect(trafficReportBackoff(1), const Duration(seconds: 120));
    expect(trafficReportBackoff(2), const Duration(seconds: 240));
    expect(trafficReportBackoff(9), const Duration(seconds: 960));
    final last = DateTime(2026, 12, 31, 18);
    expect(
      trafficReportDue(
        last,
        last.add(const Duration(seconds: 90)),
        consecutiveFailures: 1,
      ),
      isFalse,
    );
    expect(
      trafficReportDue(
        last,
        last.add(const Duration(seconds: 121)),
        consecutiveFailures: 1,
      ),
      isTrue,
    );
  });

  test('official download fallback hosts, custom host alone', () {
    final urls = officialFallbackUrls(
      'https://aaa.getbesthubs.com/api/v1/client/subscribe?token=x',
    );
    expect(urls.length, 3);
    expect(urls[1], startsWith('https://www.getbesthubs.com/'));
    expect(urls[2], startsWith('https://getbesthubs.com/'));
    expect(urls[1], contains('token=x'));
    expect(officialFallbackUrls('https://example.com/sub?token=x'), [
      'https://example.com/sub?token=x',
    ]);
  });

  test('panel and WeChat direct rules injected first, deduped', () {
    final rules = withPanelDirectRules([
      'DOMAIN-SUFFIX,qq.com,DIRECT',
      'MATCH,代理',
    ]);
    expect(rules.first, 'DOMAIN-SUFFIX,getbesthubs.com,DIRECT');
    expect(rules.where((r) => r == 'DOMAIN-SUFFIX,qq.com,DIRECT').length, 1);
    expect(
      rules.indexOf('DOMAIN-KEYWORD,tencent,DIRECT'),
      lessThan(rules.indexOf('MATCH,代理')),
    );
  });

  test('fake-ip-filter carries WeChat and panel domains', () {
    final dns = normalizeDnsForTun({
      'enable': true,
      'fake-ip-filter': ['+.lan', '+.qq.com'],
    });
    final filter = (dns['fake-ip-filter'] as List).cast<String>();
    expect(filter, contains('+.qq.com'));
    expect(filter, contains('+.getbesthubs.com'));
    expect(filter, contains('+.lan'));
    expect(filter.where((d) => d == '+.qq.com').length, 1);
  });
}

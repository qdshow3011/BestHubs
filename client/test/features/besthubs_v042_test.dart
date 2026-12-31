import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/quick_connect/scene_availability.dart';
import 'package:shtong/features/quick_connect/scene_verify.dart';
import 'package:shtong/features/xboard/alipay_pay.dart';
import 'package:shtong/features/xboard/beta_view.dart';
import 'package:shtong/features/xboard/models.dart';

void main() {
  test('billing state two modes, lines from server', () {
    final subscribed = XboardBillingState.fromJson({
      'mode': 'subscription',
      'plan_name': '标准',
      'quota_gb': 100,
      'quota_used_gb': 38,
      'quota_remaining_gb': 62,
      'annual_cents': 45600,
      'lines': {
        'account_subtitle': '标准套餐 · 本期剩 62GB · 到期 2027年12月31日',
        'data_billing': '标准套餐 · 本月已用 38GB / 100GB',
        'data_overage': '超出额度 ¥0.80/GB',
      },
    })!;
    expect(subscribed.isSubscribed, isTrue);
    expect(subscribed.line('account_subtitle'), contains('标准套餐'));
    expect(subscribed.line('account_subtitle'), isNot(contains('0.95')));
    expect(subscribed.quotaExhausted, isFalse);
    final payg = XboardBillingState.fromJson({
      'mode': 'payg',
      'lines': {'account_subtitle': '余额充足，按量扣费中'},
    })!;
    expect(payg.isSubscribed, isFalse);
    final bootstrap = XboardBootstrap.fromJson({
      'billing_state': {'mode': 'subscription', 'plan_name': '标准'},
    });
    expect(bootstrap.billingState?.isSubscribed, isTrue);
  });

  test('plan card line and main button three states', () {
    final standard = {
      'code': 'standard',
      'name': '标准',
      'monthly_cents': 3800,
      'annual_cents': 45600,
      'quota_gb': 100,
    };
    expect(subscriptionPlanLine(standard), '标准套餐 年费 ¥456 · 每月 100GB');
    expect(
      subscriptionMainButtonLabel(
        hasSubscription: false,
        selectedPlan: standard,
        currentAnnualCents: 0,
        upgradeDiffCents: 0,
      ),
      '开通标准套餐 · 年费 ¥456',
    );
    expect(
      subscriptionMainButtonLabel(
        hasSubscription: true,
        selectedPlan: {'code': 'heavy', 'name': '重度', 'annual_cents': 84000},
        currentAnnualCents: 45600,
        upgradeDiffCents: 19147,
      ),
      '升到重度套餐 · 补差价 ¥191.47',
    );
    expect(
      subscriptionMainButtonLabel(
        hasSubscription: true,
        selectedPlan: {'code': 'basic', 'name': '基础', 'annual_cents': 24000},
        currentAnnualCents: 45600,
        upgradeDiffCents: 0,
      ),
      '续订时降为基础套餐',
    );
  });

  test('upgrade diff by remaining days matches server formula', () {
    final now = DateTime(2027, 7, 2);
    final expires = now.add(const Duration(days: 182));
    expect(
      subscriptionUpgradeDiffCents(
        oldAnnualCents: 45600,
        newAnnualCents: 84000,
        expiresAtEpochSeconds: expires.millisecondsSinceEpoch ~/ 1000,
        now: now,
      ),
      19147,
    );
  });

  test('AI two-stage verdict and cache windows', () {
    expect(
      evaluateAiSceneVerdict(
        mainDelay: 120,
        restDelays: [null, null],
      ).availability,
      SceneAvailability.available,
    );
    expect(
      evaluateAiSceneVerdict(
        mainDelay: null,
        restDelays: [300, null],
      ).availability,
      SceneAvailability.available,
    );
    expect(
      evaluateAiSceneVerdict(
        mainDelay: null,
        restDelays: [null, null],
      ).availability,
      SceneAvailability.unavailable,
    );
    expect(sceneAvailabilityFreshFor, const Duration(hours: 2));
    expect(sceneAvailabilityUnavailableFreshFor, const Duration(minutes: 30));
    expect(sceneVerifyTimeout, const Duration(milliseconds: 2500));
    expect(sceneAvailabilityBatchSize, 12);
  });

  test('alipay resultStatus and memo named, unknown needs query', () {
    expect(alipayResultMessage('9000'), isNull);
    expect(alipayResultMessage('6004'), contains('6004'));
    expect(alipayResultMessage('6004'), contains('勿重复下单'));
    expect(alipayResultNeedsOrderQuery('6004'), isTrue);
    expect(alipayResultNeedsOrderQuery('8000'), isTrue);
    expect(alipayResultNeedsOrderQuery('4000'), isFalse);
    expect(alipayResultMessage('4000', memo: '商户订单参数异常'), contains('商户订单参数异常'));
    expect(alipayResultMessage('4000'), contains('改用微信支付'));
    expect(alipayResultMessage('6002'), isNot(contains('个人中心')));
  });
}

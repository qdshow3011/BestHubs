import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shtong/features/xboard/balance_view.dart';

void main() {
  test(
    'pay status prompt three states plus timeout, same as personal centre',
    () {
      expect(payStatusPromptText(0, timedOut: false), contains('等待支付'));
      expect(payStatusPromptText(null, timedOut: false), contains('等待支付'));
      expect(payStatusPromptText(1, timedOut: false), contains('支付成功，已到账'));
      expect(payStatusPromptText(2, timedOut: false), contains('已取消'));
      expect(payStatusPromptText(0, timedOut: true), contains('可能已过期'));
      expect(payStatusPromptText(0, timedOut: true), contains('继续确认'));
    },
  );

  test('status prompt sits at QR code, success dwells then auto refreshes', () {
    final src = File(
      'lib/features/xboard/balance_view.dart',
    ).readAsStringSync();
    final qrAt = src.indexOf('QrCodeView(data: paymentCode)');
    final promptAt = src.indexOf('payStatusPromptText(effectiveStatus');
    expect(qrAt, greaterThan(0));
    expect(promptAt, greaterThan(qrAt));
    expect(src, contains('Duration(seconds: 3)'));
    expect(src, contains('_pollCount > 100'));
    expect(src, contains('_timedOut = true'));
    expect(src, contains('继续确认'));
    expect(src, contains('Timer(const Duration(seconds: 2)'));
    expect(src, contains('_scheduleSuccessReturn()'));
  });
}

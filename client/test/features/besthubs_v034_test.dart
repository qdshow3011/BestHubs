import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mine page ticket entry hidden in pure VPN flavor, help keeps it', () {
    final mine = File('lib/views/main_tabs/mine_view.dart').readAsStringSync();
    final ticketAt = mine.indexOf('l10n.xboardTickets');
    expect(ticketAt, greaterThan(0));
    expect(mine.substring(0, ticketAt), contains('if (!isPureVpnFlavor)'));
    final help = File(
      'lib/features/quick_connect/help_view.dart',
    ).readAsStringSync();
    expect(help, contains('widget: const XboardTicketsView()'));
    expect(help, contains('我的—帮助—工单'));
  });

  test('about page core row hidden in pure VPN flavor', () {
    final about = File('lib/views/about.dart').readAsStringSync();
    final coreAt = about.indexOf('appLocalizations.core');
    expect(coreAt, greaterThan(0));
    expect(about.substring(0, coreAt), contains('if (!isPureVpnFlavor)'));
  });
}

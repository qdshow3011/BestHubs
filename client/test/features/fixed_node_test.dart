import 'package:shtong/features/fixed_node/logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fixed node setting', () {
    test('new users default to fixed mode, nothing locked', () {
      const setting = FixedNodeSetting();
      expect(setting.enabled, isTrue);
      expect(setting.active, isFalse);
      expect(setting.domains, containsAll(['x.com', 'chatgpt.com']));
    });

    test('encode/decode round-trips and tolerates junk', () {
      const setting = FixedNodeSetting(
        enabled: false,
        nodeName: 'JP-01',
        customDomains: ['example.com'],
        removedDomains: ['x.com'],
      );
      final decoded = FixedNodeSetting.decode(setting.encode());
      expect(decoded.enabled, isFalse);
      expect(decoded.nodeName, 'JP-01');
      expect(decoded.domains, contains('example.com'));
      expect(decoded.domains, isNot(contains('x.com')));
      expect(FixedNodeSetting.decode('junk').enabled, isTrue);
      expect(FixedNodeSetting.decode(null).nodeName, isNull);
    });

    test('domain normalization', () {
      expect(normalizeAccountDomain(' https://X.com/path '), 'x.com');
      expect(normalizeAccountDomain('*.example.com'), 'example.com');
      expect(normalizeAccountDomain('not a domain'), isNull);
      expect(normalizeAccountDomain('localhost'), isNull);
    });
  });

  group('rules and group', () {
    test('account domains route to the fixed group', () {
      expect(fixedNodeRules(['x.com', 'claude.ai']), [
        'DOMAIN-SUFFIX,x.com,$fixedNodeGroupName',
        'DOMAIN-SUFFIX,claude.ai,$fixedNodeGroupName',
      ]);
    });

    test('fallback group heads with the locked node', () {
      final group = fixedNodeGroupDefinition('JP-01', ['JP-02', 'JP-03']);
      expect(group['name'], fixedNodeGroupName);
      expect(group['type'], 'fallback');
      expect(group['proxies'], ['JP-01', 'JP-02', 'JP-03']);
      expect(group['lazy'], isFalse);
    });

    test('backups come from the same group, capped', () {
      final backups = fixedNodeBackups([
        ['US-01', 'US-02'],
        ['JP-01', 'JP-02', 'JP-03', 'JP-04', 'JP-05', 'JP-06', 'JP-07'],
      ], 'JP-01');
      expect(backups, ['JP-02', 'JP-03', 'JP-04', 'JP-05', 'JP-06']);
      expect(
        fixedNodeBackups([
          ['US-01'],
        ], 'JP-01'),
        isEmpty,
      );
    });
  });

  group('failover tracker', () {
    test('warns once per failover and re-arms on return', () {
      final tracker = FixedNodeFailoverTracker();
      bool update(String? exit) =>
          tracker.update(enabled: true, lockedNode: 'JP-01', currentExit: exit);
      expect(update('JP-01'), isFalse);
      expect(update('JP-02'), isTrue);
      expect(update('JP-02'), isFalse);
      expect(update('JP-03'), isFalse);
      expect(update('JP-01'), isFalse);
      expect(update('JP-02'), isTrue);
    });

    test('high delay only hints, never switches', () {
      expect(fixedNodeDelayIsHigh(null), isFalse);
      expect(fixedNodeDelayIsHigh(120), isFalse);
      expect(fixedNodeDelayIsHigh(fixedNodeHighDelayMs), isFalse);
      expect(fixedNodeDelayIsHigh(fixedNodeHighDelayMs + 1), isTrue);
    });

    test('silent when disabled or unlocked', () {
      final tracker = FixedNodeFailoverTracker();
      expect(
        tracker.update(
          enabled: false,
          lockedNode: 'JP-01',
          currentExit: 'JP-02',
        ),
        isFalse,
      );
      expect(
        tracker.update(enabled: true, lockedNode: null, currentExit: 'JP-02'),
        isFalse,
      );
      expect(
        tracker.update(enabled: true, lockedNode: 'JP-01', currentExit: null),
        isFalse,
      );
    });
  });
}

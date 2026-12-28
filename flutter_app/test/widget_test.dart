import 'package:flutter_test/flutter_test.dart';
import 'package:neoaccess/core/models.dart';

void main() {
  group('parseQuickTarget', () {
    test('parses user@host:port', () {
      final res = parseQuickTarget('root@192.168.1.50:2222');
      expect(res.username, 'root');
      expect(res.hostname, '192.168.1.50');
      expect(res.port, 2222);
      expect(res.protocol, isNull);
    });

    test('parses scheme://user@host', () {
      final res = parseQuickTarget('vnc://admin@mac-mini.local');
      expect(res.protocol, HostProtocol.vnc);
      expect(res.username, 'admin');
      expect(res.hostname, 'mac-mini.local');
      expect(res.port, isNull);
    });

    test('parses ssh command prefix', () {
      final res = parseQuickTarget('ssh ubuntu@prod.example.com');
      expect(res.protocol, HostProtocol.ssh);
      expect(res.username, 'ubuntu');
      expect(res.hostname, 'prod.example.com');
    });
  });
}

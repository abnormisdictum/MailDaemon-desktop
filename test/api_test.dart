import 'package:flutter_test/flutter_test.dart';
import 'package:maildaemon/api.dart';
import 'package:maildaemon/models.dart';

void main() {
  test('server addresses are normalized and https is required', () {
    expect(Api.normalize('mail.example.com', allowHttp: false), 'https://mail.example.com');
    expect(Api.normalize('https://mail.example.com/', allowHttp: false), 'https://mail.example.com');
    expect(Api.normalize('http://192.168.1.5:8080', allowHttp: false), isNull);
    expect(Api.normalize('http://192.168.1.5:8080', allowHttp: true), 'http://192.168.1.5:8080');
    expect(Api.normalize('', allowHttp: true), isNull);
  });

  test('messages parse with missing fields', () {
    final p = MessagePage.fromJson({
      'messages': [
        {'id': 'a', 'subject': '', 'from_address': 'x@y.z', 'seen': true}
      ],
      'next': '',
    });
    expect(p.messages.single.sender, 'x@y.z');
    expect(p.messages.single.subjectText, '(no subject)');
  });

  test('folder labels use the last path segment', () {
    final m = Mailbox.fromJson({'id': '1', 'account_id': 'a', 'name': 'Work/Clients', 'delimiter': '/', 'role': ''});
    expect(m.label, 'Clients');
  });
}

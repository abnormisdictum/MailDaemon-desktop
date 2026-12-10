import 'package:flutter_test/flutter_test.dart';
import 'package:maildaemon/api.dart';
import 'package:maildaemon/models.dart';
import 'package:maildaemon/threads.dart';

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

  test('folders form a tree with subfolders under their parents', () {
    Mailbox box(String id, String name, {String role = ''}) =>
        Mailbox.fromJson({'id': id, 'account_id': 'a', 'name': name, 'delimiter': '/', 'role': role});
    final boxes = [
      box('3', 'INBOX/Kivra/Old'),
      box('1', 'INBOX', role: 'inbox'),
      box('4', 'Sent', role: 'sent'),
      box('2', 'INBOX/Kivra'),
      box('5', 'INBOX/GitHub'),
    ];
    final rows = folderTree(boxes);
    expect([for (final r in rows) '${r.depth}:${r.box.label}'], ['0:Inbox', '1:GitHub', '1:Kivra', '2:Old', '0:Sent']);
    expect(rows.first.hasKids, isTrue);
    expect(rows.last.hasKids, isFalse);
    // Folding a folder hides what is under it.
    final folded = folderTree(boxes, folded: (id) => id == '2');
    expect([for (final r in folded) r.box.label], ['Inbox', 'GitHub', 'Kivra', 'Sent']);
  });

  test('an account describes its sync state in words', () {
    final ok = MailAccount.fromJson({'id': '1', 'name': 'A', 'sync_enabled': true, 'last_sync_ok_at': DateTime.now().toUtc().toIso8601String()});
    expect(ok.status.$1, startsWith('Synced'));
    final bad = MailAccount.fromJson({'id': '1', 'name': 'A', 'sync_enabled': true, 'last_sync_error': 'login failed'});
    expect(bad.status.$2, isTrue);
    final off = MailAccount.fromJson({'id': '1', 'name': 'A', 'sync_enabled': false});
    expect(off.status.$1, 'Automatic sync is off');
  });

  group('conversations', () {
    MessageSummary msg(String id, String subject, {String mid = '', String reply = '', String refs = '', String account = 'a'}) =>
        MessageSummary.fromJson({'id': id, 'account_id': account, 'subject': subject, 'message_id': mid, 'in_reply_to': reply, 'references': refs, 'date': '2026-12-10T10:00:00Z'});

    test('headers tie replies to the message they answer', () {
      final list = [
        msg('3', 'Re: Plans', mid: '<c@x>', reply: '<b@x>', refs: '<a@x> <b@x>'),
        msg('9', 'Lunch', mid: '<z@x>'),
        msg('2', 'Re: Plans', mid: '<b@x>', reply: '<a@x>', refs: '<a@x>'),
        msg('1', 'Plans', mid: '<a@x>'),
      ];
      final t = buildThreads(list);
      expect(t.length, 2);
      expect(t.first.ids, ['3', '2', '1']);
      expect(t.last.ids, ['9']);
      expect(t.first.count, 3);
    });

    test('replies to a message that is not in the list still group', () {
      final t = buildThreads([
        msg('1', 'Re: Offer', mid: '<r1@x>', reply: '<root@x>', refs: '<root@x>'),
        msg('2', 'Re: Offer', mid: '<r2@x>', reply: '<root@x>', refs: '<root@x>'),
      ]);
      expect(t.length, 1);
    });

    test('without headers a reply joins the same subject, unrelated mail does not', () {
      final t = buildThreads([
        msg('1', 'Re: Invoice 7'),
        msg('2', 'Invoice 7'),
        msg('3', 'Invoice 8'),
        msg('4', 'Invoice 8', account: 'b'),
      ]);
      expect([for (final x in t) x.ids], [
        ['1', '2'],
        ['3'],
        ['4']
      ]);
      expect(baseSubject('RE: Fwd:  Hello   there'), 'hello there');
    });
  });
}

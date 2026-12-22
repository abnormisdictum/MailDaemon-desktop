import 'package:flutter_test/flutter_test.dart';
import 'package:maildaemon/models.dart';
import 'package:maildaemon/spam.dart';

void main() {
  test('spam rules are known by what they do', () {
    expect(isSpamRule({'actions': [{'type': 'spam'}]}), isTrue);
    expect(isSpamRule(senderSpamRule('a@b.example', spam: false)), isTrue);
    expect(isSpamRule({'actions': [{'type': 'star'}]}), isFalse);
    expect(isSpamRule(null), isFalse);
  });

  test('a rule for a sender names the whole address', () {
    final r = senderSpamRule('a@b.example', spam: true);
    expect(((r['conditions'] as List).single as Map)['value'], '<a@b.example>');
    expect((senderSpamRule('${'x' * 200}@b.example', spam: true)['name'] as String).length, 100);
  });

  test('a message says why it is spam', () {
    MessageDetail d(Map<String, dynamic> j) => MessageDetail.fromJson({'id': '1', 'spam': true, ...j});
    expect(spamReason(d({'spam_by': 'user'})), 'You marked it as spam.');
    expect(spamReason(d({'spam_by': 'rule'})), 'A spam rule matched it.');
    expect(spamReason(d({'spam_by': 'filter', 'spam_score': 95, 'spam_reasons': ['the subject shouts']})),
        'Because the subject shouts. Spam score: 95 of 100.');
  });

  test('settings are read, with defaults', () {
    final f = SpamFilter.fromJson({'enabled': true, 'threshold': 97, 'learned': {'spam': 3, 'good': 8}});
    expect((f.enabled, f.action, f.spam, f.good, strictness(f.threshold)), (true, 'junk', 3, 8, 'Careful'));
  });
}

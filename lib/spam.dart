import 'models.dart';

/// The spam filter: the user's own settings, spam rules, and why a message
/// counts as spam. The filter itself runs on the server.
class SpamFilter {
  SpamFilter.fromJson(Map<String, dynamic> j)
      : enabled = j['enabled'] == true,
        threshold = (j['threshold'] as num?)?.toInt() ?? 90,
        action = (j['action'] as String?) ?? 'junk',
        markRead = j['mark_read'] == true,
        trustKnown = j['trust_known'] == true,
        learnFolders = j['learn_folders'] == true,
        useAi = j['use_ai'] == true,
        aiAvailable = j['ai_available'] == true,
        spam = _learned(j, 'spam'),
        good = _learned(j, 'good');

  final bool enabled, markRead, trustKnown, learnFolders, useAi, aiAvailable;
  final int threshold; // 50 to 99: this score or more is spam
  final String action; // junk, keep or delete
  final int spam, good; // how many messages of each kind it learned from

  static int _learned(Map<String, dynamic> j, String kind) => ((j['learned'] as Map<String, dynamic>?)?[kind] as num?)?.toInt() ?? 0;
}

String strictness(int threshold) => threshold >= 95
    ? 'Careful'
    : threshold >= 85
        ? 'Normal'
        : threshold >= 70
            ? 'Strict'
            : 'Very strict';

/// A spam rule says whether mail is spam, and nothing else.
bool isSpamRule(Map<String, dynamic>? rule) =>
    ((rule?['actions'] as List?) ?? const []).any((a) => a is Map && (a['type'] == 'spam' || a['type'] == 'not_spam'));

/// A rule that mail from one address is always spam, or never.
Map<String, dynamic> senderSpamRule(String address, {required bool spam}) {
  final name = '${spam ? 'Always' : 'Never'} spam: $address';
  return {
    'name': name.length > 100 ? name.substring(0, 100) : name,
    'account_id': '',
    'enabled': true,
    'match_all': true,
    'stop': false,
    'conditions': [
      {'field': 'from', 'op': 'contains', 'value': '<$address>'}
    ],
    'actions': [
      {'type': spam ? 'spam' : 'not_spam'}
    ],
  };
}

/// Why a message is marked as spam, in a sentence.
String spamReason(MessageDetail d) {
  if (d.spamBy == 'user') return 'You marked it as spam.';
  if (d.spamReasons.isEmpty) return 'A spam rule matched it.';
  final score = d.spamBy == 'filter' ? ' Spam score: ${d.spamScore} of 100.' : '';
  return 'Because ${d.spamReasons.join('; ')}.$score';
}

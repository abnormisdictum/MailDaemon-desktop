import 'models.dart';

/// A conversation: the messages of one thread that are in the list, in the
/// list's order (so the first is the one the sort puts first).
class MailThread {
  MailThread(this.messages);
  final List<MessageSummary> messages;
  MessageSummary get head => messages.first;
  int get count => messages.length;
  bool get unread => messages.any((m) => !m.seen);
  List<String> get ids => [for (final m in messages) m.id];
}

final _replyPrefix = RegExp(r'^\s*(re|fwd?|fw|aw|wg|sv|vs|antw|tr|rv)(\[\d+\])?\s*:\s*', caseSensitive: false);

/// The subject without Re:/Fwd: prefixes, for matching replies to the
/// message they answer.
String baseSubject(String s) {
  var t = s;
  while (true) {
    final n = t.replaceFirst(_replyPrefix, '');
    if (n == t) break;
    t = n;
  }
  return t.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

bool _isReply(String s) => _replyPrefix.hasMatch(s);

List<String> _ids(String s) {
  final found = RegExp(r'<([^<>\s]+)>').allMatches(s).map((m) => m.group(1)!.toLowerCase()).toList();
  if (found.isNotEmpty) return found;
  return s.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).map((x) => x.toLowerCase()).toList();
}

/// Groups messages into conversations, like mail programs do: by the
/// Message-ID, In-Reply-To and References headers (two messages that name
/// the same message are in one thread, even when that message is not in the
/// list), and a reply with the same subject as another message of the
/// account joins it when the headers are missing. Threads keep the order of
/// their first message in [list].
List<MailThread> buildThreads(List<MessageSummary> list) {
  final parent = List<int>.generate(list.length, (i) => i);
  int find(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  void union(int a, int b) {
    final x = find(a), y = find(b);
    if (x != y) parent[y < x ? x : y] = y < x ? y : x;
  }

  // Headers: every message id a message names (its own, its parent, its
  // references) ties it to the others naming the same one.
  final firstWith = <String, int>{};
  for (var i = 0; i < list.length; i++) {
    final m = list[i];
    final names = {
      ..._ids(m.messageId),
      ..._ids(m.inReplyTo),
      ..._ids(m.references),
    };
    for (final n in names) {
      final j = firstWith[n];
      if (j == null) {
        firstWith[n] = i;
      } else {
        union(i, j);
      }
    }
  }
  // No headers to go by: a reply joins messages of the same account with
  // the same subject.
  final bySubject = <String, List<int>>{};
  for (var i = 0; i < list.length; i++) {
    final key = baseSubject(list[i].subject);
    if (key.isEmpty) continue;
    bySubject.putIfAbsent('${list[i].accountId}\u0000$key', () => []).add(i);
  }
  for (final group in bySubject.values) {
    if (group.length < 2 || !group.any((i) => _isReply(list[i].subject))) continue;
    // Several unrelated messages can share a subject ("Invoice"); only
    // join the ones that answer, and the first message they answer.
    final replies = group.where((i) => _isReply(list[i].subject)).toList();
    final originals = group.where((i) => !_isReply(list[i].subject)).toList();
    for (final r in replies) {
      union(r, group.first);
    }
    if (originals.isNotEmpty && replies.isNotEmpty) union(originals.first, replies.first);
  }

  final order = <int>[];
  final groups = <int, List<MessageSummary>>{};
  for (var i = 0; i < list.length; i++) {
    final root = find(i);
    if (!groups.containsKey(root)) order.add(root);
    groups.putIfAbsent(root, () => []).add(list[i]);
  }
  return [for (final r in order) MailThread(groups[r]!)];
}

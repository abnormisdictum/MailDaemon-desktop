// The JSON the MailDaemon API speaks (see the server's README, "API").

String _s(Map<String, dynamic> j, String k) => (j[k] as String?) ?? '';
int _i(Map<String, dynamic> j, String k) => (j[k] as num?)?.toInt() ?? 0;
bool _b(Map<String, dynamic> j, String k) => (j[k] as bool?) ?? false;
List<Map<String, dynamic>> _l(Map<String, dynamic> j, String k) =>
    ((j[k] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();

class Bootstrap {
  Bootstrap(this.setupRequired, this.instanceName, this.sso);
  final bool setupRequired;
  final String instanceName;
  final bool sso;
  factory Bootstrap.fromJson(Map<String, dynamic> j) => Bootstrap(
      _b(j, 'setup_required'), _s(j, 'instance_name').isEmpty ? 'MailDaemon' : _s(j, 'instance_name'), _b(j, 'sso'));
}

class User {
  User(this.id, this.email, this.name, this.role, this.mustChangePassword);
  final String id, email, name, role;
  final bool mustChangePassword;
  factory User.fromJson(Map<String, dynamic> j) =>
      User(_s(j, 'id'), _s(j, 'email'), _s(j, 'name'), _s(j, 'role'), _b(j, 'must_change_password'));
}

class Me {
  Me(this.user, this.mfaRequired, this.platformAdmin);
  final User user;
  final bool mfaRequired, platformAdmin;
  factory Me.fromJson(Map<String, dynamic> j) => Me(
      User.fromJson((j['user'] as Map<String, dynamic>?) ?? const {}), _b(j, 'mfa_required'), _b(j, 'platform_admin'));
  bool get isAdmin => user.role == 'tenant_admin';
}

class LoginStep {
  LoginStep(this.mfaRequired, this.mfaToken, this.methods);
  final bool mfaRequired;
  final String mfaToken;
  final Map<String, bool> methods;
  factory LoginStep.fromJson(Map<String, dynamic> j) {
    final m = <String, bool>{};
    ((j['methods'] as Map?) ?? const {}).forEach((k, v) => m['$k'] = v == true);
    return LoginStep(_b(j, 'mfa_required'), _s(j, 'mfa_token'), m);
  }
}

class SessionInfo {
  SessionInfo(this.id, this.current);
  final String id;
  final bool current;
  factory SessionInfo.fromJson(Map<String, dynamic> j) => SessionInfo(_s(j, 'id'), _b(j, 'current'));
}

class MailAccount {
  MailAccount(this.id, this.name, this.email, this.lastSyncError);
  final String id, name, email, lastSyncError;
  factory MailAccount.fromJson(Map<String, dynamic> j) =>
      MailAccount(_s(j, 'id'), _s(j, 'name'), _s(j, 'email'), _s(j, 'last_sync_error'));
  String get label => name.isNotEmpty ? name : email;
}

class Mailbox {
  Mailbox(this.id, this.accountId, this.name, this.delimiter, this.role, this.total, this.unseen);
  final String id, accountId, name, delimiter, role;
  final int total, unseen;
  factory Mailbox.fromJson(Map<String, dynamic> j) => Mailbox(_s(j, 'id'), _s(j, 'account_id'), _s(j, 'name'),
      _s(j, 'delimiter'), _s(j, 'role'), _i(j, 'total'), _i(j, 'unseen'));

  String get label {
    if (role == 'inbox') return 'Inbox';
    if (delimiter.isEmpty) return name;
    final i = name.lastIndexOf(delimiter);
    final last = i < 0 ? name : name.substring(i + delimiter.length);
    return last.isEmpty ? name : last;
  }
}

class TagCount {
  TagCount(this.tag, this.count);
  final String tag;
  final int count;
  factory TagCount.fromJson(Map<String, dynamic> j) => TagCount(_s(j, 'tag'), _i(j, 'count'));
}

class MessageSummary {
  MessageSummary({
    required this.id,
    required this.accountId,
    required this.mailboxId,
    required this.subject,
    required this.fromName,
    required this.fromAddress,
    required this.date,
    required this.snippet,
    required this.hasAttachments,
    required this.seen,
    required this.starred,
    required this.importance,
    required this.tags,
  });
  final String id, accountId, mailboxId, subject, fromName, fromAddress, date, snippet;
  final bool hasAttachments, seen, starred;
  final int importance;
  final List<String> tags;

  factory MessageSummary.fromJson(Map<String, dynamic> j) => MessageSummary(
        id: _s(j, 'id'),
        accountId: _s(j, 'account_id'),
        mailboxId: _s(j, 'mailbox_id'),
        subject: _s(j, 'subject'),
        fromName: _s(j, 'from_name'),
        fromAddress: _s(j, 'from_address'),
        date: _s(j, 'date'),
        snippet: _s(j, 'snippet'),
        hasAttachments: _b(j, 'has_attachments'),
        seen: _b(j, 'seen'),
        starred: _b(j, 'starred'),
        importance: _i(j, 'importance'),
        tags: ((j['tags'] as List?) ?? const []).map((e) => '$e').toList(),
      );

  String get sender => fromName.isNotEmpty ? fromName : (fromAddress.isNotEmpty ? fromAddress : '(no sender)');
  String get subjectText => subject.trim().isEmpty ? '(no subject)' : subject;
}

class MessagePage {
  MessagePage(this.messages, this.next, this.total);
  final List<MessageSummary> messages;
  final String next;
  final int total;
  factory MessagePage.fromJson(Map<String, dynamic> j) =>
      MessagePage(_l(j, 'messages').map(MessageSummary.fromJson).toList(), _s(j, 'next'), _i(j, 'total'));
}

class Address {
  Address(this.field, this.name, this.address);
  final String field, name, address;
  factory Address.fromJson(Map<String, dynamic> j) => Address(_s(j, 'field'), _s(j, 'name'), _s(j, 'address'));
  String get display => name.isEmpty ? address : '$name <$address>';
}

class Part {
  Part(this.id, this.path, this.contentType, this.disposition, this.filename, this.contentId, this.multipart, this.size);
  final String id, path, contentType, disposition, filename, contentId;
  final bool multipart;
  final int size;
  factory Part.fromJson(Map<String, dynamic> j) => Part(_s(j, 'id'), _s(j, 'path'), _s(j, 'content_type'),
      _s(j, 'disposition'), _s(j, 'filename'), _s(j, 'content_id'), _b(j, 'multipart'), _i(j, 'content_size'));
}

class MessageDetail {
  MessageDetail({
    required this.id,
    required this.accountId,
    required this.mailboxId,
    required this.subject,
    required this.fromName,
    required this.fromAddress,
    required this.date,
    required this.seen,
    required this.starred,
    required this.importance,
    required this.tags,
    required this.messageId,
    required this.references,
    required this.textBody,
    required this.addresses,
    required this.parts,
    required this.format,
    required this.remote,
    required this.trackers,
  });
  final String id, accountId, mailboxId, subject, fromName, fromAddress, date, messageId, references, textBody, format;
  final bool seen, starred;
  final int importance, remote, trackers;
  final List<String> tags;
  final List<Address> addresses;
  final List<Part> parts;

  factory MessageDetail.fromJson(Map<String, dynamic> j) {
    final v = (j['view'] as Map<String, dynamic>?) ?? const {};
    return MessageDetail(
      id: _s(j, 'id'),
      accountId: _s(j, 'account_id'),
      mailboxId: _s(j, 'mailbox_id'),
      subject: _s(j, 'subject'),
      fromName: _s(j, 'from_name'),
      fromAddress: _s(j, 'from_address'),
      date: _s(j, 'date'),
      seen: _b(j, 'seen'),
      starred: _b(j, 'starred'),
      importance: _i(j, 'importance'),
      tags: ((j['tags'] as List?) ?? const []).map((e) => '$e').toList(),
      messageId: _s(j, 'message_id'),
      references: _s(j, 'references'),
      textBody: _s(j, 'text_body'),
      addresses: _l(j, 'addresses').map(Address.fromJson).toList(),
      parts: _l(j, 'parts').map(Part.fromJson).toList(),
      format: _s(v, 'format').isEmpty ? 'text' : _s(v, 'format'),
      remote: _i(v, 'remote'),
      trackers: _i(v, 'trackers'),
    );
  }

  String get sender => fromName.isNotEmpty ? fromName : (fromAddress.isNotEmpty ? fromAddress : '(no sender)');
  String get subjectText => subject.trim().isEmpty ? '(no subject)' : subject;
  List<Address> addressesOf(String field) => addresses.where((a) => a.field == field).toList();

  /// Attachments, leaving out images the HTML shows inline.
  List<Part> get attachments => parts.where((p) {
        final inlineImage = format == 'html' && p.contentId.isNotEmpty && p.disposition != 'attachment';
        return !p.multipart &&
            p.path.isNotEmpty &&
            !inlineImage &&
            (p.disposition == 'attachment' || p.filename.isNotEmpty || !p.contentType.startsWith('text/'));
      }).toList();
}

class BulkResult {
  BulkResult(this.done, this.failed);
  final int done, failed;
  factory BulkResult.fromJson(Map<String, dynamic> j) => BulkResult(_i(j, 'done'), ((j['failed'] as List?) ?? const []).length);
}

class SseEvent {
  SseEvent(this.name, this.data);
  final String name, data;
}

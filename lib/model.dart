import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'models.dart';
import 'notifier.dart';
import 'sso.dart';
import 'ui/util.dart' show openExternal;
import 'store.dart';

enum Phase { loading, needServer, signedOut, signedIn }

/// One block of the message list (Starred, Important, …).
class Section {
  Section(this.key, this.title, this.params);
  final String key;
  final String title;
  final Map<String, String> params;
  List<MessageSummary> items = [];
  String next = '';
  int total = 0;
  bool open = true;
  bool loading = false;
}

class AppModel extends ChangeNotifier {
  AppModel(this.store) {
    api = Api(store, onSignedOut: _signedOut);
  }
  final Store store;
  late final Api api;
  final Notifier notifier = Notifier();

  final FocusNode searchFocus = FocusNode();
  Phase phase = Phase.loading;
  String error = '';
  Bootstrap boot = Bootstrap(false, 'MailDaemon', false);
  Me? me;
  List<MailAccount> accounts = [];
  List<Mailbox> mailboxes = [];
  List<TagCount> tags = [];

  // What the list shows.
  String? mailboxId; // null with no tag: everything
  String? tag;
  String? accountId; // all mail of one account
  String search = '';
  // Filters and order, like the web interface; show, sort, grouped and
  // threaded are remembered.
  late String show = store.listShow; // '', unread, read, attachments
  late String sort = store.listSort; // date-desc, from-asc, …
  late bool grouped = store.listGrouped; // sections by star and importance
  late bool threaded = store.listThreaded; // conversations
  String fromFilter = '';
  String since = ''; // yyyy-mm-dd
  String until = '';
  int totalMatching = 0;
  List<Section> sections = [];
  final Set<String> selected = {};
  bool listLoading = false;
  String listError = '';
  int _listGen = 0;

  // The open message.
  String? openId;
  MessageDetail? detail;
  String? detailHtml;
  bool detailLoading = false;
  String detailError = '';
  bool showExternal = false;
  int _detailGen = 0;

  // Appearance, kept in the store.
  String get themeMode => store.themeMode;
  String get accent => store.accent;

  String? _mySession;
  int _streamGen = 0;
  Timer? _debounce;
  bool live = false;
  bool aiAvailable = false;

  // ---- starting and signing in ----

  Future<void> start() async {
    if (api.base == null) {
      phase = Phase.needServer;
      notifyListeners();
      return;
    }
    await _enter();
  }

  Future<void> _enter() async {
    phase = Phase.loading;
    error = '';
    notifyListeners();
    try {
      boot = await api.bootstrap();
      if (store.session != null) {
        me = await api.me();
        await _signedIn();
        return;
      }
      phase = Phase.signedOut;
    } on ApiException catch (e) {
      if (e.code == 'unauthenticated' || e.status == 401) {
        phase = Phase.signedOut;
      } else {
        error = e.message;
        phase = Phase.signedOut;
      }
    }
    notifyListeners();
  }

  /// Sets the server, after checking it answers like a MailDaemon.
  Future<void> chooseServer(String input, bool allowHttp) async {
    final url = Api.normalize(input, allowHttp: allowHttp);
    if (url == null) {
      throw ApiException(0, allowHttp ? 'Enter the address of your server.' : 'Enter an https:// address (or allow http:// for a server on your own network).');
    }
    final oldUrl = store.serverUrl;
    final oldHttp = store.allowHttp;
    await store.setAllowHttp(allowHttp);
    await store.setServerUrl(url);
    try {
      boot = await api.bootstrap();
    } catch (e) {
      await store.setServerUrl(oldUrl);
      await store.setAllowHttp(oldHttp);
      rethrow;
    }
    if (oldUrl != url) await store.setSession(null);
    phase = Phase.signedOut;
    notifyListeners();
  }

  Future<void> changeServer() async {
    await _stopStream();
    await store.setSession(null);
    await store.setServerUrl('');
    phase = Phase.needServer;
    notifyListeners();
  }

  Future<LoginStep> login(String email, String password) async {
    final step = await api.login(email, password);
    if (!step.mfaRequired) await _afterAuth();
    return step;
  }

  Future<void> mfa(String token, {String code = '', String recovery = ''}) async {
    await api.mfa(token, code: code, recovery: recovery);
    await _afterAuth();
  }

  /// Single sign-on in the system browser, returning through a loopback address.
  Future<void> ssoLogin(String email) async {
    await signInWithSso(api, email, openExternal);
    await _afterAuth();
  }

  Future<void> _afterAuth() async {
    me = await api.me();
    await _signedIn();
  }

  Future<void> _signedIn() async {
    phase = Phase.signedIn;
    mailboxId = null;
    tag = null;
    notifyListeners();
    try {
      final s = await api.sessions();
      _mySession = null;
      for (final e in s) {
        if (e.current) _mySession = e.id;
      }
    } catch (_) {
      _mySession = null;
    }
    try {
      final st = await api.getJson('/ai/status');
      aiAvailable = st is Map && st['available'] == true;
    } catch (_) {
      aiAvailable = false;
    }
    await refreshAll();
    _startStream();
  }

  Future<void> signOut() async {
    await _stopStream();
    try {
      await api.logout();
    } catch (_) {}
    _clearMail();
    phase = Phase.signedOut;
    notifyListeners();
  }

  void _signedOut() {
    _stopStream();
    _clearMail();
    phase = Phase.signedOut;
    error = 'You were signed out.';
    notifyListeners();
  }

  void _clearMail() {
    accounts = [];
    mailboxes = [];
    tags = [];
    sections = [];
    selected.clear();
    openId = null;
    detail = null;
    detailHtml = null;
    me = null;
  }

  // ---- loading ----

  Future<void> refreshAll() async {
    try {
      final r = await Future.wait([api.accounts(), api.mailboxes(), api.tags()]);
      accounts = r[0] as List<MailAccount>;
      mailboxes = r[1] as List<Mailbox>;
      tags = r[2] as List<TagCount>;
      mailboxes.sort((a, b) => _rank(a).compareTo(_rank(b)));
    } on ApiException catch (e) {
      listError = e.message;
    }
    notifyListeners();
    await loadList();
    if (openId != null) await _reloadDetail();
  }

  int _rank(Mailbox m) => switch (m.role) {
        'inbox' => 0,
        'drafts' => 1,
        'sent' => 2,
        'archive' => 3,
        'junk' => 4,
        'trash' => 5,
        _ => 6,
      };

  Map<String, String> get _base => {
        if (mailboxId != null) 'mailbox': mailboxId!,
        if (tag != null) 'tag': tag!,
        if (accountId != null && mailboxId == null) 'account': accountId!,
        if (search.trim().isNotEmpty) 'q': search.trim(),
        if (show == 'unread') 'unread': '1',
        if (show == 'read') 'unread': '0',
        if (show == 'attachments') 'attachments': '1',
        if (fromFilter.trim().isNotEmpty) 'from': fromFilter.trim(),
        if (since.isNotEmpty) 'since': since,
        if (until.isNotEmpty) 'until': until,
        'sort': sort.split('-').first,
        'order': sort.split('-').last,
        'limit': '50',
      };

  /// Whether a filter beyond the folder and search is on.
  bool get filtering => show.isNotEmpty || fromFilter.isNotEmpty || since.isNotEmpty || until.isNotEmpty;

  List<Section> _newSections() {
    if (!grouped) return [Section('all', 'Messages', {})];
    return [
      Section('starred', 'Starred', {'starred': '1'}),
      Section('important', 'Important', {'starred': '0', 'importance': '1'}),
      Section('other', 'Everything else', {'starred': '0', 'importance': '0'}),
      Section('low', 'Low priority', {'starred': '0', 'importance': '-1'}),
    ];
  }

  Future<void> loadList() async {
    final gen = ++_listGen;
    listLoading = true;
    listError = '';
    notifyListeners();
    final fresh = _newSections();
    // Keep collapsed sections collapsed across reloads.
    for (final s in fresh) {
      for (final o in sections) {
        if (o.key == s.key) s.open = o.open;
      }
    }
    try {
      await Future.wait(fresh.map((s) async {
        final page = await api.messages({..._base, ...s.params});
        s.items = page.messages;
        s.next = page.next;
        s.total = page.total;
      }));
      if (gen != _listGen) return;
      sections = fresh;
      totalMatching = fresh.fold(0, (n, s) => n + s.total);
      final ids = {for (final s in sections) ...s.items.map((m) => m.id)};
      selected.removeWhere((id) => !ids.contains(id));
    } on ApiException catch (e) {
      if (gen != _listGen) return;
      listError = e.message;
    }
    listLoading = false;
    notifyListeners();
  }

  Future<void> loadMore(Section s) async {
    if (s.loading || s.next.isEmpty) return;
    s.loading = true;
    notifyListeners();
    try {
      final page = await api.messages({..._base, ...s.params, 'after': s.next});
      final have = s.items.map((m) => m.id).toSet();
      s.items = [...s.items, ...page.messages.where((m) => !have.contains(m.id))];
      s.next = page.next;
      s.total = page.total;
    } on ApiException catch (e) {
      listError = e.message;
    }
    s.loading = false;
    notifyListeners();
  }

  void toggleSection(Section s) {
    s.open = !s.open;
    notifyListeners();
  }

  // ---- choosing what to look at ----

  void pickFolder({String? mailbox, String? tagName, String? account}) {
    mailboxId = mailbox;
    tag = tagName;
    accountId = account;
    selected.clear();
    notifyListeners();
    loadList();
  }

  void setSearch(String q) {
    search = q;
    selected.clear();
    loadList();
  }

  /// Changes the filters or the order and reloads the list. Null leaves a
  /// value as it is; the remembered ones are saved.
  void setView({String? show, String? sort, bool? grouped, bool? threaded, String? from, String? since, String? until}) {
    this.show = show ?? this.show;
    this.sort = sort ?? this.sort;
    this.grouped = grouped ?? this.grouped;
    this.threaded = threaded ?? this.threaded;
    fromFilter = from ?? fromFilter;
    this.since = since ?? this.since;
    this.until = until ?? this.until;
    store.setListPrefs(show: this.show, sort: this.sort, grouped: this.grouped, threaded: this.threaded);
    selected.clear();
    notifyListeners();
    loadList();
  }

  void clearFilters() => setView(show: '', from: '', since: '', until: '');

  String get title {
    if (tag != null) return '#$tag';
    if (mailboxId == null && accountId != null) {
      final a = accounts.where((a) => a.id == accountId);
      return a.isEmpty ? 'All mail' : 'All mail · ${a.first.label}';
    }
    if (mailboxId == null) return 'All mail';
    final m = mailboxes.where((m) => m.id == mailboxId);
    if (m.isEmpty) return 'Mail';
    final a = accounts.where((a) => a.id == m.first.accountId);
    return accounts.length > 1 && a.isNotEmpty ? '${m.first.label} · ${a.first.label}' : m.first.label;
  }

  // ---- the open message ----

  Future<void> open(String id) async {
    openId = id;
    detail = null;
    detailHtml = null;
    detailError = '';
    showExternal = false;
    notifyListeners();
    await _reloadDetail(markSeen: true);
  }

  void closeMessage() {
    openId = null;
    detail = null;
    detailHtml = null;
    notifyListeners();
  }

  Future<void> _reloadDetail({bool markSeen = false}) async {
    final id = openId;
    if (id == null) return;
    final gen = ++_detailGen;
    detailLoading = detail == null;
    notifyListeners();
    try {
      final d = await api.message(id);
      String? h;
      if (d.format == 'html') h = await api.html(id, external: showExternal || store.externalImages);
      if (gen != _detailGen) return;
      detail = d;
      detailHtml = h;
      detailError = '';
      if (markSeen && !d.seen) {
        try {
          await api.setSeen(id, true);
          _patchSeen([id], true);
          _refreshCounts();
        } catch (_) {}
      }
    } on ApiException catch (e) {
      if (gen != _detailGen) return;
      if (e.status == 404) {
        openId = null;
        detail = null;
      } else {
        detailError = e.message;
      }
    }
    detailLoading = false;
    notifyListeners();
  }

  Future<void> loadExternalImages() async {
    showExternal = true;
    await _reloadDetail();
  }

  void _patchSeen(List<String> ids, bool seen) {
    for (final s in sections) {
      s.items = [
        for (final m in s.items)
          if (ids.contains(m.id))
            MessageSummary(
              id: m.id, accountId: m.accountId, mailboxId: m.mailboxId, subject: m.subject, fromName: m.fromName,
              fromAddress: m.fromAddress, date: m.date, snippet: m.snippet, hasAttachments: m.hasAttachments,
              seen: seen, starred: m.starred, importance: m.importance, tags: m.tags,
              messageId: m.messageId, inReplyTo: m.inReplyTo, references: m.references, spam: m.spam,
            )
          else
            m
      ];
    }
  }

  Future<void> _refreshCounts() async {
    try {
      mailboxes = await api.mailboxes();
      mailboxes.sort((a, b) => _rank(a).compareTo(_rank(b)));
      tags = await api.tags();
      notifyListeners();
    } catch (_) {}
  }

  // ---- selection and actions ----

  /// Selects or unselects a whole conversation.
  void toggleSelectedAll(List<String> ids) {
    if (ids.every(selected.contains)) {
      selected.removeAll(ids);
    } else {
      selected.addAll(ids);
    }
    notifyListeners();
  }

  void toggleSelected(String id) {
    if (!selected.remove(id)) selected.add(id);
    notifyListeners();
  }

  void clearSelection() {
    selected.clear();
    notifyListeners();
  }

  void selectAllVisible() {
    for (final s in sections) {
      selected.addAll(s.items.map((m) => m.id));
    }
    notifyListeners();
  }

  bool isJunk(String mailboxId) => mailboxes.any((b) => b.id == mailboxId && b.role == 'junk');

  /// What the spam button does to messages: marks them, or takes the mark
  /// back when all of them are spam.
  String spamAction(Iterable<String> ids) {
    final wanted = ids.toSet();
    final list = sections.expand((s) => s.items).where((x) => wanted.contains(x.id));
    return list.isNotEmpty && list.every((x) => x.spam || isJunk(x.mailboxId)) ? 'not_spam' : 'spam';
  }

  /// Runs an action on the selection (or the given ids) and reloads.
  Future<String?> act(String type, {List<String>? ids, Map<String, Object?> extra = const {}}) async {
    final list = ids ?? selected.toList();
    if (list.isEmpty) return null;
    try {
      final r = await api.bulk(list, type, extra: extra);
      selected.clear();
      if (openId != null && list.contains(openId) && const {'delete', 'move', 'spam', 'not_spam'}.contains(type)) {
        openId = null;
        detail = null;
      }
      await refreshAll();
      return r.failed > 0 ? '${r.failed} of ${list.length} could not be changed.' : null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> deleteOne(String id, {required bool fromServer}) async {
    try {
      await api.deleteMessage(id, fromServer: fromServer);
      selected.remove(id);
      if (openId == id) {
        openId = null;
        detail = null;
      }
      await refreshAll();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> setSeen(String id, bool seen) async {
    try {
      await api.setSeen(id, seen);
      _patchSeen([id], seen);
      notifyListeners();
      _refreshCounts();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  /// Marks every unread message of a folder as read, here and on the server.
  Future<String?> markAllRead(Mailbox b) async {
    try {
      await api.bulkFilter({'mailbox': b.id, 'unread': '1'}, 'seen');
      await refreshAll();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> syncAccountNow(MailAccount a) async {
    try {
      await api.syncAccount(a.id);
    } catch (_) {}
    await refreshAll();
  }

  Future<void> syncNow() async {
    for (final a in accounts) {
      try {
        await api.syncAccount(a.id);
      } catch (_) {}
    }
  }

  // ---- live updates ----

  void _startStream() {
    final gen = ++_streamGen;
    () async {
      var first = true;
      while (gen == _streamGen && phase == Phase.signedIn) {
        try {
          await for (final e in api.events()) {
            if (gen != _streamGen) return;
            live = true;
            _onEvent(e, firstHello: first);
            if (e.name == 'hello') first = false;
          }
        } on ApiException catch (_) {
        } catch (_) {}
        live = false;
        if (gen != _streamGen) return;
        notifyListeners();
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }();
  }

  Future<void> _stopStream() async {
    _streamGen++;
    live = false;
    api.stopEvents();
  }

  void _onEvent(SseEvent e, {required bool firstHello}) {
    switch (e.name) {
      case 'hello':
        // After a reconnect we may have missed things: reload everything.
        if (!firstHello) _scheduleRefresh();
        notifyListeners();
      case 'mail':
        try {
          final j = jsonDecode(e.data);
          if (j is Map<String, dynamic>) _notifyMail(j);
        } catch (_) {}
        _scheduleRefresh();
      case 'changed':
        String origin = '';
        try {
          final j = jsonDecode(e.data);
          if (j is Map<String, dynamic>) origin = (j['origin'] as String?) ?? '';
        } catch (_) {}
        if (origin.isNotEmpty && origin == _mySession) return;
        _scheduleRefresh();
      case 'signedout':
        _signedOut();
    }
  }

  void _notifyMail(Map<String, dynamic> j) {
    if (!store.notifications) return;
    final count = (j['count'] as num?)?.toInt() ?? 0;
    final msgs = ((j['messages'] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();
    if (msgs.isEmpty) return;
    if (msgs.length == 1 && count <= 1) {
      final m = msgs.first;
      final from = ((m['from'] as String?) ?? '').isEmpty ? 'New mail' : m['from'] as String;
      final id = (m['id'] as String?) ?? '';
      notifier.show(from, ((m['subject'] as String?) ?? '').isEmpty ? '(no subject)' : m['subject'] as String,
          onSpam: id.isEmpty ? null : () => _spamFromNotification(id));
    } else {
      final lines = msgs.take(3).map((m) => '${m['from'] ?? ''}: ${m['subject'] ?? ''}').join('\n');
      notifier.show('${count > 0 ? count : msgs.length} new messages', lines);
    }
  }

  Future<void> _spamFromNotification(String id) async {
    final err = await act('spam', ids: [id]);
    if (err != null) notifier.show('Could not mark the message as spam', err);
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (phase == Phase.signedIn) refreshAll();
    });
  }

  // ---- sidebar sections ----

  bool isCollapsed(String key) => store.collapsed.contains(key);

  Future<void> toggleCollapsed(String key) async {
    final c = store.collapsed;
    if (!c.remove(key)) c.add(key);
    await store.setCollapsed(c);
    notifyListeners();
  }

  int get unreadInbox => mailboxes.where((b) => b.role == 'inbox').fold(0, (a, b) => a + b.unseen);

  // ---- settings ----

  Future<void> setCloseToTray(bool v) async {
    await store.setCloseToTray(v);
    notifyListeners();
  }


  Future<void> setTheme(String v) async {
    await store.setThemeMode(v);
    notifyListeners();
  }

  Future<void> setAccent(String v) async {
    await store.setAccent(v);
    notifyListeners();
  }

  Future<void> setNotifications(bool v) async {
    await store.setNotifications(v);
    notifyListeners();
  }

  Future<void> setExternalImages(bool v) async {
    await store.setExternalImages(v);
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    api.stopEvents();
    super.dispose();
  }
}

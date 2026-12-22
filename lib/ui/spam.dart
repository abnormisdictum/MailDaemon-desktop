import 'package:flutter/material.dart';

import '../api.dart';
import '../model.dart';
import '../models.dart';
import '../spam.dart';
import 'util.dart';

/// Marks as spam, or takes the mark back, whichever [type] is.
class SpamButton extends StatelessWidget {
  const SpamButton({super.key, required this.type, required this.onPressed, this.size = 24, this.compact = false});
  final String type; // spam or not_spam
  final VoidCallback onPressed;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) => IconButton(
        visualDensity: compact ? VisualDensity.compact : null,
        tooltip: spamLabel(type),
        icon: Icon(spamIcon(type), size: size),
        onPressed: onPressed,
      );
}

String spamLabel(String type) => type == 'spam' ? 'Mark as spam' : 'Not spam';
IconData spamIcon(String type) => type == 'spam' ? Icons.report_gmailerrorred_outlined : Icons.report_off_outlined;

/// Marks messages and says how it went.
Future<void> markSpam(BuildContext context, AppModel m, String type, List<String> ids) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final err = await m.act(type, ids: ids);
  final done = type == 'spam' ? 'Marked as spam. The filter learns from it.' : 'Marked as not spam.';
  messenger?.showSnackBar(SnackBar(content: Text(err ?? done)));
}

/// Saves a rule that mail from an address is always spam, or never.
Future<void> addSenderRule(BuildContext context, AppModel m, String address, {required bool spam}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var text = 'Spam rule added. You find it under Rules.';
  try {
    await m.api.sendJson('POST', '/mail/rules', senderSpamRule(address, spam: spam));
  } on ApiException catch (e) {
    text = e.message;
  }
  messenger?.showSnackBar(SnackBar(content: Text(text)));
}

/// Says why a message counts as spam, and takes the mark back.
class SpamBanner extends StatelessWidget {
  const SpamBanner({super.key, required this.detail, required this.onNotSpam});
  final MessageDetail detail;
  final VoidCallback onNotSpam;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.onErrorContainer;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(6)),
      child: Row(children: [
        Icon(Icons.report_gmailerrorred_outlined, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('This message is marked as spam.', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            Text(spamReason(detail), style: TextStyle(color: color)),
          ]),
        ),
        TextButton(onPressed: onNotSpam, child: Text('Not spam', style: TextStyle(color: color, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

const _actions = {
  'junk': 'Move it to the Junk folder',
  'keep': 'Leave it where it is, marked as spam',
  'delete': 'Delete it, also on the mail server',
};

/// The spam filter's settings. Every change is saved at once.
class SpamSettings extends StatefulWidget {
  const SpamSettings({super.key, required this.model});
  final AppModel model;
  @override
  State<SpamSettings> createState() => _SpamSettingsState();
}

class _SpamSettingsState extends State<SpamSettings> {
  SpamFilter? _filter;
  double? _dragging; // the slider's place while it is moved
  int _asked = 0; // makes the menu show the saved choice again after a refusal
  String _error = '';

  @override
  void initState() {
    super.initState();
    _call('GET', '/mail/spam');
  }

  Future<void> _call(String method, String path, [Object? body]) async {
    try {
      final j = await widget.model.api.sendJson(method, path, body);
      if (mounted && j is Map<String, dynamic>) setState(() => _filter = SpamFilter.fromJson(j));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_filter == null) {
        setState(() => _error = e.message);
      } else {
        snack(context, e.message);
      }
    }
    if (mounted) setState(() => _dragging = null);
  }

  Future<void> _save(String field, Object value) => _call('PUT', '/mail/spam', {field: value});

  Future<void> _setAction(String action) async {
    final sure = action != 'delete' ||
        await confirm(context, 'Delete spam at once?',
            'Mail the filter takes for spam, and mail you mark as spam, is deleted for good, here and on the mail server. A mistake cannot be undone.',
            yes: 'Delete spam');
    if (sure && mounted) await _save('action', action);
  }

  Future<void> _forget() async {
    if (!await confirm(context, 'Forget everything it learned?', 'The filter starts over. Your settings and spam rules stay.', yes: 'Forget')) return;
    await _call('DELETE', '/mail/spam/learned');
    await _call('GET', '/mail/spam');
  }

  Widget _switch(String title, String help, bool value, String field, {bool enabled = true}) => SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: help.isEmpty ? null : Text(help),
        value: value,
        onChanged: enabled ? (v) => _save(field, v) : null,
      );

  /// From careful to strict; the server's threshold runs the other way.
  Widget _slider(SpamFilter f) {
    final position = _dragging ?? 149.0 - f.threshold;
    final threshold = 149 - position.round();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('How strict'),
      Row(children: [
        const Text('Careful'),
        Expanded(
          child: Slider(
            min: 50,
            max: 99,
            value: position,
            label: strictness(threshold),
            semanticFormatterCallback: (v) => strictness(149 - v.round()),
            onChanged: (v) => setState(() => _dragging = v),
            onChangeEnd: (v) => _save('threshold', 149 - v.round()),
          ),
        ),
        const Text('Strict'),
      ]),
      Text('${strictness(threshold)}: mail with a spam score of $threshold or more (of 100) is spam.', style: Theme.of(context).textTheme.bodySmall),
    ]);
  }

  Widget _what(SpamFilter f) => DropdownButtonFormField<String>(
        key: ValueKey((f.action, _asked)),
        initialValue: _actions.containsKey(f.action) ? f.action : null,
        decoration: const InputDecoration(labelText: 'What to do with spam', border: OutlineInputBorder(), isDense: true),
        items: [for (final e in _actions.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) async {
          if (v == null || v == f.action) return;
          await _setAction(v);
          if (mounted) setState(() => _asked++);
        },
      );

  Widget _learned(SpamFilter f) {
    final few = (f.spam < f.good ? f.spam : f.good) < 10 ? ' It judges by words once it knows 10 of each.' : '';
    return Row(children: [
      Expanded(child: Text('Learned from ${f.spam} spam and ${f.good} good messages.$few', style: Theme.of(context).textTheme.bodySmall)),
      TextButton(onPressed: f.spam + f.good > 0 ? _forget : null, child: const Text('Forget')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final f = _filter;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: f == null
            ? (_error.isEmpty ? const LinearProgressIndicator() : Text(_error))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _switch('Filter new mail for spam', f.enabled ? '' : 'Spam rules still apply.', f.enabled, 'enabled'),
                if (f.enabled) ...[
                  _slider(f),
                  const SizedBox(height: 14),
                  _what(f),
                  _switch('Mark spam as read', 'So it does not count as unread.', f.markRead, 'mark_read'),
                  _switch('Trust people I wrote to', "Unless the sender's address looks forged.", f.trustKnown, 'trust_known'),
                  _switch('Learn from my folders', 'From mail in Junk, and from mail you read and kept, after two days. It always learns from what you mark.', f.learnFolders, 'learn_folders'),
                  _switch(
                    'Ask the AI model when unsure',
                    f.aiAvailable ? 'Those messages and their notifications can take up to half a minute longer.' : 'AI is not available to you. The filter works without it.',
                    f.useAi && f.aiAvailable,
                    'use_ai',
                    enabled: f.aiAvailable,
                  ),
                  _learned(f),
                ],
              ]),
      ),
    );
  }
}

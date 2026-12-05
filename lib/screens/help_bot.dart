import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'growth_screens.dart' show openWhatsApp;

const _helpUrl =
    'https://europe-west2-meghna-marketing.cloudfunctions.net/aiHelp';

/// Conversation kept while the app is open.
final List<(String, String)> _chat = []; // (role: user|model, text)

/// Opens the AI help assistant (works before and after signing in).
Future<void> showHelpBot(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.85,
        child: _HelpBot(),
      ),
    );

/// Small round "Help" button.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, this.navigatorKey});
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => FloatingActionButton.small(
        // No tooltip/hero here: this button sits above the app's navigator.
        heroTag: null,
        onPressed: () {
          final c = navigatorKey?.currentContext ?? context;
          showHelpBot(c);
        },
        child: const Icon(Icons.support_agent),
      );
}

class _HelpBot extends StatefulWidget {
  const _HelpBot();

  @override
  State<_HelpBot> createState() => _HelpBotState();
}

class _HelpBotState extends State<_HelpBot> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;

  bool get _signedIn => FirebaseAuth.instance.currentUser != null;

  List<String> get _suggestions => _signedIn
      ? const [
          'What does Local SEO show?',
          'How do I approve posts?',
          'How do I get more reviews?',
          'How do I add Face ID?',
        ]
      : const [
          'How do I create an account?',
          'I forgot my password',
          'I did not get the email',
          'What is this app for?',
        ];

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _chat.add(('user', q));
      _busy = true;
    });
    _text.clear();
    _down();
    try {
      final res = await http
          .post(Uri.parse(_helpUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'signedIn': _signedIn,
                'messages': [
                  for (final m in _chat.length > 10
                      ? _chat.sublist(_chat.length - 10)
                      : _chat)
                    {'role': m.$1, 'text': m.$2}
                ],
              }))
          .timeout(const Duration(seconds: 60));
      final j = jsonDecode(res.body);
      final reply = res.statusCode == 200
          ? '${j['reply']}'.replaceAll('**', '').replaceAll('__', '')
          : '${j is Map ? j['error'] : 'Something went wrong.'}';
      setState(() => _chat.add(('model', reply)));
    } catch (_) {
      setState(() => _chat.add((
            'model',
            'Sorry, I could not answer right now. Please message the team on WhatsApp.'
          )));
    } finally {
      if (mounted) setState(() => _busy = false);
      _down();
    }
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(children: [
            CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(Icons.support_agent, color: scheme.onPrimaryContainer)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Help assistant', style: t.titleMedium),
                  Text('Ask anything about signing in or using the app',
                      style: t.bodySmall),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => openWhatsApp('Hi, I need help with the Meghna Marketing app.'),
              icon: const Icon(Icons.chat, size: 18),
              label: const Text('Message the team'),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            children: [
              _bubble(context, 'model',
                  'Hi! I can help you sign in, set up your account, and explain any screen. '
                  'I will never ask for your password.'),
              for (final m in _chat) _bubble(context, m.$1, m.$2),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                ),
              if (_chat.isEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in _suggestions)
                    ActionChip(label: Text(s), onPressed: () => _ask(s)),
                ]),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                  decoration: const InputDecoration(
                      hintText: 'Type your question',
                      border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _busy ? null : () => _ask(_text.text),
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(BuildContext context, String role, String text) {
    final scheme = Theme.of(context).colorScheme;
    final mine = role == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(text),
      ),
    );
  }
}

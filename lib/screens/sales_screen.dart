import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Sales Coach: the restaurant pitch script (Chris Voss method), objection
/// replies, WhatsApp follow-ups, a strategy planner (Richard Rumelt) and
/// book lessons. Same content as docs/sales in the meghna-marketing repo.
class SalesScreen extends StatelessWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        Card(
          child: ListTile(
            leading: Icon(Icons.lightbulb_outline),
            title: Text('Lead with the free Health Check. Get them talking, '
                'wait for "That\'s right", then offer the next step.'),
          ),
        ),
        _Heading('Pocket card'),
        _PocketCard(),
        _Heading('Pitch, step by step'),
        _PitchSteps(),
        _Heading('Objections'),
        _Objections(),
        _Heading('WhatsApp follow-ups'),
        _FollowUps(),
        _Heading('Plan a campaign'),
        _StrategyPlanner(),
        _Heading('Book lessons'),
        _BookLessons(),
        SizedBox(height: 24),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

void _copy(BuildContext context, String text) {
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Copied')));
}

// ------------------------------------------------------------ Pocket card

class _PocketCard extends StatelessWidget {
  const _PocketCard();

  static const _lines = [
    'Open: "Is now a bad time?"',
    'Disarm: say their objections first.',
    'Ask "How…" or "What…", then stay quiet.',
    'Mirror their last words. Label their feelings.',
    'Wait for "That\'s right".',
    'Offer the free Health Check: "Would it be a terrible idea…?"',
    'Get the WhatsApp number.',
    'Never argue, never discount on the spot, never claim results you '
        'can\'t show.',
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < _lines.length; i++)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 12, child: Text('${i + 1}')),
                title: Text(_lines[i]),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Pitch steps

class _Step {
  const _Step(this.title, this.say, this.tip);
  final String title;
  final String say;
  final String tip;
}

class _PitchSteps extends StatelessWidget {
  const _PitchSteps();

  static const _steps = [
    _Step(
      'Before you go in',
      'Go at 3–5pm on a weekday, never during service. Check their Google '
          'profile, reviews and Instagram first and note 2–3 real problems. '
          'Have the Health Check ready on your phone.',
      'Your one true proof: you run the marketing for Meghna Grill in '
          'St John\'s Wood. Only claim results you can show.',
    ),
    _Step(
      '1. Opening',
      '"Hi, is the owner around? … Hi, I\'m Yuvaraj. I run a restaurant '
          'myself, Meghna Grill in St John\'s Wood. Is now a bad time for two '
          'minutes?"',
      'If it is a bad time: "Would it be a bad idea if I came back Thursday '
          'afternoon?"',
    ),
    _Step(
      '2. Accusation audit',
      '"You probably get people walking in every week trying to sell you '
          'marketing. You\'ve maybe paid an agency before and seen nothing '
          'for it. And you\'re busy running a kitchen. I\'m not here to sell '
          'you anything today."',
      'Then pause. Saying their doubts first lowers their guard.',
    ),
    _Step(
      '3. Discovery questions',
      '"How are most of your new customers finding you right now?"\n'
          '"What\'s been the hardest part of getting people through the door?"\n'
          '"How are the delivery apps working out for you?"\n'
          '"What have you tried for marketing so far? How did it go?"',
      'Ask two or three, not all. Mirror their last words ("Dead?") and '
          'label feelings ("It sounds like the weekends carry the whole '
          'business"). Wait for "That\'s right".',
    ),
    _Step(
      '4. Show one real problem',
      '"I had a look at your Google profile before coming in. You\'ve got '
          'some lovely reviews, but about a dozen haven\'t had a reply, and '
          'your last photo is from last year. Google notices that when it '
          'decides who to show on Maps."',
      'One or two problems is enough. Be specific and kind. Never make one '
          'up.',
    ),
    _Step(
      '5. Offer the free Health Check',
      '"Would it be a terrible idea if I ran a free health check on your '
          'restaurant? It scores your Google profile, reviews, photos and '
          'social pages, and shows what\'s costing you customers. You keep '
          'the report whether you work with me or not."',
      'Then: "What\'s the best number to send it to on WhatsApp?"',
    ),
    _Step(
      '6. When you bring the report back',
      '"What stood out to you?"\n'
          '"How would you like to handle these: fix them yourself, or have me '
          'take them on?"\n'
          '"Would it be unreasonable to try one month and judge it on the '
          'results?"',
      'Let them choose what matters. Don\'t push a big package.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final s in _steps)
            ExpansionTile(
              title: Text(s.title),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(s.say,
                    style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 8),
                Text(s.tip, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- Objections

class _Objections extends StatefulWidget {
  const _Objections();

  @override
  State<_Objections> createState() => _ObjectionsState();
}

class _ObjectionsState extends State<_Objections> {
  static const _replies = {
    'Too expensive': '"It sounds like you\'ve had to watch every pound this '
        'year." (pause) "How would you know if marketing was paying for '
        'itself?"',
    'Tried an agency': '"It seems like you paid and got nothing back." '
        '(pause) "What did they actually do?" … "That\'s exactly why I start '
        'with a free check. You see the problems before you spend anything."',
    'Nephew does it': '"That\'s great. Family you can trust." (pause) "How '
        'much time does he get for it?" Offer the parts he doesn\'t do: '
        'Google profile, review replies, Maps.',
    'No time': '"It sounds like you\'re stretched thin already." (pause) '
        '"That\'s the point. I handle it, you cook."',
    'Send me info': '"Happy to. What would you need to see in it to know if '
        'it\'s worth a conversation?"',
  };

  String _picked = 'Too expensive';

  @override
  Widget build(BuildContext context) {
    final reply = _replies[_picked]!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in _replies.keys)
                  ChoiceChip(
                    label: Text(k),
                    selected: k == _picked,
                    onSelected: (_) => setState(() => _picked = k),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SelectableText(reply,
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text('Label, pause, then ask a How or What question. Never argue.',
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- Follow-ups

class _FollowUps extends StatelessWidget {
  const _FollowUps();

  static const _messages = [
    (
      'Same day, after the visit',
      'Hi [name], Yuvaraj here from Meghna Grill. Thanks for your time '
          'today. I\'ll send your free health check by [day]. No obligation '
          'at all.'
    ),
    (
      'With the report',
      'Hi [name], here\'s the health check for [restaurant]. The big one is '
          '[one specific problem]. Happy to talk it through whenever suits '
          'you.'
    ),
    (
      'No reply after 5–7 days',
      'Hi [name], have you given up on sorting the Google profile for now?'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (final m in _messages)
            ListTile(
              title: Text(m.$1),
              subtitle: Text(m.$2),
              isThreeLine: true,
              trailing: IconButton(
                tooltip: 'Copy',
                icon: const Icon(Icons.copy),
                onPressed: () => _copy(context, m.$2),
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------- Strategy planner

class _StrategyPlanner extends StatefulWidget {
  const _StrategyPlanner();

  @override
  State<_StrategyPlanner> createState() => _StrategyPlannerState();
}

class _StrategyPlannerState extends State<_StrategyPlanner> {
  final _diagnosis = TextEditingController();
  final _policy = TextEditingController();
  final _actions = TextEditingController();

  @override
  void dispose() {
    _diagnosis.dispose();
    _policy.dispose();
    _actions.dispose();
    super.dispose();
  }

  String get _plan => 'Diagnosis: ${_diagnosis.text.trim()}\n'
      'Guiding policy: ${_policy.text.trim()}\n'
      'Actions:\n${_actions.text.trim()}';

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Good Strategy Bad Strategy: one problem, one approach, '
                'and only actions that support it.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              controller: _diagnosis,
              decoration: const InputDecoration(
                labelText: '1. Diagnosis: the one real problem',
                hintText: 'Locals within 1 mile don\'t know we have a new '
                    'owner and new food',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _policy,
              decoration: const InputDecoration(
                labelText: '2. Guiding policy: the one approach',
                hintText: 'Win the nearest streets first',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _actions,
              decoration: const InputDecoration(
                labelText: '3. Actions that support it (one per line)',
                border: OutlineInputBorder(),
              ),
              maxLines: 4,
            ),
            const SizedBox(height: 12),
            Text('Cut anything that doesn\'t serve the diagnosis. A list of '
                'goals is not a strategy.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => _copy(context, _plan),
                icon: const Icon(Icons.copy),
                label: const Text('Copy plan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- Book lessons

class _BookLessons extends StatelessWidget {
  const _BookLessons();

  static const _books = [
    (
      'Never Split the Difference',
      'Chris Voss',
      'Selling and negotiating: How/What questions, labels, mirrors, saying '
          'their objections first, and no-oriented questions. Use it for '
          'pitches, delivery apps, suppliers and landlords.'
    ),
    (
      'Good Strategy Bad Strategy',
      'Richard Rumelt',
      'Focus: name the one real problem, choose one approach, take only '
          'actions that support it.'
    ),
    (
      'The Hard Thing About Hard Things',
      'Ben Horowitz',
      'Running the business: hard calls on staff and money, made early and '
          'said plainly. Keep going when results are slow.'
    ),
    (
      '\$100M Offers (to read next)',
      'Alex Hormozi',
      'Build offers people find hard to refuse, for Meghna Grill deals and '
          'Meghna Marketing packages.'
    ),
    (
      'Building a StoryBrand (to read next)',
      'Donald Miller',
      'Clear wording for the website, Google profile and posts. The customer '
          'is the hero.'
    ),
    (
      'This Is Marketing (to read next)',
      'Seth Godin',
      'Pick the smallest group of customers you can truly serve.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final b in _books)
            ExpansionTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(b.$1),
              subtitle: Text(b.$2),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(b.$3)],
            ),
        ],
      ),
    );
  }
}

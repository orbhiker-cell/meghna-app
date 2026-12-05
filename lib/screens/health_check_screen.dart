import 'package:flutter/material.dart';

/// One answer choice for a check, worth some points.
class Choice {
  const Choice(this.label, this.points);
  final String label;
  final int points;
}

/// One check in the rubric. The highest choice sets the points available.
class Check {
  const Check(this.question, this.choices);
  final String question;
  final List<Choice> choices;
  int get max => choices.map((c) => c.points).reduce((a, b) => a > b ? a : b);
}

class CheckSection {
  const CheckSection(this.title, this.checks);
  final String title;
  final List<Check> checks;
}

const _yesNo3 = [Choice('Yes', 3), Choice('No', 0)];

Check yn(String q, int pts) =>
    Check(q, [Choice('Yes', pts), const Choice('No', 0)]);

/// Same 100-point rubric as the Restaurant Health Check skill.
final List<CheckSection> rubric = [
  CheckSection('Google Business Profile (25)', [
    yn('Correct primary category for the cuisine', 4),
    const Check('Hours present, incl. holiday hours', _yesNo3),
    const Check('Description mentions cuisine and area', _yesNo3),
    yn('20+ photos, some added in last 90 days', 5),
    const Check('Menu link or menu photos', _yesNo3),
    yn('Website plus booking and/or order link', 4),
    const Check('A post in the last 30 days', _yesNo3),
  ]),
  const CheckSection('Reviews (25)', [
    Check('Google rating', [
      Choice('4.6 or higher', 8),
      Choice('4.3 - 4.5', 6),
      Choice('4.0 - 4.2', 3),
      Choice('Under 4.0', 0),
    ]),
    Check('New reviews in last 90 days', [
      Choice('15 or more', 7),
      Choice('5 - 14', 4),
      Choice('1 - 4', 2),
      Choice('None', 0),
    ]),
    Check('Owner reply rate on recent reviews', [
      Choice('80% or more', 6),
      Choice('40 - 79%', 3),
      Choice('Under 40%', 0),
    ]),
    Check('Negative reviews answered politely',
        [Choice('Yes', 4), Choice('No', 0)]),
  ]),
  const CheckSection('Maps visibility (15)', [
    Check('Position for main search, from the business', [
      Choice('Top 3', 10),
      Choice('4 - 10', 5),
      Choice('Lower / not found', 0),
    ]),
    Check('Position about 1 km away', [
      Choice('Top 3', 5),
      Choice('4 - 10', 2),
      Choice('Not found', 0),
    ]),
  ]),
  CheckSection('Website (15)', [
    yn('Loads and works on mobile', 4),
    const Check('Phone, address, hours on home page', _yesNo3),
    const Check('Menu as a web page (not only PDF)', _yesNo3),
    const Check('Clear Book / Order / Call button', _yesNo3),
    yn('Business schema markup on the website', 2),
  ]),
  CheckSection('Delivery apps (10)', [
    yn('Listed on Uber Eats, Deliveroo and/or Just Eat', 4),
    const Check('App ratings 4.5+', _yesNo3),
    const Check('Photos on most menu items', _yesNo3),
  ]),
  CheckSection('Social media (5)', [
    const Check('Instagram/Facebook post in last 30 days', _yesNo3),
    yn('Book/order link in bio', 2),
  ]),
  CheckSection('AI search (5)', [
    yn('Mentioned when asking AI for the best business of this kind in the area', 5),
  ]),
];

/// Interactive scoring form. Unanswered checks count as "not checked"
/// and the score is scaled to the points that were checked.
class HealthCheckScreen extends StatefulWidget {
  const HealthCheckScreen({super.key});

  @override
  State<HealthCheckScreen> createState() => _HealthCheckScreenState();
}

class _HealthCheckScreenState extends State<HealthCheckScreen> {
  final _name = TextEditingController();
  final Map<Check, Choice> _answers = {};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int get _scored => _answers.values.fold(0, (sum, c) => sum + c.points);
  int get _available => _answers.keys.fold(0, (sum, c) => sum + c.max);

  int get _score =>
      _available == 0 ? 0 : ((_scored / _available) * 100).round();

  String get _grade {
    final s = _score;
    if (s >= 85) return 'Excellent';
    if (s >= 70) return 'Good';
    if (s >= 50) return 'Needs work';
    return 'Urgent attention';
  }

  /// Checks with the most points still to win, for the "Top 3 fixes" list.
  List<(Check, int)> get _topFixes {
    final gaps = <(Check, int)>[
      for (final e in _answers.entries)
        if (e.key.max - e.value.points > 0) (e.key, e.key.max - e.value.points)
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return gaps.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Business name and area',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Text('$_score',
                  style: text.displayMedium
                      ?.copyWith(color: scheme.onPrimaryContainer)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_answers.isEmpty ? 'Start answering below' : _grade,
                        style: text.titleMedium
                            ?.copyWith(color: scheme.onPrimaryContainer)),
                    Text(
                      '$_scored of $_available points checked'
                      '${_available < 100 ? ' (scaled to 100)' : ''}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        if (_topFixes.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Top fixes', style: text.titleMedium),
          for (final f in _topFixes)
            ListTile(
              dense: true,
              leading: const Icon(Icons.trending_up),
              title: Text(f.$1.question),
              trailing: Text('+${f.$2} pts'),
            ),
        ],
        const SizedBox(height: 8),
        for (final section in rubric)
          ExpansionTile(
            title: Text(section.title),
            initiallyExpanded: section == rubric.first,
            children: [
              for (final check in section.checks)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(check.question),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final choice in check.choices)
                          ChoiceChip(
                            label: Text(choice.label),
                            selected: _answers[check] == choice,
                            onSelected: (on) => setState(() {
                              if (on) {
                                _answers[check] = choice;
                              } else {
                                _answers.remove(check);
                              }
                            }),
                          ),
                      ]),
                    ],
                  ),
                ),
            ],
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _answers.isEmpty ? null : _showReport,
          icon: const Icon(Icons.description_outlined),
          label: const Text('Create report text'),
        ),
      ],
    );
  }

  void _showReport() {
    final name = _name.text.trim().isEmpty ? 'Your business' : _name.text;
    final fixes = _topFixes
        .map((f) => '- ${f.$1.question} (+${f.$2} points)')
        .join('\n');
    final report = 'Business Health Check - $name\n\n'
        'Score: $_score/100 ($_grade)\n\n'
        'Top fixes:\n$fixes\n\n'
        'Want help fixing these? Yuvaraj, Meghna Marketing - 020 7624 2595.';

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Report'),
        content: SingleChildScrollView(child: SelectableText(report)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

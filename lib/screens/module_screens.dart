import 'package:flutter/material.dart';

import '../data/demo_data.dart';

/// Shared layout: a padded scrolling list with an optional note on top.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.note});
  final List<Widget> children;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (note != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(note!),
            ),
          ),
        ...children,
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

// ---------------------------------------------------------------- Google

class GoogleProfileScreen extends StatefulWidget {
  const GoogleProfileScreen({super.key});

  @override
  State<GoogleProfileScreen> createState() => _GoogleProfileScreenState();
}

class _GoogleProfileScreenState extends State<GoogleProfileScreen> {
  final Map<String, bool> _items = {
    'Primary category: Indian restaurant': true,
    'Opening hours and holiday hours': true,
    'Description with cuisine and area': true,
    'Menu link': true,
    'Order links: Toast, Uber Eats, Deliveroo': true,
    'Booking link (Reserve with Google)': false,
    'Photo added this week': false,
    'Post this week': false,
  };
  final _post = TextEditingController();

  @override
  void dispose() {
    _post.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _items.values.where((v) => v).length;
    return _Page(
      note: 'Profile checklist and weekly post. Posts use plain food photos '
          'with no text on the image.',
      children: [
        LinearProgressIndicator(value: done / _items.length),
        const SizedBox(height: 4),
        Text('$done of ${_items.length} done'),
        const _Heading('Profile checklist'),
        for (final e in _items.entries)
          CheckboxListTile(
            value: e.value,
            title: Text(e.key),
            onChanged: (v) => setState(() => _items[e.key] = v ?? false),
          ),
        const _Heading('Weekly Google post'),
        TextField(
          controller: _post,
          maxLines: 4,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'e.g. Fresh ghee dosa, made to order every day. '
                'Order online or visit us in St John\'s Wood.',
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.schedule_send),
          label: const Text('Queue post'),
          onPressed: () {
            if (_post.text.trim().isEmpty) return;
            _post.clear();
            _toast(context, 'Post queued (demo - connect Google to publish)');
          },
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- Reviews

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  late final List<Review> _reviews = [...DemoData.reviews];
  final Set<Review> _repliedNow = {};

  String _draft(Review r) {
    const place = "Meghna Grill in St John's Wood";
    if (r.stars >= 4) {
      return 'Thank you so much for your kind words! We\'re delighted you '
          'enjoyed your meal at $place. We look forward to welcoming you '
          'back soon.';
    }
    return 'Thank you for your feedback, and we\'re sorry your experience '
        'wasn\'t up to our usual standard. We\'d love to put this right - '
        'please call us on 020 7624 2595 so we can help.';
  }

  @override
  Widget build(BuildContext context) {
    final waiting =
        _reviews.where((r) => !r.replied && !_repliedNow.contains(r)).length;
    return _Page(
      note: '$waiting reviews waiting for a reply. Never buy, fake or '
          'reward reviews.',
      children: [
        for (final r in _reviews)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(r.author,
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(width: 8),
                    Text('★' * r.stars,
                        style: const TextStyle(color: Colors.amber)),
                    const Spacer(),
                    Text('${r.daysAgo}d ago'),
                  ]),
                  const SizedBox(height: 6),
                  Text(r.text),
                  const SizedBox(height: 8),
                  if (r.replied || _repliedNow.contains(r))
                    const Chip(
                      avatar: Icon(Icons.check, size: 16),
                      label: Text('Replied'),
                    )
                  else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(_draft(r)),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: () => setState(() => _repliedNow.add(r)),
                      child: const Text('Approve reply'),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Maps

class MapsScreen extends StatelessWidget {
  const MapsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final history = DemoData.rankHistory;
    final scheme = Theme.of(context).colorScheme;
    return _Page(
      note: 'Search: "${DemoData.searchTerm}". Demo numbers.',
      children: [
        const _Heading('Weekly Maps position (lower is better)'),
        SizedBox(
          height: 180,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final p in history)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('#${p.position}'),
                        const SizedBox(height: 4),
                        Container(
                          // Higher bar = better position.
                          height: (21 - p.position) * 7.0,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(p.week),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const _Heading('Nearby competitors'),
        for (final c in DemoData.competitors)
          ListTile(
            leading: const Icon(Icons.store_outlined),
            title: Text(c.name),
            subtitle: Text(c.area),
            trailing: Text('${c.rating} ★ · ${c.reviews} reviews'),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Social

class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen> {
  final _dish = TextEditingController();
  late final Map<String, bool> _channels = {
    for (final c in DemoData.socialChannels) c: true,
  };
  bool _addLogo = true;
  bool _alsoStory = true;
  String? _caption;

  @override
  void dispose() {
    _dish.dispose();
    super.dispose();
  }

  void _makeCaption() {
    final dish = _dish.text.trim();
    if (dish.isEmpty) return;
    setState(() {
      _caption = 'Fresh from our kitchen today: $dish 🔥\n'
          'Made to order in St John\'s Wood. Dine in, take away or order '
          'online - link in bio.\n#indianfood #stjohnswood #londonfood';
    });
  }

  @override
  Widget build(BuildContext context) {
    final on = _channels.entries.where((e) => e.value).map((e) => e.key);
    return _Page(
      note: 'Snap the dish, name it, and it goes out everywhere.',
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.add_a_photo_outlined),
          label: const Text('Add dish photo'),
          onPressed: () =>
              _toast(context, 'Photo picker comes in the next version'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _dish,
          decoration: const InputDecoration(
            labelText: 'Dish name',
            border: OutlineInputBorder(),
          ),
        ),
        SwitchListTile(
          value: _addLogo,
          title: const Text('Add logo and watermark'),
          subtitle: const Text('Turn off for customer photos'),
          onChanged: (v) => setState(() => _addLogo = v),
        ),
        SwitchListTile(
          value: _alsoStory,
          title: const Text('Also share as a Story'),
          onChanged: (v) => setState(() => _alsoStory = v),
        ),
        const _Heading('Post to'),
        Wrap(spacing: 8, children: [
          for (final c in _channels.keys)
            FilterChip(
              label: Text(c),
              selected: _channels[c]!,
              onSelected: (v) => setState(() => _channels[c] = v),
            ),
        ]),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: _makeCaption, child: const Text('Write caption')),
        if (_caption != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(_caption!),
            ),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.send),
            label: Text('Schedule to ${on.length} channels'),
            onPressed: () =>
                _toast(context, 'Scheduled (demo): ${on.join(', ')}'),
          ),
        ],
      ],
    );
  }
}

// -------------------------------------------------------------- Delivery

class DeliveryScreen extends StatelessWidget {
  const DeliveryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _Page(
      note: 'Offers and ads across delivery apps. No ads on Tuesdays '
          '(closed).',
      children: [
        for (final a in DemoData.deliveryApps)
          Card(
            child: ListTile(
              leading: const Icon(Icons.delivery_dining),
              title: Text(a.name),
              subtitle: Text('Offer: ${a.offer}\nAds: ${a.adBudget}'),
              isThreeLine: true,
              trailing: Text('${a.rating} ★'),
            ),
          ),
        const _Heading('Direct orders'),
        const Card(
          child: ListTile(
            leading: Icon(Icons.shopping_bag_outlined),
            title: Text('Toast online ordering'),
            subtitle: Text('25% off · delivery by Uber Direct'),
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------- WhatsApp

class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({super.key});

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> {
  final List<(String, bool)> _chat = [
    ('Hi, can I order 2 ghee dosa and a mango lassi?', false),
    ('Of course! 2 Ghee Dosa + 1 Mango Lassi. Collection or delivery?',
        true),
    ('Collection at 7pm', false),
    ('Great. Pay now by link, or pay at the restaurant?', true),
  ];
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      const ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('Preview of the WhatsApp ordering bot. Orders will go '
            'into Toast once connected.'),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final m in _chat)
              Align(
                alignment:
                    m.$2 ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  constraints: const BoxConstraints(maxWidth: 320),
                  decoration: BoxDecoration(
                    color: m.$2
                        ? scheme.surfaceContainerHighest
                        : scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(m.$1),
                ),
              ),
          ],
        ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                decoration: const InputDecoration(
                  hintText: 'Type as a customer...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.send),
              onPressed: () {
                final t = _input.text.trim();
                if (t.isEmpty) return;
                setState(() {
                  _chat.add((t, false));
                  _chat.add(('Thanks! A member of the team will confirm '
                      'your order shortly.', true));
                  _input.clear();
                });
              },
            ),
          ]),
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- Report

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  String _build() {
    final rank = DemoData.rankHistory;
    final waiting = DemoData.reviews.where((r) => !r.replied).length;
    return 'Weekly report - ${DemoData.client.name}\n\n'
        'Maps: moved from #${rank[rank.length - 2].position} to '
        '#${rank.last.position} for "${DemoData.searchTerm}".\n'
        'Reviews: $waiting new reviews to answer.\n'
        'Social: posting to ${DemoData.socialChannels.length} channels.\n\n'
        'Next step: ask happy diners for a Google review with the table '
        'QR cards.\n\n(Demo numbers)';
  }

  @override
  Widget build(BuildContext context) {
    final report = _build();
    return _Page(
      note: 'Sent to the owner every Monday on WhatsApp.',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(report),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.send),
          label: const Text('Send to owner'),
          onPressed: () =>
              _toast(context, 'Send needs WhatsApp connection (demo)'),
        ),
      ],
    );
  }
}

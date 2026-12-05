// Demo data so every screen works before real connections are added.
// Replace these with live data from the meghna-marketing GitHub setup later.

class Restaurant {
  const Restaurant({
    required this.name,
    required this.area,
    required this.rating,
    required this.reviews,
  });
  final String name;
  final String area;
  final double rating;
  final int reviews;
}

class Review {
  const Review(this.author, this.stars, this.text, this.daysAgo,
      {this.replied = false});
  final String author;
  final int stars;
  final String text;
  final int daysAgo;
  final bool replied;
}

class RankPoint {
  const RankPoint(this.week, this.position);
  final String week;
  final int position;
}

class DeliveryApp {
  const DeliveryApp(this.name, this.rating, this.offer, this.adBudget);
  final String name;
  final double rating;
  final String offer;
  final String adBudget;
}

class DemoData {
  static const client = Restaurant(
    name: 'Meghna Grill',
    area: "St John's Wood",
    rating: 0,
    reviews: 0,
  );

  static const searchTerm = "Indian restaurant St John's Wood";

  // Example numbers only - not real figures.
  static const competitors = [
    Restaurant(name: 'Competitor A', area: 'NW8', rating: 4.6, reviews: 820),
    Restaurant(name: 'Competitor B', area: 'NW8', rating: 4.4, reviews: 510),
    Restaurant(name: 'Competitor C', area: 'NW6', rating: 4.5, reviews: 390),
  ];

  static const reviews = [
    Review('Customer 1', 5, 'Lovely dosa and very friendly staff.', 1),
    Review('Customer 2', 4, 'Good curry, delivery took a little long.', 3),
    Review('Customer 3', 2, 'Food was cold when it arrived.', 6),
    Review('Customer 4', 5, 'Best biryani in the area!', 9, replied: true),
  ];

  static const rankHistory = [
    RankPoint('W1', 9),
    RankPoint('W2', 8),
    RankPoint('W3', 6),
    RankPoint('W4', 5),
    RankPoint('W5', 4),
    RankPoint('W6', 3),
  ];

  static const deliveryApps = [
    DeliveryApp('Uber Eats', 4.6, '30% off over £20 + BOGOF dosa', 'Weekly'),
    DeliveryApp('Deliveroo', 4.5, '30% off over £20 + BOGOF dosa', 'Weekly'),
    DeliveryApp('Just Eat', 4.4, '30% off over £20 + BOGOF dosa', 'None'),
  ];

  static const socialChannels = [
    'Instagram',
    'Facebook',
    'TikTok',
    'Pinterest',
    'Nextdoor',
    'Google Profile',
  ];
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ArticleModel {
  final String id;
  final String title;
  final String subtitle;
  final String category; // 'Hypertension', 'Diabetes', 'Both', 'Emergency', 'How to Measure', 'Diet & Activity'
  final String readTime;
  final String fullContent;
  final String sourceName;
  final String sourceUrl;
  final bool isExternal;
  final IconData icon;

  ArticleModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.readTime,
    required this.fullContent,
    required this.sourceName,
    required this.sourceUrl,
    this.isExternal = false,
    IconData? icon,
  }) : icon = icon ?? iconForCategory(category);

  static IconData iconForCategory(String category) {
    switch (category) {
      case 'Hypertension':
        return Icons.favorite_outline_rounded;
      case 'Diabetes':
        return Icons.water_drop_rounded;
      case 'Both':
        return Icons.favorite_rounded;
      case 'Emergency':
        return Icons.emergency_rounded;
      case 'How to Measure':
        return Icons.monitor_heart_outlined;
      case 'Diet & Activity':
        return Icons.restaurant_rounded;
      default:
        return Icons.menu_book_rounded;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'category': category,
      'readTime': readTime,
      'fullContent': fullContent,
      'sourceName': sourceName,
      'sourceUrl': sourceUrl,
      'isExternal': isExternal,
    };
  }

  factory ArticleModel.fromJson(Map<String, dynamic> map) {
    final cat = (map['category'] ?? 'Both').toString();
    return ArticleModel(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      subtitle: (map['subtitle'] ?? '').toString(),
      category: cat,
      readTime: (map['readTime'] ?? '3 min read').toString(),
      fullContent: (map['fullContent'] ?? '').toString(),
      sourceName: (map['sourceName'] ?? 'MedlinePlus (NIH)').toString(),
      sourceUrl: (map['sourceUrl'] ?? 'https://medlineplus.gov/').toString(),
      isExternal: map['isExternal'] == true,
      icon: iconForCategory(cat),
    );
  }
}

class EducationService {
  static const String _openedIdsKey = 'edu_opened_article_ids';
  static const String _openedArticlesKey = 'edu_opened_articles_map';
  static const String _cachedFeedKey = 'edu_cached_external_feed';
  static const String _lastFetchKey = 'edu_last_fetch_iso';

  static final List<ArticleModel> _curatedArticles = [
    ArticleModel(
      id: 'art_1',
      title: 'Managing BP Through Diet',
      subtitle:
      'Sodium limits, potassium-rich foods, and Malaysian meal planning.',
      category: 'Hypertension',
      readTime: '4 min read',
      sourceName: 'MOH Malaysia MyHealth / CPG Hypertension',
      sourceUrl: 'https://medlineplus.gov/highbloodpressure.html',
      icon: Icons.restaurant_rounded,
      fullContent: """
High blood pressure (hypertension) is often called a silent condition because it typically produces no noticeable symptoms until serious complications arise.

1. Watch the Hidden Salt (Sodium)
In Malaysian cuisine, high sodium commonly hides in gravies, soy sauces, sambal, preserved foods, and soup stocks.
• Target: Keep total sodium intake below 2,000 mg daily (approximately 1 level teaspoon of table salt).
• Actionable tip: Request 'kurang masin' (less salt) when eating out, and avoid drinking large bowls of curry or noodle broths.

2. Boost Potassium Intake
Potassium balances the amount of sodium in your cells.
• Include local potassium sources such as bananas (pisang), spinach (bayam), papayas, and coconut water (unsweetened).

3. Routine Monitoring
Check your blood pressure at the same time each morning and evening. Always rest quietly for 5 minutes before logging a measurement.
""",
    ),
    ArticleModel(
      id: 'art_2',
      title: 'Understanding Blood Sugar & Local Foods',
      subtitle: 'Glycemic index, carbohydrate moderation, and safe snacking.',
      category: 'Diabetes',
      readTime: '5 min read',
      sourceName: 'MOH Malaysia CPG T2DM / MedlinePlus',
      sourceUrl: 'https://medlineplus.gov/diabetestype2.html',
      icon: Icons.water_drop_rounded,
      fullContent: """
Managing Type 2 Diabetes is about steady glucose control, avoiding high spikes and dangerous crashes (hypoglycemia).

1. Carbohydrate Portions & The "Suku-Suku Separuh" Rule
The Malaysian Ministry of Health advocates the Quarter-Quarter-Half plate method:
• 1/4 Plate Carbohydrates: Brown rice, wholemeal bread, or oats.
• 1/4 Plate Protein: Fish, lean chicken, tofu, or eggs.
• 1/2 Plate Vegetables: Fiber slows down carbohydrate digestion, preventing sudden blood sugar spikes.

2. Watch Sweetened Drinks
Sweetened beverages like Teh Tarik, Sirap, and canned sodas quickly push blood sugar into hazardous ranges. Switch to plain water, Chinese tea, or beverages ordered strictly 'Kosong'.

3. When to Test Your Glucose
• Before meal: Prior to breakfast, lunch, or dinner (Target: 4.4 to 7.0 mmol/L).
• Post-meal (2h): 2 hours after starting a meal (Target: 4.4 to 8.5 mmol/L).
""",
    ),
    ArticleModel(
      id: 'art_3',
      title: 'Comorbid Care: High BP & Diabetes',
      subtitle: 'How these two conditions compound and protecting your heart.',
      category: 'Both',
      readTime: '6 min read',
      sourceName: 'MOH Malaysia / NIH MedlinePlus',
      sourceUrl: 'https://medlineplus.gov/howtopreventheartdisease.html',
      icon: Icons.favorite_rounded,
      fullContent: """
When high blood pressure and diabetes occur together, they amplify each other's cardiovascular risk. High glucose hardens arteries, while high pressure strains the blood vessels supplying vital organs.

1. Compounding Impact
The combination of uncontrolled glucose and elevated blood pressure significantly raises the lifetime risk of kidney strain and heart disease. This is why our app flags simultaneous elevations in both BP and glucose together (Moderate — both flagged, or High — both flagged) so you can address both metrics clearly.

2. Medication Adherence is Essential
Taking medications on schedule prevents pressure and glucose surges. Do not skip blood pressure pills because you feel well—hypertension does not give advance warning.

3. Aerobic Physical Activity
Aim for 30 minutes of moderate activity (such as brisk walking) 5 days a week. Regular exercise naturally lowers insulin resistance and relaxes vascular walls.
""",
    ),
    ArticleModel(
      id: 'art_4',
      title: 'Warning Signs & When to Seek Medical Help',
      subtitle:
      'Critical red flags for hypertensive crisis and severe glucose swings.',
      category: 'Emergency',
      readTime: '3 min read',
      sourceName: 'MOH Malaysia Emergency Guidance',
      sourceUrl: 'https://medlineplus.gov/highbloodpressure.html',
      icon: Icons.emergency_rounded,
      fullContent: """
Seek immediate medical attention or call 999 (in Malaysia) if you experience any of the following acute symptoms:

1. Hypertensive Emergency Warning Signs (BP > 180/120 mmHg)
• Severe, sudden headache with blurred vision or confusion.
• Chest pain, tightness, or pressure spreading to the jaw or left arm.
• Sudden shortness of breath while resting.
• Numbness, weakness, or facial drooping on one side.

2. Severe Hyperglycemia (Glucose > 15.0 mmol/L)
• Extreme thirst accompanied by nausea, vomiting, or confusion.
• Fruity-smelling breath or deep, rapid breathing.

3. Severe Hypoglycemia (Glucose < 3.9 mmol/L)
• Cold sweats, shakiness, dizziness, pale skin, and disorientation.
• Immediate action: Consume 15 grams of fast-acting sugar (e.g., 3 glucose sweets or half a cup of fruit juice) and re-test in 15 minutes.
""",
    ),
    ArticleModel(
      id: 'art_5',
      title: 'How to Take Accurate BP & Glucose Readings',
      subtitle: 'Step-by-step home monitoring technique for reliable numbers.',
      category: 'How to Measure',
      readTime: '4 min read',
      sourceName: 'MedlinePlus (NIH)',
      sourceUrl: 'https://medlineplus.gov/howtomeasurebloodpressure.html',
      icon: Icons.monitor_heart_outlined,
      fullContent: """
Accurate home readings help both you and your doctor make safer health decisions.

1. Measuring Blood Pressure Correctly
• Rest quietly for at least 5 minutes before pressing Start.
• Avoid caffeine, smoking, or exercise for 30 minutes beforehand.
• Sit upright with back supported, feet flat on the floor (legs uncrossed), and arm resting at heart level.
• Use the cuff directly on bare skin, not over thick sleeves.

2. Measuring Blood Glucose Correctly
• Wash and dry your hands thoroughly with soap and warm water (food residue on fingers can falsely raise readings).
• Prick the side of your fingertip rather than the center pad for less discomfort.
• Gently touch the blood drop to the test strip without squeezing your finger too hard.
• Label your entry accurately as Before meal or Post-meal (2h).
""",
    ),
  ];

  /// Synchronous curated list filtered by active condition(s)
  static List<ArticleModel> getArticlesForUser(List<String> conditions) {
    return _filterByConditions(_curatedArticles, conditions);
  }

  static List<ArticleModel> _filterByConditions(
      List<ArticleModel> source, List<String> conditions) {
    final bool hasHTN = conditions.contains('Hypertension');
    final bool hasDM = conditions.contains('Diabetes');

    if (hasHTN && hasDM) {
      return source;
    } else if (hasHTN) {
      return source
          .where((a) =>
      a.category == 'Hypertension' ||
          a.category == 'Emergency' ||
          a.category == 'How to Measure' ||
          a.category == 'Diet & Activity')
          .toList();
    } else if (hasDM) {
      return source
          .where((a) =>
      a.category == 'Diabetes' ||
          a.category == 'Emergency' ||
          a.category == 'How to Measure' ||
          a.category == 'Diet & Activity')
          .toList();
    }
    return source;
  }

  /// Auto-updates trusted health topics from NIH MedlinePlus Web Service,
  /// merges with curated guides, caches locally, and filters by condition(s).
  Future<List<ArticleModel>> loadArticles({
    required List<String> conditions,
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    List<ArticleModel> externalArticles = [];

    final cachedJson = prefs.getString(_cachedFeedKey);
    if (cachedJson != null && cachedJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedJson) as List<dynamic>;
        externalArticles = decoded
            .map((e) => ArticleModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    bool shouldFetch = forceRefresh || externalArticles.isEmpty;
    if (!shouldFetch) {
      final lastIso = prefs.getString(_lastFetchKey);
      final lastFetch = lastIso != null ? DateTime.tryParse(lastIso) : null;
      if (lastFetch == null ||
          DateTime.now().difference(lastFetch).inHours >= 12) {
        shouldFetch = true;
      }
    }

    if (shouldFetch) {
      try {
        final fetched = await _fetchFromMedlinePlus();
        if (fetched.isNotEmpty) {
          externalArticles = fetched;
          await prefs.setString(
            _cachedFeedKey,
            jsonEncode(fetched.map((e) => e.toJson()).toList()),
          );
          await prefs.setString(
              _lastFetchKey, DateTime.now().toIso8601String());
        }
      } catch (e) {
        debugPrint("--> [DEBUG] MedlinePlus offline fallback used: $e");
      }
    }

    final seenTitles = <String>{};
    final List<ArticleModel> merged = [];

    for (final art in _curatedArticles) {
      if (seenTitles.add(art.title.toLowerCase())) {
        merged.add(art);
      }
    }
    for (final ext in externalArticles) {
      if (seenTitles.add(ext.title.toLowerCase())) {
        merged.add(ext);
      }
    }

    return _filterByConditions(merged, conditions);
  }

  /// Fetches live consumer health topics from NIH MedlinePlus Web Service
  Future<List<ArticleModel>> _fetchFromMedlinePlus() async {
    final List<Map<String, String>> queries = [
      {
        'term': '"high blood pressure" OR "blood pressure"',
        'category': 'Hypertension',
      },
      {
        'term': '"diabetes type 2" OR "blood sugar"',
        'category': 'Diabetes',
      },
      {
        'term': '"nutrition" OR "exercise"',
        'category': 'Diet & Activity',
      },
    ];

    final List<ArticleModel> results = [];
    for (final q in queries) {
      final uri = Uri.https('wsearch.nlm.nih.gov', '/ws/query', {
        'db': 'healthTopics',
        'term': q['term']!,
        'retmax': '3',
      });

      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) continue;

      final parsed = _parseMedlinePlusXml(response.body, q['category']!);
      results.addAll(parsed);
    }
    return results;
  }

  List<ArticleModel> _parseMedlinePlusXml(String xmlBody, String category) {
    final List<ArticleModel> items = [];
    final docRegex = RegExp(
      r'<document\b[^>]*url="([^"]+)"[^>]*>(.*?)</document>',
      dotAll: true,
    );

    for (final match in docRegex.allMatches(xmlBody)) {
      final url = (match.group(1) ?? '').trim();
      final body = match.group(2) ?? '';

      final titleMatch = RegExp(
        r'<content\s+name="title"[^>]*>(.*?)</content>',
        dotAll: true,
      ).firstMatch(body);
      final summaryMatch = RegExp(
        r'<content\s+name="FullSummary"[^>]*>(.*?)</content>',
        dotAll: true,
      ).firstMatch(body);
      final orgMatch = RegExp(
        r'<content\s+name="organizationName"[^>]*>(.*?)</content>',
        dotAll: true,
      ).firstMatch(body);

      final rawTitle = _cleanHtmlAndEntities(titleMatch?.group(1) ?? '');
      final rawSummary = _cleanHtmlAndEntities(summaryMatch?.group(1) ?? '');
      final rawOrg = _cleanHtmlAndEntities(orgMatch?.group(1) ?? '');

      if (rawTitle.isEmpty || rawSummary.isEmpty || url.isEmpty) continue;

      final firstLine = rawSummary.split('\n').first.trim();
      final subtitle = firstLine.length > 100
          ? '${firstLine.substring(0, 97)}...'
          : firstLine;

      final wordCount = rawSummary.split(RegExp(r'\s+')).length;
      final readMins = (wordCount / 160).ceil().clamp(2, 8);

      items.add(
        ArticleModel(
          id: 'ext_${url.hashCode.abs()}',
          title: rawTitle,
          subtitle: subtitle,
          category: category,
          readTime: '$readMins min read',
          fullContent: rawSummary,
          sourceName: rawOrg.isNotEmpty
              ? '$rawOrg • MedlinePlus (NIH)'
              : 'MedlinePlus (NIH)',
          sourceUrl: url,
          isExternal: true,
        ),
      );
    }
    return items;
  }

  String _cleanHtmlAndEntities(String input) {
    var text = input
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ');
    text = text
        .replaceAll(RegExp(r'</(p|li|h\d|div)>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '');
    return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  /// Marks an article as opened and caches its full content offline
  Future<void> markArticleOpenedAndCache(ArticleModel article) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_openedIdsKey) ?? [];
    if (!ids.contains(article.id)) {
      ids.add(article.id);
      await prefs.setStringList(_openedIdsKey, ids);
    }

    final existingRaw = prefs.getString(_openedArticlesKey);
    Map<String, dynamic> map = {};
    if (existingRaw != null && existingRaw.isNotEmpty) {
      try {
        map = jsonDecode(existingRaw) as Map<String, dynamic>;
      } catch (_) {}
    }
    map[article.id] = article.toJson();
    await prefs.setString(_openedArticlesKey, jsonEncode(map));
  }

  /// Returns IDs of all articles that have been opened & cached offline
  Future<Set<String>> getOpenedCachedIds() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_openedIdsKey) ?? [];
    return ids.toSet();
  }

  /// Returns full cached articles that were previously opened (offline access)
  Future<List<ArticleModel>> getOpenedOfflineArticles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_openedArticlesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.values
          .map((v) => ArticleModel.fromJson(v as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
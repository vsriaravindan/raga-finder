import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'raga.dart';

/// Source of truth for the raga catalogue (951 ragas, bundled offline).
class RagaRepository {
  RagaRepository(this.ragas)
      : _byId = {for (final r in ragas) r.id: r},
        _sorted = [...ragas]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  final List<Raga> ragas;
  final Map<String, Raga> _byId;
  final List<Raga> _sorted;

  static Future<RagaRepository> load() async {
    final raw = await rootBundle.loadString('assets/data/ragas.json');
    return RagaRepository.fromJsonString(raw);
  }

  factory RagaRepository.fromJsonString(String raw) {
    final list = (jsonDecode(raw) as List<dynamic>)
        .map((e) => Raga.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    return RagaRepository(list);
  }

  List<Raga> get all => _sorted;

  Raga? byId(String id) => _byId[id];

  /// Ragas shown in the AI screen's 200-class model, in catalogue order.
  List<Raga> recognizableFrom(List<String> classIds) =>
      [for (final id in classIds) if (_byId[id] != null) _byId[id]!];

  /// Name/alias search. Prefix matches come first, then substring matches.
  List<Raga> search(String query) {
    final q = _normalize(query);
    if (q.isEmpty) return _sorted;
    final prefix = <Raga>[];
    final contains = <Raga>[];
    for (final r in _sorted) {
      final names = [r.name, ...r.aliases].map(_normalize);
      var isPrefix = false;
      var isContains = false;
      for (final n in names) {
        if (n.startsWith(q)) {
          isPrefix = true;
          break;
        }
        if (n.contains(q)) isContains = true;
      }
      if (isPrefix) {
        prefix.add(r);
      } else if (isContains) {
        contains.add(r);
      }
    }
    prefix.sort((a, b) {
      final c = a.name.length.compareTo(b.name.length);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return [...prefix, ...contains];
  }

  static String _normalize(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// A daily pick from a curated set of well-known ragas.
  static const List<String> ragaOfTheDayIds = [
    'kalyani',
    'shankarabharanam',
    'kharaharapriya',
    'mohanam',
    'hamsanadam',
    'kambhoji',
    'todi',
    'bhairavi',
    'mayamalavagowla',
    'dwijavanthi',
    'nalinakanthi',
    'abheri',
    'abhogi',
    'ahiri',
    'amritavarshini',
    'andolika',
    'arabhi',
    'asaveri',
    'atana',
    'bageshri',
    'hindolam',
    'sahana',
    'kanada',
    'kamas',
    'revati',
    'sri',
    'brindavana saranga',
    'valaji',
    'shivaranjani',
    'khamaj',
    'malahari',
    'madhuvanti',
    'vasanta',
    'purvikalyani',
    'gambhiranata',
    'begada',
    'nattai',
    'gowla',
    'hamsadhwani',
    'yadukulakambhoji',
    'kedaragowla',
    'devagandhari',
    'suddha dhanyasi',
    'dhanyasi',
    'saramati',
    'nadanamakriya',
    'kiranavali',
    'hamsavinodini',
    'chittaranjani',
  ];

  /// Deterministic per calendar day.
  Raga ragaOfTheDay(DateTime date) {
    final days = DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/ 86400000;
    const ids = ragaOfTheDayIds;
    for (var i = 0; i < ids.length; i++) {
      final r = _byId[ids[(days + i) % ids.length]];
      if (r != null) return r;
    }
    return _sorted.first;
  }
}

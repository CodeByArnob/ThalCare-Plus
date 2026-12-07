import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../shared/models/app_models.dart';

class MedicalContactSuggestionService {
  List<MedicalContactDirectoryEntry>? _doctors;
  List<MedicalContactDirectoryEntry>? _hospitals;
  bool _loaded = false;

  static const _fallbackDoctors = [
    MedicalContactDirectoryEntry(
      type: MedicalContactType.doctor,
      name: 'Prof. Dr. M. A. Khan',
      subtitle: 'Hematologist & BMT Specialist • Dhaka Medical College Hospital',
      city: 'Dhaka',
      keywords: ['prof. dr. m. a. khan', 'hematology', 'bmt', 'bone marrow transplant', 'dhaka', 'dmch', 'hematologist', 'blood disease', 'রক্তরোগ'],
    ),
    MedicalContactDirectoryEntry(
      type: MedicalContactType.doctor,
      name: 'Prof. Dr. Belayet Hossain',
      subtitle: 'Pediatric Hematology • Bangladesh Shishu Hospital & Institute',
      city: 'Dhaka',
      keywords: ['prof. dr. belayet hossain', 'pediatric hematology', 'shishu hospital', 'dhaka', 'children', 'blood disease', 'শিশু', 'থ্যালাসেমিয়া'],
    ),
  ];

  static const _fallbackHospitals = [
    MedicalContactDirectoryEntry(
      type: MedicalContactType.hospital,
      name: 'Bangladesh Thalassemia Foundation',
      subtitle: 'Dhaka • Thalassemia Center',
      city: 'Dhaka',
      keywords: ['btf', 'thalassemia', 'blood transfusion', 'রক্ত', 'থ্যালাসেমিয়া', 'dhaka'],
    ),
    MedicalContactDirectoryEntry(
      type: MedicalContactType.hospital,
      name: 'National Institute of Blood Diseases & Bone Marrow Transplant',
      subtitle: 'Dhaka • Blood Disease Center',
      city: 'Dhaka',
      keywords: ['nibd', 'blood disease', 'bone marrow transplant', 'hematology', 'রক্তরোগ', 'bmt'],
    ),
  ];

  Future<void> loadDirectory() async {
    if (_loaded) return;
    final doctorsJson = await rootBundle.loadString(
      'assets/data/doctors_bd.json',
    );
    final hospitalsJson = await rootBundle.loadString(
      'assets/data/hospitals_bd.json',
    );
    _doctors = _decodeDoctors(jsonDecode(doctorsJson) as List<dynamic>);
    _hospitals = _decodeHospitals(jsonDecode(hospitalsJson) as List<dynamic>);
    _loaded = true;
  }

  List<MedicalContactDirectoryEntry> suggestions({
    required MedicalContactType type,
    required List<MedicalContactHistory> history,
    required String query,
    int limit = 80,
  }) {
    final directory = _directory(type);
    final local = history
        .where((entry) => entry.type == type && entry.value.trim().isNotEmpty)
        .map(
          (entry) =>
              _entryForName(type, entry.value, directory) ??
              MedicalContactDirectoryEntry(
                type: type,
                name: entry.value.trim(),
                subtitle: 'Custom entry',
                city: '',
                keywords: const [],
              ),
        )
        .toList();
    final combined = <MedicalContactDirectoryEntry>[...local, ...directory];
    final matches = _rankedMatches(combined, query, limit: limit);
    return matches;
  }

  List<String> recent({
    required MedicalContactType type,
    required List<MedicalContactHistory> history,
    int limit = 5,
  }) {
    final items = history.where((entry) => entry.type == type).toList()
      ..sort((a, b) => b.lastSelectedAt.compareTo(a.lastSelectedAt));
    return items.map((entry) => entry.value).take(limit).toList();
  }

  List<String> frequent({
    required MedicalContactType type,
    required List<MedicalContactHistory> history,
    int limit = 5,
  }) {
    final items = history.where((entry) => entry.type == type).toList()
      ..sort((a, b) {
        final countCompare = b.count.compareTo(a.count);
        if (countCompare != 0) return countCompare;
        return b.lastSelectedAt.compareTo(a.lastSelectedAt);
      });
    return items.map((entry) => entry.value).take(limit).toList();
  }

  MedicalContactDirectoryEntry? entryFor(
    MedicalContactType type,
    String name,
  ) {
    return _entryForName(type, name, _directory(type));
  }

  List<MedicalContactDirectoryEntry> _directory(MedicalContactType type) {
    if (type == MedicalContactType.doctor) {
      return _doctors ?? _fallbackDoctors;
    }
    return _hospitals ?? _fallbackHospitals;
  }

  MedicalContactDirectoryEntry? _entryForName(
    MedicalContactType type,
    String name,
    List<MedicalContactDirectoryEntry> directory,
  ) {
    final key = _normalize(name);
    if (key.isEmpty) return null;
    for (final entry in directory) {
      if (_normalize(entry.name) == key) return entry;
    }
    return null;
  }

  List<MedicalContactDirectoryEntry> _rankedMatches(
    List<MedicalContactDirectoryEntry> entries,
    String query, {
    required int limit,
  }) {
    final normalizedQuery = _normalize(query);
    final seen = <String>{};
    final ranked = <({MedicalContactDirectoryEntry entry, int score})>[];
    for (final entry in entries) {
      final key = _normalize(entry.name);
      if (key.isEmpty || !seen.add(key)) continue;
      final score = normalizedQuery.isEmpty
          ? 10
          : _score(entry, normalizedQuery);
      if (score <= 0) continue;
      ranked.add((entry: entry, score: score));
    }
    ranked.sort((a, b) {
      final scoreCompare = b.score.compareTo(a.score);
      if (scoreCompare != 0) return scoreCompare;
      return a.entry.name.toLowerCase().compareTo(b.entry.name.toLowerCase());
    });
    return ranked.map((item) => item.entry).take(limit).toList();
  }

  int _score(MedicalContactDirectoryEntry entry, String query) {
    final haystack = _normalize(
      [
        entry.name,
        entry.subtitle,
        entry.city,
        ...entry.keywords,
      ].join(' '),
    );
    final name = _normalize(entry.name);
    final city = _normalize(entry.city);
    if (name == query) return 120;
    if (name.startsWith(query)) return 110;
    if (name.contains(query)) return 95;
    if (city.startsWith(query)) return 88;
    if (haystack.contains(query)) return 82;

    final queryTokens = query.split(' ').where((e) => e.length > 1).toList();
    if (queryTokens.isEmpty) return 0;
    final haystackTokens = haystack.split(' ').where((e) => e.length > 1);
    var tokenScore = 0;
    for (final queryToken in queryTokens) {
      for (final token in haystackTokens) {
        if (token.startsWith(queryToken) || token.contains(queryToken)) {
          tokenScore += 24;
          break;
        }
        if (_isNear(queryToken, token)) {
          tokenScore += 12;
          break;
        }
      }
    }
    return tokenScore;
  }

  bool _isNear(String queryToken, String token) {
    if (queryToken.length < 4 || token.length < 4) return false;
    if ((queryToken.length - token.length).abs() > 2) return false;
    return _levenshtein(queryToken, token) <= (queryToken.length <= 6 ? 1 : 2);
  }

  int _levenshtein(String a, String b) {
    final previous = List<int>.generate(b.length + 1, (i) => i);
    final current = List<int>.filled(b.length + 1, 0);
    for (var i = 0; i < a.length; i++) {
      current[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        current[j + 1] = math.min(
          math.min(current[j] + 1, previous[j + 1] + 1),
          previous[j] + cost,
        );
      }
      for (var j = 0; j < previous.length; j++) {
        previous[j] = current[j];
      }
    }
    return previous.last;
  }

  List<MedicalContactDirectoryEntry> _decodeDoctors(List<dynamic> values) {
    return values
        .whereType<Map<String, dynamic>>()
        .map(
          (json) => MedicalContactDirectoryEntry(
            type: MedicalContactType.doctor,
            name: json['fullName'] as String? ?? '',
            subtitle:
                '${json['specialty'] as String? ?? ''} • ${json['hospital'] as String? ?? json['city'] as String? ?? ''}',
            city: json['city'] as String? ?? '',
            keywords: _stringList(json['keywords']),
          ),
        )
        .where((entry) => entry.name.trim().isNotEmpty)
        .toList();
  }

  List<MedicalContactDirectoryEntry> _decodeHospitals(List<dynamic> values) {
    return values
        .whereType<Map<String, dynamic>>()
        .map(
          (json) => MedicalContactDirectoryEntry(
            type: MedicalContactType.hospital,
            name: json['hospitalName'] as String? ?? '',
            subtitle:
                '${json['city'] as String? ?? ''} • ${json['category'] as String? ?? ''}',
            city: json['city'] as String? ?? '',
            keywords: _stringList(json['keywords']),
          ),
        )
        .where((entry) => entry.name.trim().isNotEmpty)
        .toList();
  }

  List<String> _stringList(Object? value) =>
      value is List ? value.whereType<String>().toList() : const [];

  String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

// lib/services/ia_scenario_repository.dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/ia_scenario.dart';

class IAScenarioRepository {
  final String assetPath;
  const IAScenarioRepository({
    this.assetPath = 'assets/assistant_scenarios_enrichi.json',
  });

  Future<List<IAScenario>> loadAll() async {
    final raw = await rootBundle.loadString(assetPath);
    final data = json.decode(raw) as List<dynamic>;
    return data.map((e) => IAScenario.fromJson(e as Map<String, dynamic>)).toList();
  }
}

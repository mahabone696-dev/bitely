import 'dart:convert';

import 'package:http/http.dart' as http;

class BarcodeProduct {
  final String barcode, name, serving;
  final int calories;
  final double proteinG, carbsG, fatG;
  final bool perServing;
  const BarcodeProduct(this.barcode, this.name, this.serving, this.calories, this.proteinG, this.carbsG, this.fatG, this.perServing);
}

class BarcodeException implements Exception {
  BarcodeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Looks up packaged foods in the free, keyless Open Food Facts database.
class BarcodeLookup {
  BarcodeLookup([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  Future<BarcodeProduct> lookup(String code) async {
    final clean = code.replaceAll(RegExp(r'\D'), '');
    if (clean.length < 6 || clean.length > 14) throw BarcodeException('Enter a 6–14 digit barcode');
    final resp = await _client.get(
        Uri.parse('https://world.openfoodfacts.org/api/v2/product/$clean.json?fields=product_name,brands,serving_size,nutriments'),
        headers: {'User-Agent': 'KCALORA/0.1 (Flutter; hobby project)'}).timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200 && resp.statusCode != 404) throw BarcodeException('Lookup failed (${resp.statusCode})');
    return parse(clean, resp.body);
  }

  static double _r1(double x) => (x * 10).round() / 10.0;

  static BarcodeProduct parse(String code, String body) {
    final o = jsonDecode(body) as Map<String, dynamic>;
    if ((o['status'] as num?)?.toInt() != 1) throw BarcodeException('Product not found — enter it manually');
    final p = o['product'] as Map<String, dynamic>;
    final n = (p['nutriments'] as Map?)?.cast<String, dynamic>() ?? {};
    final hasServing = n.containsKey('energy-kcal_serving');
    final suffix = hasServing ? '_serving' : '_100g';
    double d(String k) {
      final v = n['$k$suffix'];
      return v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    }

    final brand = ((p['brands'] as String?) ?? '').split(',').first.trim();
    final rawName = ((p['product_name'] as String?) ?? '').trim();
    final name = rawName.isEmpty ? 'Product $code' : rawName;
    return BarcodeProduct(
      code,
      brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase()) ? '$brand $name' : name,
      hasServing ? ((p['serving_size'] as String?) ?? '1 serving') : '100 g',
      d('energy-kcal').round(),
      _r1(d('proteins')),
      _r1(d('carbohydrates')),
      _r1(d('fat')),
      hasServing,
    );
  }
}

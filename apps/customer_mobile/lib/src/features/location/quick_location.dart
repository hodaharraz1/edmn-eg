import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// PKG-LOCATION-02 (owner answers 2026-12-01): the visitor's quick location, chosen WITHOUT an account,
/// a name or a phone number. Only the governorate, the area (city/district text) and the optional map pin
/// are kept, and only on the device (secure prefs) — never on the profile. Phone verification stays
/// mandatory at order confirmation and in the protected deal exactly as before; this location is a
/// browsing/checkout convenience, not an identity.
class QuickLocation {
  const QuickLocation({required this.governorateId, required this.area, this.lat, this.lng});

  final int governorateId;

  /// «المنطقة»: free-text city/district the visitor types (rates price by governorate; the area is carried
  /// so checkout can pre-fill the delivery address without asking twice).
  final String area;
  final double? lat;
  final double? lng;

  Map<String, dynamic> toJson() => {'governorateId': governorateId, 'area': area, if (lat != null) 'lat': lat, if (lng != null) 'lng': lng};

  factory QuickLocation.fromJson(Map<String, dynamic> j) => QuickLocation(
        governorateId: j['governorateId'] as int,
        area: (j['area'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );
}

class QuickLocationController extends Notifier<QuickLocation?> {
  static const _key = 'quick-location';

  @override
  QuickLocation? build() {
    _restore();
    return null;
  }

  Future<void> _restore() async {
    final raw = await ref.read(appPrefsProvider).read(_key);
    if (raw == null) return;
    try {
      final loc = QuickLocation.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      state = loc;
      // The chosen governorate also drives shipping pricing, exactly like the old governorate-only picker.
      ref.read(governorateProvider.notifier).set(loc.governorateId);
    } catch (_) {}
  }

  Future<void> set(QuickLocation? loc) async {
    state = loc;
    await ref.read(appPrefsProvider).write(_key, loc == null ? null : jsonEncode(loc.toJson()));
    ref.read(governorateProvider.notifier).set(loc?.governorateId);
  }
}

final quickLocationProvider = NotifierProvider<QuickLocationController, QuickLocation?>(QuickLocationController.new);

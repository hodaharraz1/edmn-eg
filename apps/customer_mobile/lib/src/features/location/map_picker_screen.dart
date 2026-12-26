import 'dart:async';

import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// PKG-LOCATION-01 (owner request 2026-11-30, iMessage): «حدد موقعي على الخريطة».
///
/// Full-screen map with a FIXED centre pin (the map moves under it, Uber/Talabat
/// style), a «موقعي الحالي» button, a top search box with Arabic results, and a
/// bottom card with the predicted address that refreshes 600 ms after the map
/// stops moving. The map is locked to Egypt: a pin outside Egypt shows
/// «التوصيل داخل مصر بس» and disables «تأكيد الموقع». Location permission is
/// requested ONLY when the customer asks for their position (When-In-Use, no
/// background tracking); the manual address form always keeps working.
///
/// Reverse/search/locate are injectable so widget tests never touch the network
/// or platform plugins; tiles swap out in tests via [tileLayerOverride].

/// What the screen returns on «تأكيد الموقع»: the pin plus whatever the server
/// recognized. Null fields stay empty in the form for the customer to complete.
class MapPickResult {
  const MapPickResult({required this.lat, required this.lng, required this.accuracy, this.address});
  final double lat;
  final double lng;
  final double accuracy;
  final GeoReverse? address;
}

typedef ReverseFn = Future<GeoReverse> Function(double lat, double lng);
typedef SearchFn = Future<List<({String label, double lat, double lng})>> Function(String q);
typedef LocateFn = Future<({double lat, double lng, double accuracy})> Function();

/// Egypt bounding box (server enforces the same rule).
bool insideEgypt(double lat, double lng) => lat >= 22.0 && lat <= 31.8 && lng >= 24.6 && lng <= 37.0;

/// Default locate: one When-In-Use reading, no watch/background. Throws
/// [LocationPermissionException] when permission is denied.
Future<({double lat, double lng, double accuracy})> locateOnce() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw const LocationServiceOffException();
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied) throw const LocationDeniedException();
  if (perm == LocationPermission.deniedForever) throw const LocationDeniedForeverException();
  final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
  return (lat: p.latitude, lng: p.longitude, accuracy: p.accuracy);
}

sealed class LocationPermissionException implements Exception {
  const LocationPermissionException();
}

class LocationDeniedException extends LocationPermissionException {
  const LocationDeniedException();
}

class LocationDeniedForeverException extends LocationPermissionException {
  const LocationDeniedForeverException();
}

class LocationServiceOffException extends LocationPermissionException {
  const LocationServiceOffException();
}

class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, required this.reverseFn, required this.searchFn, this.locateFn = locateOnce, this.initial, this.tileLayerOverride});

  final ReverseFn reverseFn;
  final SearchFn searchFn;
  final LocateFn locateFn;
  final LatLng? initial;
  /// Tests pass a placeholder so no tiles load; production uses OpenFreeMap.
  final Widget? tileLayerOverride;

  static const openFreeMapTiles = 'https://tiles.openfreemap.org/styles/liberty/{z}/{x}/{y}.png';
  static const attribution = 'OpenFreeMap © OpenMapTiles © OpenStreetMap contributors';

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _map = MapController();
  final _search = TextEditingController();
  Timer? _debounce;
  LatLng _center = const LatLng(30.0444, 31.2357); // Cairo default; no permission asked on open.
  double _zoom = 13;
  GeoReverse? _address;
  bool _busy = false;
  String? _notice;
  List<({String label, double lat, double lng})> _results = const [];
  bool _searching = false;
  double _accuracy = 0;

  bool get _inEgypt => insideEgypt(_center.latitude, _center.longitude);

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _center = widget.initial!;
      _zoom = 16;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshAddress());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onMoved(MapCamera cam, bool gesture) {
    setState(() {
      _center = cam.center;
      // FIX-MAPACCURACY-01: the accuracy reading belongs to the device fix, not to a point the customer
      // dragged the map to. Keeping it sent a wrong accuracy for the chosen point.
      if (gesture) _accuracy = 0;
    });
    _debounce?.cancel();
    // The card refreshes only after the map has been still for 600 ms.
    _debounce = Timer(const Duration(milliseconds: 600), _refreshAddress);
  }

  Future<void> _refreshAddress() async {
    if (!_inEgypt) {
      setState(() => _address = null);
      return;
    }
    setState(() => _busy = true);
    try {
      final a = await widget.reverseFn(_center.latitude, _center.longitude);
      if (mounted) setState(() { _address = a; _busy = false; });
    } catch (_) {
      // precision:none / offline: the card just stays empty; the manual form keeps working.
      if (mounted) setState(() { _address = null; _busy = false; });
    }
  }

  Future<void> _locate() async {
    setState(() => _notice = null);
    try {
      final p = await widget.locateFn();
      _accuracy = p.accuracy;
      _map.move(LatLng(p.lat, p.lng), 17);
    } on LocationServiceOffException {
      setState(() => _notice = 'خدمة الموقع مقفولة. افتحها من الإعدادات أو حرّك الخريطة بنفسك.');
    } on LocationDeniedForeverException {
      setState(() => _notice = 'إذن الموقع مرفوض نهائياً. افتح الإعدادات وسمح لأضمن بالموقع، أو حرّك الخريطة بنفسك.');
    } on LocationDeniedException {
      setState(() => _notice = 'ما سمحتش بالوصول لموقعك. مفيش مشكلة — حرّك الخريطة بنفسك أو اكتب العنوان يدوي.');
    } catch (_) {
      setState(() => _notice = 'مقدرناش نحدد موقعك دلوقتي. حرّك الخريطة بنفسك أو اكتب العنوان يدوي.');
    }
  }

  Future<void> _runSearch() async {
    // FIX-MAPSEARCH-01: the search had no error handling, no in-flight state and no "no results" message,
    // and a query shorter than two characters returned silently.
    final t = EdmnLocalizations.of(context);
    final q = _search.text.trim();
    if (q.length < 2) {
      showEdmnMessage(context, t.fieldRequired, error: true);
      return;
    }
    if (_searching) return;
    setState(() {
      _searching = true;
      _results = const [];
    });
    try {
      final r = await widget.searchFn(q);
      if (!mounted) return;
      setState(() => _results = r);
      if (r.isEmpty) showEdmnMessage(context, t.noResults);
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final addressLine = _address == null
        ? null
        : ([_address!.street, _address!.district, _address!.city].whereType<String>().where((s) => s.isNotEmpty).join('، ').isNotEmpty
            ? [_address!.street, _address!.district, _address!.city].whereType<String>().where((s) => s.isNotEmpty).join('، ')
            : _address!.formatted);
    return Scaffold(
      appBar: AppBar(title: Text(t.mapPickerTitle)),
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: _zoom,
            minZoom: 5,
            maxZoom: 19,
            onPositionChanged: _onMoved,
            cameraConstraint: CameraConstraint.containCenter(bounds: LatLngBounds(const LatLng(21.0, 23.5), const LatLng(32.6, 38.0))),
          ),
          children: [
            widget.tileLayerOverride ??
                TileLayer(
                  urlTemplate: MapPickerScreen.openFreeMapTiles,
                  userAgentPackageName: 'com.edmn.customer',
                ),
            SimpleAttributionWidget(
                  source: Text(MapPickerScreen.attribution.replaceFirst(' © OpenStreetMap', '\n© OpenStreetMap'), style: const TextStyle(fontSize: 10)),
                  alignment: Alignment.bottomLeft,
                ),
          ],
        ),
        // Fixed centre pin: the map moves under it.
        Center(child: Padding(padding: const EdgeInsets.only(bottom: 36), child: Icon(Icons.location_pin, key: const Key('map-pin'), size: 44, color: _inEgypt ? EdmnColors.primary : EdmnColors.error))),
        // Search box (Arabic results).
        Positioned(
          top: 12, left: 12, right: 12,
          child: Column(children: [
            EdmnTextField(
              key: const Key('map-search'),
              controller: _search,
              hint: t.mapSearchHint,
              icon: Icons.search,
              onSubmitted: (_) => _runSearch(),
            ),
            if (_searching)
              const Padding(
                key: Key('map-search-loading'),
                padding: EdgeInsetsDirectional.only(top: 4),
                child: LinearProgressIndicator(),
              ),
            if (_results.isNotEmpty)
              Card(
                key: const Key('map-search-results'),
                margin: const EdgeInsets.only(top: 4),
                child: Column(children: [
                  for (final r in _results)
                    ListTile(
                      dense: true,
                      title: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () {
                        // FIX-MAPACCURACY-01: a search result is not the device fix either.
                        setState(() {
                          _results = const [];
                          _accuracy = 0;
                        });
                        _map.move(LatLng(r.lat, r.lng), 16);
                      },
                    ),
                ]),
              ),
          ]),
        ),
        // «موقعي الحالي»
        Positioned(
          bottom: 132, right: 12,
          child: FloatingActionButton.small(
            key: const Key('map-my-location'),
            heroTag: 'my-location',
            onPressed: _locate,
            child: const Icon(Icons.my_location),
          ),
        ),
        // Bottom card: predicted address + confirm.
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: Card(
            key: const Key('map-address-card'),
            margin: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
            child: Padding(
              padding: const EdgeInsets.all(EdmnSpacing.screen),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: EdmnSpacing.sm),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(_notice!, key: const Key('map-notice'), style: EdmnType.secondary),
                      TextButton.icon(
                        key: const Key('map-open-settings'),
                        onPressed: Geolocator.openAppSettings,
                        icon: const Icon(Icons.settings_outlined),
                        label: Text(t.openSettings),
                      ),
                    ]),
                  ),
                if (!_inEgypt)
                  Text(t.deliveryEgyptOnly, key: const Key('map-outside-egypt'), style: EdmnType.bodyStrong.copyWith(color: EdmnColors.error))
                else if (_busy)
                  Text(t.locatingAddress, style: EdmnType.secondary)
                else
                  Text(addressLine ?? t.addressUnknown, key: const Key('map-address-line'), style: EdmnType.bodyStrong),
                const SizedBox(height: EdmnSpacing.sm),
                EdmnPrimaryButton(
                  key: const Key('map-confirm'),
                  label: t.confirmLocation,
                  onPressed: !_inEgypt
                      ? null
                      : () => Navigator.of(context).pop(MapPickResult(lat: _center.latitude, lng: _center.longitude, accuracy: _accuracy, address: _address)),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

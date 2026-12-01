import 'package:edmn_api/mobile.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:latlong2/latlong.dart';

import '../../common/ui.dart';
import '../../providers.dart';
import 'map_picker_screen.dart';
import 'quick_location.dart';

/// PKG-LOCATION-02 (owner answers 2026-12-01): the quick location picker, completely separate from the
/// customer profile. A VISITOR picks a governorate + area (+ an optional pin reusing the PKG-LOCATION-01
/// map screen — no new map) and sees shipping fees and delivery time priced by it; only the governorate,
/// area and pin are kept on the device. No name, no phone: phone verification stays mandatory at order
/// confirmation and in the protected deal, untouched.
Future<void> pickQuickLocation(BuildContext context, WidgetRef ref) => showEdmnBottomSheet<void>(
      context,
      title: EdmnLocalizations.of(context).quickLocationTitle,
      child: const _QuickLocationForm(),
    );

class _QuickLocationForm extends ConsumerStatefulWidget {
  const _QuickLocationForm();

  @override
  ConsumerState<_QuickLocationForm> createState() => _QuickLocationFormState();
}

class _QuickLocationFormState extends ConsumerState<_QuickLocationForm> {
  int? _gov;
  final _area = TextEditingController();
  double? _lat;
  double? _lng;

  @override
  void initState() {
    super.initState();
    final cur = ref.read(quickLocationProvider);
    _gov = cur?.governorateId;
    _area.text = cur?.area ?? '';
    _lat = cur?.lat;
    _lng = cur?.lng;
  }

  @override
  void dispose() {
    _area.dispose();
    super.dispose();
  }

  Future<void> _pickPin() async {
    final api = ref.read(mobileApiProvider);
    final r = await Navigator.of(context).push<MapPickResult>(MaterialPageRoute(
      builder: (_) => MapPickerScreen(
        reverseFn: api.geoReverse,
        searchFn: (q) async => [for (final i in await api.geoSearch(q)) (label: i.label, lat: i.lat, lng: i.lng)],
        initial: _lat != null && _lng != null ? LatLng(_lat!, _lng!) : null,
      ),
    ));
    if (r == null || !mounted) return;
    setState(() {
      _lat = r.lat;
      _lng = r.lng;
      final a = r.address;
      if (a != null) {
        if (a.governorateId != null) _gov = a.governorateId;
        final area = a.district ?? a.city;
        if (area != null && area.isNotEmpty) _area.text = area;
      }
    });
  }

  Future<void> _save() async {
    final gov = _gov;
    if (gov == null) return;
    final ctl = ref.read(quickLocationProvider.notifier);
    final loc = QuickLocation(governorateId: gov, area: _area.text.trim(), lat: _lat, lng: _lng);
    // Close synchronously inside the tap: awaiting the device write first lets the sheet's route settle
    // and a late pop() then pops the page UNDER the sheet.
    Navigator.of(context).pop();
    await ctl.set(loc);
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final en = languageOf(context) == 'en';
    final govs = ref.watch(governoratesProvider).value ?? const <ListGovernoratesResponseItemsItem>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t.quickLocationBody, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      const SizedBox(height: EdmnSpacing.sm),
      DropdownButtonFormField<int>(
        key: const Key('quick-governorate'),
        initialValue: _gov,
        isExpanded: true,
        decoration: InputDecoration(hintText: t.selectGovernorate, prefixIcon: const Icon(Icons.map_outlined)),
        items: [for (final g in govs) DropdownMenuItem(value: g.id, child: Text(en ? g.nameEn : g.nameAr))],
        onChanged: (v) => setState(() => _gov = v),
      ),
      const SizedBox(height: EdmnSpacing.sm),
      EdmnTextField(
        key: const Key('quick-area'),
        controller: _area,
        hint: t.cityHint,
        icon: Icons.location_city_rounded,
      ),
      const SizedBox(height: EdmnSpacing.sm),
      OutlinedButton.icon(
        key: const Key('quick-pin'),
        onPressed: _pickPin,
        icon: Icon(_lat == null ? Icons.add_location_alt_outlined : Icons.check_circle_outline, color: EdmnColors.primary),
        label: Text(_lat == null ? t.pinOptional : t.pinSet),
      ),
      const SizedBox(height: EdmnSpacing.md),
      EdmnPrimaryButton(
        key: const Key('quick-save'),
        label: t.saveLocation,
        onPressed: _gov == null ? null : _save,
      ),
      // Bottom clearance keeps the save button above the floating nav pill (same rule as the grids, PKG-UI-01).
      SizedBox(height: EdmnFloatingNavigation.clearanceOf(context)),
    ]);
  }
}

import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/category_images.dart';
import '../../common/governorate_field.dart';
import '../../common/share.dart';
import '../../common/ui.dart';
import '../../providers.dart';
import 'classifieds_providers.dart';

/// PKG-CLASSIFIEDS-01 — classified ads (vehicles + real estate). These are ADS, not products: no cart, no checkout and
/// no payment anywhere in this flow. The transfer happens at the traffic authority / notary, and every listing page
/// carries the fixed safety warning the server sends.

// ───────────────────────────── shared widgets ─────────────────────────────

class _Picked<T> {
  const _Picked(this.value);
  final T? value;
}

/// A tappable field that opens its options in a sheet: long lists (13 brands, 27 governorates) stay readable and
/// there is no dropdown state to reset when a wizard step rebuilds.
class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.hint, this.clearable = true});

  final String label;
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;
  final String? hint;
  final bool clearable;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final shown = options.where((o) => o.$1 == value).map((o) => o.$2).firstOrNull ?? hint ?? t.classifiedsOptional;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.xxs),
        child: Text(label, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
      ),
      InkWell(
        key: Key('choice-$label'),
        borderRadius: BorderRadius.circular(EdmnRadii.field),
        onTap: () async {
          final picked = await showModalBottomSheet<_Picked<T>>(
            context: context,
            showDragHandle: true,
            builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                if (clearable && value != null)
                  ListTile(
                    leading: const Icon(Icons.close),
                    title: Text(t.classifiedsFiltersClear),
                    onTap: () => Navigator.of(c).pop(const _Picked(null)),
                  ),
                for (final o in options)
                  ListTile(
                    title: Text(o.$2),
                    trailing: o.$1 == value ? const Icon(Icons.check, color: EdmnColors.primary) : null,
                    onTap: () => Navigator.of(c).pop(_Picked<T>(o.$1)),
                  ),
              ]),
            ),
          );
          if (picked != null) onChanged(picked.value);
        },
        child: Container(
          height: EdmnSizes.fieldHeight,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.md),
          decoration: BoxDecoration(
            color: EdmnColors.surface,
            border: Border.all(color: EdmnColors.border),
            borderRadius: BorderRadius.circular(EdmnRadii.field),
          ),
          child: Row(children: [
            Expanded(
              child: Text(shown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EdmnType.body.copyWith(color: value == null ? EdmnColors.textSecondary : EdmnColors.textPrimary)),
            ),
            const Icon(Icons.expand_more, color: EdmnColors.textSecondary),
          ]),
        ),
      ),
      const SizedBox(height: EdmnSpacing.sm),
    ]);
  }
}

String _statusLabel(EdmnLocalizations t, String status) => switch (status) {
      'DRAFT' => t.classifiedsStatusDRAFT,
      'PENDING' => t.classifiedsStatusPENDING,
      'ACTIVE' => t.classifiedsStatusACTIVE,
      'SOLD' => t.classifiedsStatusSOLD,
      'RENTED' => t.classifiedsStatusRENTED,
      'EXPIRED' => t.classifiedsStatusEXPIRED,
      'REJECTED' => t.classifiedsStatusREJECTED,
      'REMOVED' => t.classifiedsStatusREMOVED,
      _ => status,
    };

EdmnTone _statusTone(String status) => switch (status) {
      'ACTIVE' => EdmnTone.success,
      'PENDING' => EdmnTone.warning,
      'REJECTED' || 'REMOVED' => EdmnTone.danger,
      'SOLD' || 'RENTED' || 'EXPIRED' => EdmnTone.neutral,
      _ => EdmnTone.info,
    };

String _egp(BuildContext context, int piastres) => formatEgp(piastres, languageCode: languageOf(context));

/// Card headline pieces the spec asks for: photo, price, the three key specs, the place and since when.
class ListingCard extends StatelessWidget {
  const ListingCard({super.key, required this.id, required this.title, required this.pricePiasters, required this.negotiable, required this.specLine, required this.area, required this.governorateName, required this.imageUrl, required this.publishedAt, this.status});

  final String id;
  final String title;
  final int pricePiasters;
  final bool negotiable;
  final String specLine;
  final String area;
  final String governorateName;
  final String? imageUrl;
  final String? publishedAt;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final place = [area, governorateName].where((s) => s.isNotEmpty).join(' · ');
    return EdmnCard(
      onTap: () => context.push('/classifieds/listing/$id'),
      padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        EdmnThumb(url: imageUrl, size: 96),
        const SizedBox(width: EdmnSpacing.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: EdmnType.cardTitle),
            const SizedBox(height: EdmnSpacing.xxs),
            Text(_egp(context, pricePiasters), style: EdmnType.price.copyWith(color: EdmnColors.primary)),
            if (negotiable) Padding(padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs), child: Text(t.classifiedsNegotiable, style: EdmnType.caption)),
            if (specLine.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs), child: Text(specLine, style: EdmnType.secondary)),
            if (place.isNotEmpty) Padding(padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs), child: Text(place, style: EdmnType.caption)),
            const SizedBox(height: EdmnSpacing.xxs),
            Row(children: [
              if (publishedAt != null) Expanded(child: Text(formatDateTime(context, publishedAt, time: false), style: EdmnType.caption)),
              if (status != null) EdmnStatusChip(label: _statusLabel(t, status!), tone: _statusTone(status!)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ───────────────────────────── hub ─────────────────────────────

class ClassifiedsHomeScreen extends ConsumerStatefulWidget {
  const ClassifiedsHomeScreen({super.key});

  @override
  ConsumerState<ClassifiedsHomeScreen> createState() => _ClassifiedsHomeScreenState();
}

class _ClassifiedsHomeScreenState extends ConsumerState<ClassifiedsHomeScreen> {
  bool _precached = false;

  /// The two section photos are the first thing on the page: decoding them up front means the hub never flashes an
  /// empty card (and the golden shot is stable).
  void _precache(BuildContext context) {
    if (_precached) return;
    _precached = true;
    for (final slug in const ['vehicles', 'real-estate']) {
      final image = categoryImage(slug);
      if (image != null) {
        // ignore: discarded_futures
        precacheImage(image, context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final taxonomy = ref.watch(classifiedTaxonomyProvider);
    _precache(context);
    return EdmnAppScaffold(
      title: t.classifieds,
      body: AsyncView(
        value: taxonomy,
        onRetry: () => ref.invalidate(classifiedTaxonomyProvider),
        data: (tx) => ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, EdmnSpacing.xxl),
          children: [
            Text(t.classifiedsTagline, style: EdmnType.secondary),
            const SizedBox(height: EdmnSpacing.md),
            for (final section in tx.sections) ...[
              EdmnCard(
                onTap: () => context.push('/classifieds/${section.slug}'),
                padding: EdgeInsets.zero,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ClipRRect(
                    borderRadius: const BorderRadiusDirectional.vertical(top: Radius.circular(EdmnRadii.card)),
                    child: Image(image: categoryImage(section.slug) ?? const AssetImage('assets/categories/vehicles.jpg'), height: 132, fit: BoxFit.cover),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.all(EdmnSpacing.md),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(section.label, style: EdmnType.section),
                          const SizedBox(height: EdmnSpacing.xxs),
                          Text(section.categories.map((c) => c.label).join(' · '),
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: EdmnType.caption),
                        ]),
                      ),
                      const Icon(Icons.chevron_left, color: EdmnColors.textSecondary),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: EdmnSpacing.sm),
            ],
            const SizedBox(height: EdmnSpacing.sm),
            EdmnSectionHeader(title: t.classifiedsMyAds, icon: Icons.sell_outlined),
            Row(children: [
              Expanded(
                child: EdmnSecondaryButton(label: t.classifiedsMyAds, icon: Icons.list_alt_outlined, onPressed: () => context.push('/classifieds/mine')),
              ),
              const SizedBox(width: EdmnSpacing.sm),
              Expanded(
                child: EdmnSecondaryButton(label: t.classifiedsFavorites, icon: Icons.bookmark_border, onPressed: () => context.push('/classifieds/favorites')),
              ),
            ]),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnPrimaryButton(label: t.classifiedsNewAd, icon: Icons.add, onPressed: () => context.push('/classifieds/new')),
            const SizedBox(height: EdmnSpacing.md),
            EdmnNotice(message: tx.safetyWarning, tone: EdmnTone.warning, title: t.classifiedsSafetyTitle),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── browse a section ─────────────────────────────

class _Filters {
  String? category;
  String? area;
  int? governorateId;
  int? priceMin;
  int? priceMax;
  String? brand;
  String? model;
  int? yearFrom;
  int? yearTo;
  int? mileageMax;
  String? transmission;
  String? fuel;
  String? listingKind;
  String? propertyType;
  int? areaSqmMin;
  int? areaSqmMax;
  int? roomsMin;
  String? finishing;
  String sort = 'newest';

  int get count => [category, area, brand, model, transmission, fuel, listingKind, propertyType, finishing].where((v) => v != null).length +
      [governorateId, priceMin, priceMax, yearFrom, yearTo, mileageMax, areaSqmMin, areaSqmMax, roomsMin].where((v) => v != null).length;
}

class ClassifiedsBrowseScreen extends ConsumerStatefulWidget {
  const ClassifiedsBrowseScreen({super.key, required this.section, this.category});
  final String section;
  final String? category;

  @override
  ConsumerState<ClassifiedsBrowseScreen> createState() => _ClassifiedsBrowseScreenState();
}

class _ClassifiedsBrowseScreenState extends ConsumerState<ClassifiedsBrowseScreen> {
  final _filters = _Filters();
  final _items = <BrowseClassifiedsResponseItemsItem>[];
  int _page = 1;
  int _total = 0;
  bool _loading = false;
  bool _hasMore = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _filters.category = widget.category;
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _page = 1;
        _hasMore = true;
        _items.clear();
      }
    });
    final f = _filters;
    try {
      final page = await ref.read(mobileApiProvider).browseClassifieds(
            section: widget.section,
            category: f.category,
            governorateId: f.governorateId,
            area: f.area,
            priceMin: f.priceMin,
            priceMax: f.priceMax,
            brand: f.brand,
            model: f.model,
            yearFrom: f.yearFrom,
            yearTo: f.yearTo,
            mileageMax: f.mileageMax,
            transmission: f.transmission,
            fuel: f.fuel,
            listingKind: f.listingKind,
            propertyType: f.propertyType,
            areaSqmMin: f.areaSqmMin,
            areaSqmMax: f.areaSqmMax,
            roomsMin: f.roomsMin,
            finishing: f.finishing,
            sort: f.sort,
            page: _page,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.total;
        _hasMore = _items.length < page.total && page.items.isNotEmpty;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFilters(GetClassifiedTaxonomyResponseSectionsItem section) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => _FilterSheet(section: section, filters: _filters),
    );
    if (changed == true) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final taxonomy = ref.watch(classifiedTaxonomyProvider);
    final section = taxonomy.value?.sections.where((s) => s.slug == widget.section).firstOrNull;
    final title = section?.label ?? widget.section;
    return EdmnAppScaffold(
      title: title,
      actions: [
        IconButton(
          key: const Key('classifieds-filters'),
          tooltip: t.classifiedsFilters,
          onPressed: section == null ? null : () => _openFilters(section),
          icon: Badge(
            isLabelVisible: _filters.count > 0,
            label: Text('${_filters.count}'),
            child: const Icon(Icons.tune),
          ),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.sm, EdmnSpacing.screen, EdmnSpacing.xxl),
          children: [
            if (section != null && section.categories.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
                child: EdmnFilterPills<String>(
                  options: [('', t.classifiedsBrowseAll), for (final c in section.categories) (c.slug, c.label)],
                  selected: _filters.category ?? '',
                  onSelected: (v) {
                    setState(() => _filters.category = v.isEmpty ? null : v);
                    _load(reset: true);
                  },
                ),
              ),
            EdmnFilterPills<String>(
              options: [('newest', t.classifiedsSortNewest), ('cheapest', t.classifiedsSortCheapest), ('priciest', t.classifiedsSortPriciest)],
              selected: _filters.sort,
              onSelected: (v) {
                setState(() => _filters.sort = v);
                _load(reset: true);
              },
            ),
            const SizedBox(height: EdmnSpacing.sm),
            if (_total > 0) Padding(padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.xs), child: Text(t.classifiedsResultsCount(_total), style: EdmnType.caption)),
            if (_error != null && _items.isEmpty)
              EdmnErrorState(error: _error!, onRetry: () => _load(reset: true))
            else if (_items.isEmpty && !_loading)
              EdmnEmptyState(
                icon: Icons.storefront_outlined,
                title: t.classifiedsEmptyTitle,
                message: t.classifiedsEmptyMessage,
                actionLabel: t.classifiedsNewAd,
                onAction: () => context.push('/classifieds/new'),
              )
            else
              for (final item in _items)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
                  child: ListingCard(
                    id: item.id,
                    title: item.title,
                    pricePiasters: item.pricePiasters,
                    negotiable: item.negotiable,
                    specLine: item.specLine,
                    area: item.area,
                    governorateName: item.governorateName,
                    imageUrl: item.imageUrl,
                    publishedAt: item.publishedAt,
                  ),
                ),
            if (_items.isNotEmpty)
              EdmnPagination(
                hasMore: _hasMore,
                loading: _loading,
                error: _error,
                onLoadMore: () {
                  _page += 1;
                  _load();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.section, required this.filters});
  final GetClassifiedTaxonomyResponseSectionsItem section;
  final _Filters filters;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late final _priceFrom = TextEditingController(text: _egpOrEmpty(widget.filters.priceMin));
  late final _priceTo = TextEditingController(text: _egpOrEmpty(widget.filters.priceMax));
  late final _area = TextEditingController(text: widget.filters.area ?? '');
  late final _brandModel = TextEditingController(text: widget.filters.model ?? '');
  late final _yearFrom = TextEditingController(text: widget.filters.yearFrom?.toString() ?? '');
  late final _yearTo = TextEditingController(text: widget.filters.yearTo?.toString() ?? '');
  late final _mileage = TextEditingController(text: widget.filters.mileageMax?.toString() ?? '');
  late final _areaSqmMin = TextEditingController(text: widget.filters.areaSqmMin?.toString() ?? '');
  late final _areaSqmMax = TextEditingController(text: widget.filters.areaSqmMax?.toString() ?? '');
  late final _rooms = TextEditingController(text: widget.filters.roomsMin?.toString() ?? '');

  static String _egpOrEmpty(int? piastres) => piastres == null ? '' : (piastres ~/ 100).toString();

  @override
  void dispose() {
    for (final c in [_priceFrom, _priceTo, _area, _brandModel, _yearFrom, _yearTo, _mileage, _areaSqmMin, _areaSqmMax, _rooms]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final f = widget.filters;
    final vehicles = widget.section.slug == 'vehicles';
    final govs = ref.watch(governoratesProvider).value ?? const <ListGovernoratesResponseItemsItem>[];
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, 0, EdmnSpacing.screen, MediaQuery.viewInsetsOf(context).bottom + EdmnSpacing.lg),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.classifiedsFilters, style: EdmnType.section),
          const SizedBox(height: EdmnSpacing.md),
          ChoiceField<int>(
            label: t.classifiedsGovernorate,
            value: f.governorateId,
            hint: t.classifiedsGovernoratePick,
            options: [for (final g in govs) (g.id, GovernorateField.nameOf(context, g))],
            onChanged: (v) => setState(() => f.governorateId = v),
          ),
          EdmnTextField(controller: _area, hint: t.classifiedsArea),
          const SizedBox(height: EdmnSpacing.sm),
          Row(children: [
            Expanded(child: EdmnTextField(controller: _priceFrom, hint: t.classifiedsPriceFrom, keyboardType: TextInputType.number)),
            const SizedBox(width: EdmnSpacing.sm),
            Expanded(child: EdmnTextField(controller: _priceTo, hint: t.classifiedsPriceTo, keyboardType: TextInputType.number)),
          ]),
          const SizedBox(height: EdmnSpacing.sm),
          if (vehicles) ...[
            ChoiceField<String>(
              label: t.classifiedsBrand,
              value: f.brand,
              options: _brands(context, t),
              onChanged: (v) => setState(() => f.brand = v),
            ),
            EdmnTextField(controller: _brandModel, hint: t.classifiedsModel),
            const SizedBox(height: EdmnSpacing.sm),
            Row(children: [
              Expanded(child: EdmnTextField(controller: _yearFrom, hint: t.classifiedsYearFrom, keyboardType: TextInputType.number)),
              const SizedBox(width: EdmnSpacing.sm),
              Expanded(child: EdmnTextField(controller: _yearTo, hint: t.classifiedsYearTo, keyboardType: TextInputType.number)),
            ]),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnTextField(controller: _mileage, hint: t.classifiedsMileageMax, keyboardType: TextInputType.number),
            const SizedBox(height: EdmnSpacing.sm),
            ChoiceField<String>(label: t.classifiedsTransmission, value: f.transmission, options: _transmissions(t), onChanged: (v) => setState(() => f.transmission = v)),
            ChoiceField<String>(label: t.classifiedsFuel, value: f.fuel, options: _fuels(t), onChanged: (v) => setState(() => f.fuel = v)),
          ] else ...[
            ChoiceField<String>(
              label: t.classifiedsListingKind,
              value: f.listingKind,
              options: [('SALE', t.listingKindSale), ('RENT', t.listingKindRent)],
              onChanged: (v) => setState(() => f.listingKind = v),
            ),
            ChoiceField<String>(label: t.classifiedsPropertyType, value: f.propertyType, options: _propertyTypes(t), onChanged: (v) => setState(() => f.propertyType = v)),
            Row(children: [
              Expanded(child: EdmnTextField(controller: _areaSqmMin, hint: t.classifiedsAreaSqm, keyboardType: TextInputType.number)),
              const SizedBox(width: EdmnSpacing.sm),
              Expanded(child: EdmnTextField(controller: _areaSqmMax, hint: t.classifiedsAreaSqm, keyboardType: TextInputType.number)),
            ]),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnTextField(controller: _rooms, hint: t.classifiedsRoomsMin, keyboardType: TextInputType.number),
            const SizedBox(height: EdmnSpacing.sm),
            ChoiceField<String>(label: t.classifiedsFinishing, value: f.finishing, options: _finishings(t), onChanged: (v) => setState(() => f.finishing = v)),
          ],
          const SizedBox(height: EdmnSpacing.md),
          EdmnPrimaryButton(
            label: t.classifiedsFiltersApply,
            onPressed: () {
              f.area = _area.text.trim().isEmpty ? null : _area.text.trim();
              f.priceMin = parseEgpToPiastres(_priceFrom.text);
              f.priceMax = parseEgpToPiastres(_priceTo.text);
              f.yearFrom = int.tryParse(_yearFrom.text);
              f.yearTo = int.tryParse(_yearTo.text);
              f.mileageMax = int.tryParse(_mileage.text);
              f.areaSqmMin = int.tryParse(_areaSqmMin.text);
              f.areaSqmMax = int.tryParse(_areaSqmMax.text);
              f.roomsMin = int.tryParse(_rooms.text);
              if (vehicles) f.model = _brandModel.text.trim().isEmpty ? null : _brandModel.text.trim();
              Navigator.of(context).pop(true);
            },
          ),
          const SizedBox(height: EdmnSpacing.xs),
          EdmnSecondaryButton(
            label: t.classifiedsFiltersClear,
            onPressed: () {
              setState(() {
                f
                  ..category = null
                  ..area = null
                  ..governorateId = null
                  ..priceMin = null
                  ..priceMax = null
                  ..brand = null
                  ..model = null
                  ..yearFrom = null
                  ..yearTo = null
                  ..mileageMax = null
                  ..transmission = null
                  ..fuel = null
                  ..listingKind = null
                  ..propertyType = null
                  ..areaSqmMin = null
                  ..areaSqmMax = null
                  ..roomsMin = null
                  ..finishing = null;
                for (final c in [_priceFrom, _priceTo, _area, _brandModel, _yearFrom, _yearTo, _mileage, _areaSqmMin, _areaSqmMax, _rooms]) {
                  c.clear();
                }
              });
              Navigator.of(context).pop(true);
            },
          ),
        ]),
      ),
    );
  }
}

List<(String, String)> _brands(BuildContext context, EdmnLocalizations t) => [
      ('toyota', t.brandToyota),
      ('hyundai', t.brandHyundai),
      ('kia', t.brandKia),
      ('chevrolet', t.brandChevrolet),
      ('nissan', t.brandNissan),
      ('bmw', t.brandBmw),
      ('mercedes', t.brandMercedes),
      ('fiat', t.brandFiat),
      ('renault', t.brandRenault),
      ('skoda', t.brandSkoda),
      ('mg', t.brandMg),
      ('chery', t.brandChery),
      ('other', t.brandOther),
    ];

List<(String, String)> _transmissions(EdmnLocalizations t) => [('AUTOMATIC', t.transmissionAutomatic), ('MANUAL', t.transmissionManual)];
List<(String, String)> _fuels(EdmnLocalizations t) => [
      ('PETROL', t.fuelPetrol),
      ('DIESEL', t.fuelDiesel),
      ('GAS', t.fuelGas),
      ('ELECTRIC', t.fuelElectric),
      ('HYBRID', t.fuelHybrid),
    ];
List<(String, String)> _propertyTypes(EdmnLocalizations t) => [
      ('APARTMENT', t.propertyApartment),
      ('VILLA', t.propertyVilla),
      ('TOWNHOUSE', t.propertyTownhouse),
      ('SHOP', t.propertyShop),
      ('OFFICE', t.propertyOffice),
      ('CLINIC', t.propertyClinic),
      ('LAND', t.propertyLand),
      ('CHALET', t.propertyChalet),
      ('OTHER', t.propertyOther),
    ];
List<(String, String)> _finishings(EdmnLocalizations t) => [
      ('BRICK', t.finishingBrick),
      ('SEMI_FINISHED', t.finishingSemiFinished),
      ('FULLY_FINISHED', t.finishingFullyFinished),
      ('SUPER_LUX', t.finishingSuperLux),
    ];

// ───────────────────────────── one listing ─────────────────────────────

class ClassifiedsListingScreen extends ConsumerWidget {
  const ClassifiedsListingScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final listing = ref.watch(classifiedListingProvider(id));
    return EdmnAppScaffold(
      title: t.classifieds,
      body: AsyncView(
        value: listing,
        onRetry: () => ref.invalidate(classifiedListingProvider(id)),
        data: (l) => _ListingBody(listing: l),
      ),
    );
  }
}

class _ListingBody extends ConsumerStatefulWidget {
  const _ListingBody({required this.listing});
  final GetClassifiedListingResponse listing;

  @override
  ConsumerState<_ListingBody> createState() => _ListingBodyState();
}

class _ListingBodyState extends ConsumerState<_ListingBody> {
  bool _busy = false;
  String? _reportReason;

  GetClassifiedListingResponse get l => widget.listing;

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted && success != null) showEdmnMessage(context, success);
      if (mounted) refreshClassifieds(ref, listingId: l.id);
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSaved() {
    final t = EdmnLocalizations.of(context);
    return _run(
      () => ref.read(mobileApiProvider).favoriteClassifiedListing(l.id, !l.saved, idempotencyKey: newIdempotencyKey()),
      success: l.saved ? t.classifiedsUnsavedToast : t.classifiedsSavedToast,
    );
  }

  Future<void> _requestPhone() {
    final t = EdmnLocalizations.of(context);
    return _run(
      () => ref.read(mobileApiProvider).requestClassifiedPhone(l.id, idempotencyKey: newIdempotencyKey()),
      success: t.classifiedsPhoneRequestSent,
    );
  }

  Future<void> _message() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(mobileApiProvider).messageClassifiedAdvertiser(l.id, idempotencyKey: newIdempotencyKey());
      if (mounted) context.push('/messages/${r.conversationId}');
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _share() {
    final t = EdmnLocalizations.of(context);
    ref.read(shareServiceProvider).share(t.classifiedsShareText(l.title, _egp(context, l.pricePiasters), '${shareWebOrigin()}/classifieds/listing/${l.id}'));
  }

  Future<void> _report() async {
    final t = EdmnLocalizations.of(context);
    // FIX-CLSREASON-01: the report sent the translated label as the reason, so the same reason arrived as different
    // strings per language and could not be counted or mapped. The app sends a stable code; the label is for the sheet.
    final reasons = <(String, String)>[
      ('SCAM', t.reportReasonScam),
      ('WRONG_PRICE', t.reportReasonWrongPrice),
      ('DUPLICATE', t.reportReasonDuplicate),
      ('NOT_FOUND', t.reportReasonNotFound),
      ('OTHER', t.reportReasonOther),
    ];
    final note = TextEditingController();
    _reportReason = null;
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Padding(
          padding: EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, 0, EdmnSpacing.screen, MediaQuery.viewInsetsOf(c).bottom + EdmnSpacing.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t.classifiedsReport, style: EdmnType.section),
            const SizedBox(height: EdmnSpacing.md),
            for (final r in reasons)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_reportReason == r.$1 ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: _reportReason == r.$1 ? EdmnColors.primary : EdmnColors.textSecondary),
                title: Text(r.$2),
                onTap: () => setSheet(() => _reportReason = r.$1),
              ),
            EdmnTextField(controller: note, hint: t.classifiedsReportNote, maxLines: 3),
            const SizedBox(height: EdmnSpacing.md),
            EdmnPrimaryButton(
              label: t.classifiedsReport,
              onPressed: () {
                if (_reportReason == null) {
                  showEdmnMessage(c, t.classifiedsReportPickReason, error: true);
                  return;
                }
                Navigator.of(c).pop(true);
              },
            ),
          ]),
        ),
      ),
    );
    final reason = _reportReason;
    if (sent != true || reason == null || !mounted) return;
    await _run(
      () => ref.read(mobileApiProvider).reportClassifiedListing(l.id, reason: reason, note: note.text.trim(), idempotencyKey: newIdempotencyKey()),
      success: t.classifiedsReportDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final place = [l.area, l.governorateName].where((s) => s.isNotEmpty).join(' · ');
    final images = l.images.isEmpty ? [if (l.imageUrl != null) l.imageUrl!] : l.images;
    return ListView(
      padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.xxl),
      children: [
        if (images.isNotEmpty)
          EdmnImageGallery(urls: images)
        else
          Container(height: 220, color: EdmnColors.subtle, child: const Center(child: Icon(Icons.image_outlined, size: 48, color: EdmnColors.textSecondary))),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (l.mine) Padding(padding: const EdgeInsetsDirectional.only(end: EdmnSpacing.xs), child: EdmnStatusChip(label: t.classifiedsMine, tone: EdmnTone.info)),
              EdmnStatusChip(label: _statusLabel(t, l.status), tone: _statusTone(l.status)),
            ]),
            const SizedBox(height: EdmnSpacing.xs),
            Text(l.title, style: EdmnType.pageTitle),
            const SizedBox(height: EdmnSpacing.xxs),
            Text(_egp(context, l.pricePiasters), style: EdmnType.priceLarge.copyWith(color: EdmnColors.primary)),
            if (l.negotiable) Text(t.classifiedsNegotiable, style: EdmnType.caption),
            const SizedBox(height: EdmnSpacing.xs),
            Text('${l.categoryLabel}${l.specLine.isEmpty ? '' : ' · ${l.specLine}'}', style: EdmnType.secondary),
            if (place.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs),
                child: Row(children: [
                  const Icon(Icons.place_outlined, size: EdmnSizes.iconSm, color: EdmnColors.textSecondary),
                  const SizedBox(width: EdmnSpacing.xxs),
                  Expanded(child: Text(place, style: EdmnType.secondary)),
                ]),
              ),
            if (l.expiresAt != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xxs),
                child: Text(t.classifiedsExpiresAt(formatDateTime(context, l.expiresAt, time: false)), style: EdmnType.caption),
              ),
            const SizedBox(height: EdmnSpacing.md),
            // The owner's fixed warning: on every listing page, never shortened or hidden behind a tap.
            EdmnNotice(key: const Key('classifieds-safety-warning'), message: l.safetyWarning, tone: EdmnTone.warning, title: t.classifiedsSafetyTitle),
            const SizedBox(height: EdmnSpacing.md),
            if (l.specs.isNotEmpty) ...[
              EdmnSectionHeader(title: t.classifiedsSpecs, icon: Icons.list_alt_outlined),
              EdmnCard(
                child: Column(children: [
                  for (final row in l.specs)
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(vertical: EdmnSpacing.xxs),
                      child: Row(children: [
                        Expanded(child: Text(row.label, style: EdmnType.secondary)),
                        Text(row.value, style: EdmnType.bodyStrong),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: EdmnSpacing.md),
            ],
            EdmnSectionHeader(title: t.classifiedsDescription, icon: Icons.notes_outlined),
            Text(l.description, style: EdmnType.body),
            const SizedBox(height: EdmnSpacing.md),
            EdmnSectionHeader(title: t.classifiedsAdvertiser, icon: Icons.person_outline),
            EdmnCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.advertiser.name, style: EdmnType.bodyStrong),
                const SizedBox(height: EdmnSpacing.xxs),
                Text(t.classifiedsMemberSince(formatDateTime(context, l.advertiser.memberSince, time: false)), style: EdmnType.caption),
                if (l.phone != null) ...[
                  const SizedBox(height: EdmnSpacing.xs),
                  Row(children: [
                    const Icon(Icons.phone_outlined, size: EdmnSizes.iconSm, color: EdmnColors.primary),
                    const SizedBox(width: EdmnSpacing.xxs),
                    Text(l.phone!, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.primary)),
                  ]),
                ],
              ]),
            ),
            const SizedBox(height: EdmnSpacing.md),
            if (!l.mine && l.phone == null && l.phoneRequest != 'APPROVED')
              EdmnSecondaryButton(
                key: const Key('classifieds-request-phone'),
                label: l.phoneRequest == 'PENDING' ? t.classifiedsPhonePending : t.classifiedsRequestPhone,
                icon: Icons.phone_outlined,
                onPressed: l.phoneRequest == 'PENDING' ? null : _requestPhone,
              ),
            if (!l.mine && l.phoneRequest == 'DECLINED')
              Padding(padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.xs), child: Text(t.classifiedsPhoneDeclined, style: EdmnType.caption)),
            const SizedBox(height: EdmnSpacing.xs),
            if (!l.mine) EdmnPrimaryButton(key: const Key('classifieds-message'), label: t.classifiedsMessageAdvertiser, icon: Icons.chat_bubble_outline, onPressed: _busy ? null : _message),
            const SizedBox(height: EdmnSpacing.xs),
            Row(children: [
              Expanded(
                child: EdmnSecondaryButton(
                  key: const Key('classifieds-save'),
                  label: l.saved ? t.classifiedsSavedAd : t.classifiedsSaveAd,
                  icon: l.saved ? Icons.bookmark : Icons.bookmark_border,
                  compact: true,
                  onPressed: _busy ? null : _toggleSaved,
                ),
              ),
              const SizedBox(width: EdmnSpacing.xs),
              Expanded(child: EdmnSecondaryButton(label: t.share, icon: Icons.share_outlined, compact: true, onPressed: _share)),
            ]),
            const SizedBox(height: EdmnSpacing.xs),
            EdmnSecondaryButton(
              key: const Key('classifieds-report'),
              label: t.classifiedsReport,
              icon: Icons.flag_outlined,
              compact: true,
              destructive: true,
              onPressed: _busy ? null : _report,
            ),
          ]),
        ),
      ],
    );
  }
}

// ───────────────────────────── my ads, saved, number requests ─────────────────────────────

class ClassifiedsMineScreen extends ConsumerStatefulWidget {
  const ClassifiedsMineScreen({super.key});

  @override
  ConsumerState<ClassifiedsMineScreen> createState() => _ClassifiedsMineScreenState();
}

class _ClassifiedsMineScreenState extends ConsumerState<ClassifiedsMineScreen> {
  // FIX-CLSSTATUS-01: marking a listing sold or removed had no in-flight guard, so a double tap sent two
  // calls with different idempotency keys against the same listing.
  final Set<String> _busy = {};

  Future<void> _status(BuildContext context, String id, String status, String success) async {
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await ref.read(mobileApiProvider).setClassifiedListingStatus(id, status, idempotencyKey: newIdempotencyKey());
      if (context.mounted) showEdmnMessage(context, success);
      refreshClassifieds(ref, listingId: id);
    } catch (e) {
      if (context.mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return EdmnAppScaffold(
      title: t.classifiedsMyAds,
      actions: [
        IconButton(
          tooltip: t.classifiedsPhoneRequests,
          onPressed: () => context.push('/classifieds/phone-requests'),
          icon: const Icon(Icons.phone_callback_outlined),
        ),
      ],
      body: AsyncView(
        value: ref.watch(classifiedMineProvider),
        onRetry: () => ref.invalidate(classifiedMineProvider),
        data: (mine) => ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, EdmnSpacing.xxl),
          children: [
            Text(t.classifiedsMyAdsCount(mine.activeCount, mine.max), style: EdmnType.secondary),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnPrimaryButton(label: t.classifiedsNewAd, icon: Icons.add, onPressed: () => context.push('/classifieds/new')),
            const SizedBox(height: EdmnSpacing.md),
            if (mine.items.isEmpty)
              EdmnEmptyState(
                icon: Icons.sell_outlined,
                title: t.classifiedsEmptyMineTitle,
                message: t.classifiedsEmptyMineMessage,
                actionLabel: t.classifiedsNewAd,
                onAction: () => context.push('/classifieds/new'),
              )
            else
              for (final item in mine.items)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.md),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ListingCard(
                      id: item.id,
                      title: item.title,
                      pricePiasters: item.pricePiasters,
                      negotiable: item.negotiable,
                      specLine: item.specLine,
                      area: item.area,
                      governorateName: item.governorateName,
                      imageUrl: item.imageUrl,
                      publishedAt: item.publishedAt,
                      status: item.status,
                    ),
                    const SizedBox(height: EdmnSpacing.xs),
                    if (item.status == 'DRAFT' || item.status == 'REJECTED')
                      EdmnSecondaryButton(
                        label: t.classifiedsActionPublish,
                        icon: Icons.publish_outlined,
                        compact: true,
                        onPressed: () async {
                          try {
                            final r = await ref.read(mobileApiProvider).publishClassifiedListing(item.id, idempotencyKey: newIdempotencyKey());
                            if (context.mounted) showEdmnMessage(context, r.reviewRequired ? t.classifiedsPublishedReview : t.classifiedsPublishedLive);
                            refreshClassifieds(ref, listingId: item.id);
                          } catch (e) {
                            if (context.mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
                          }
                        },
                      ),
                    if (item.status == 'EXPIRED')
                      EdmnSecondaryButton(
                        label: t.classifiedsActionRenew,
                        icon: Icons.autorenew,
                        compact: true,
                        onPressed: () async {
                          try {
                            await ref.read(mobileApiProvider).renewClassifiedListing(item.id, idempotencyKey: newIdempotencyKey());
                            if (context.mounted) showEdmnMessage(context, t.classifiedsRenewed);
                            refreshClassifieds(ref, listingId: item.id);
                          } catch (e) {
                            if (context.mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
                          }
                        },
                      ),
                    if (item.status == 'ACTIVE')
                      Row(children: [
                        Expanded(
                          child: EdmnSecondaryButton(
                            label: item.section == 'vehicles' ? t.classifiedsActionSold : t.classifiedsActionRented,
                            icon: Icons.check_circle_outline,
                            onPressed: () async {
                              final ok = await showEdmnConfirmation(context,
                                  title: item.section == 'vehicles' ? t.classifiedsActionSold : t.classifiedsActionRented,
                                  message: item.title,
                                  confirmLabel: t.confirm);
                              if (ok && context.mounted) {
                                await _status(context, item.id, item.section == 'vehicles' ? 'SOLD' : 'RENTED', t.classifiedsStatusUpdated);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: EdmnSpacing.xs),
                        Expanded(
                          child: EdmnSecondaryButton(
                            label: t.classifiedsActionRemove,
                            icon: Icons.delete_outline,
                            destructive: true,
                            onPressed: () async {
                              final ok = await showEdmnConfirmation(context,
                                  title: t.classifiedsActionRemove, message: t.classifiedsRemoveConfirm, confirmLabel: t.confirm, destructive: true);
                              if (ok && context.mounted) await _status(context, item.id, 'REMOVED', t.classifiedsStatusUpdated);
                            },
                          ),
                        ),
                      ]),
                  ]),
                ),
          ],
        ),
      ),
    );
  }
}

class ClassifiedsFavoritesScreen extends ConsumerWidget {
  const ClassifiedsFavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    return EdmnAppScaffold(
      title: t.classifiedsFavorites,
      body: AsyncView(
        value: ref.watch(classifiedFavoritesProvider),
        onRetry: () => ref.invalidate(classifiedFavoritesProvider),
        data: (fav) => fav.items.isEmpty
            ? EdmnEmptyState(icon: Icons.bookmark_border, title: t.classifiedsEmptyFavoritesTitle, message: t.classifiedsEmptyFavoritesMessage)
            : ListView.separated(
                padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, EdmnSpacing.xxl),
                itemCount: fav.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: EdmnSpacing.sm),
                itemBuilder: (c, i) {
                  final item = fav.items[i];
                  return ListingCard(
                    id: item.id,
                    title: item.title,
                    pricePiasters: item.pricePiasters,
                    negotiable: item.negotiable,
                    specLine: item.specLine,
                    area: item.area,
                    governorateName: item.governorateName,
                    imageUrl: item.imageUrl,
                    publishedAt: item.publishedAt,
                  );
                },
              ),
      ),
    );
  }
}

class ClassifiedsPhoneRequestsScreen extends ConsumerStatefulWidget {
  const ClassifiedsPhoneRequestsScreen({super.key});

  @override
  ConsumerState<ClassifiedsPhoneRequestsScreen> createState() => _ClassifiedsPhoneRequestsScreenState();
}

class _ClassifiedsPhoneRequestsScreenState extends ConsumerState<ClassifiedsPhoneRequestsScreen> {
  // FIX-PHONEREQ-01: declining was one unconfirmed tap and a double tap sent two requests with different
  // keys; the row is now confirmed before it is declined and locked while its call is in flight.
  final Set<String> _busy = {};

  Future<void> _decide(BuildContext context, MyClassifiedPhoneRequestsResponseItemsItem r, String decision) async {
    final t = EdmnLocalizations.of(context);
    if (_busy.contains(r.id)) return;
    if (decision == 'DECLINED' &&
        !await showEdmnConfirmation(context, title: t.classifiedsDecline, message: '${r.requesterName} · ${r.listingTitle}', confirmLabel: t.confirmAction, destructive: true)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy.add(r.id));
    try {
      await ref.read(mobileApiProvider).decideClassifiedPhoneRequest(r.id, decision, idempotencyKey: newIdempotencyKey());
      if (context.mounted) showEdmnMessage(context, t.classifiedsDecisionDone);
      refreshClassifieds(ref);
    } catch (e) {
      if (context.mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(r.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return EdmnAppScaffold(
      title: t.classifiedsPhoneRequests,
      body: AsyncView(
        value: ref.watch(classifiedPhoneRequestsProvider),
        onRetry: () => ref.invalidate(classifiedPhoneRequestsProvider),
        data: (reqs) => reqs.items.isEmpty
            ? EdmnEmptyState(
                icon: Icons.phone_callback_outlined,
                title: t.classifiedsEmptyPhoneRequestsTitle,
                message: t.classifiedsEmptyPhoneRequestsMessage)
            : ListView.separated(
                padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, EdmnSpacing.xxl),
                itemCount: reqs.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: EdmnSpacing.sm),
                itemBuilder: (c, i) {
                  final r = reqs.items[i];
                  return EdmnCard(
                    onTap: () => context.push('/classifieds/listing/${r.listingId}'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.listingTitle, style: EdmnType.cardTitle),
                      const SizedBox(height: EdmnSpacing.xxs),
                      Text('${r.requesterName} · ${formatDateTime(context, r.createdAt, time: false)}', style: EdmnType.caption),
                      const SizedBox(height: EdmnSpacing.sm),
                      Row(children: [
                        Expanded(
                          child: EdmnSecondaryButton(
                            label: t.classifiedsApprove,
                            icon: Icons.check,
                            compact: true,
                            onPressed: _busy.contains(r.id) ? null : () => _decide(context, r, 'APPROVED'),
                          ),
                        ),
                        const SizedBox(width: EdmnSpacing.xs),
                        Expanded(
                          child: EdmnSecondaryButton(
                            label: t.classifiedsDecline,
                            icon: Icons.close,
                            compact: true,
                            destructive: true,
                            onPressed: _busy.contains(r.id) ? null : () => _decide(context, r, 'DECLINED'),
                          ),
                        ),
                      ]),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}

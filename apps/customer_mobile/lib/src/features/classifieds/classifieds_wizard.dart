import 'dart:convert';
import 'dart:typed_data';

import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/governorate_field.dart';
import '../../common/photo_pick.dart';
import '../../common/ui.dart';
import '../../providers.dart';
import 'classifieds_providers.dart';
import 'classifieds_screens.dart' show ChoiceField;

/// PKG-CLASSIFIEDS-01 — «أضف إعلان»: القسم ← المواصفات ← الصور ← السعر والمكان ← مراجعة ← نشر.
/// Publishing is free and needs a verified phone; the first ad of a user is reviewed by hand. Nothing here takes money:
/// no cart, no checkout, no payment.
class ClassifiedsWizardScreen extends ConsumerStatefulWidget {
  const ClassifiedsWizardScreen({super.key});

  @override
  ConsumerState<ClassifiedsWizardScreen> createState() => _ClassifiedsWizardScreenState();
}

class _ClassifiedsWizardScreenState extends ConsumerState<ClassifiedsWizardScreen> {
  static const _minPhotos = 3;
  static const _maxPhotos = 20;
  static const _minDescription = 30;

  int _step = 0;
  bool _busy = false;

  // FIX-CLS-01: keep the idempotency keys and the created listing id across retries, so a failed publish
  // retries against the same listing instead of creating a duplicate draft.
  String? _createdId;
  String? _createKey;
  String? _updateKey;
  String? _publishKey;

  // step 1
  String? _section;
  String? _category;

  // step 2 — details + specs
  final _title = TextEditingController();
  final _description = TextEditingController();
  String? _brand;
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _mileage = TextEditingController();
  String? _transmission;
  String? _fuel;
  String? _condition;
  final _engineCc = TextEditingController();
  final _color = TextEditingController();
  final _owners = TextEditingController();
  final _license = TextEditingController();
  String? _listingKind;
  String? _propertyType;
  final _areaSqm = TextEditingController();
  final _rooms = TextEditingController();
  final _bathrooms = TextEditingController();
  final _floor = TextEditingController();
  String? _finishing;
  String? _furnished;
  String? _paymentMethod;
  final _downPayment = TextEditingController();
  final _compound = TextEditingController();

  // step 3 — photos
  final _photos = <(Uint8List, String)>[];

  // step 4 — price and place
  final _price = TextEditingController();
  bool _negotiable = false;
  int? _governorateId;
  final _area = TextEditingController();

  @override
  void dispose() {
    for (final c in [
      _title, _description, _model, _year, _mileage, _engineCc, _color, _owners, _license,
      _areaSqm, _rooms, _bathrooms, _floor, _downPayment, _compound, _price, _area,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _vehicles => _section == 'vehicles';

  static const _residential = {'APARTMENT', 'VILLA', 'TOWNHOUSE', 'CHALET'};

  String? _validateStep() {
    final t = EdmnLocalizations.of(context);
    switch (_step) {
      case 0:
        if (_section == null) return t.classifiedsPickSection;
        if (_category == null) return t.classifiedsPickCategory;
        return null;
      case 1:
        if (_title.text.trim().length < 3) return t.classifiedsRequired;
        if (_description.text.trim().length < _minDescription) return t.classifiedsDescriptionTooShort;
        if (_vehicles) {
          if (_brand == null || _model.text.trim().isEmpty) return t.classifiedsSpecsInvalid;
          if (int.tryParse(_year.text) == null || int.tryParse(_mileage.text) == null) return t.classifiedsInvalidNumber;
          if (_transmission == null || _fuel == null || _condition == null) return t.classifiedsSpecsInvalid;
          if (_engineCc.text.trim().isNotEmpty && int.tryParse(_engineCc.text) == null) return t.classifiedsInvalidNumber;
          if (_owners.text.trim().isNotEmpty && int.tryParse(_owners.text) == null) return t.classifiedsInvalidNumber;
          if (_license.text.trim().isNotEmpty && !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(_license.text.trim())) return t.classifiedsInvalidNumber;
        } else {
          if (_listingKind == null || _propertyType == null || _finishing == null || _furnished == null || _paymentMethod == null) {
            return t.classifiedsSpecsInvalid;
          }
          if (int.tryParse(_areaSqm.text) == null) return t.classifiedsInvalidNumber;
          if (_residential.contains(_propertyType) && (int.tryParse(_rooms.text) == null || int.tryParse(_bathrooms.text) == null)) {
            return t.classifiedsSpecsInvalid;
          }
          if (_paymentMethod == 'INSTALLMENT' && parseEgpToPiastres(_downPayment.text) == null) return t.classifiedsSpecsInvalid;
        }
        return null;
      case 2:
        return _photos.length < _minPhotos ? t.classifiedsPhotosCount(_photos.length, _minPhotos) : null;
      case 3:
        if (parseEgpToPiastres(_price.text) == null) return t.classifiedsInvalidNumber;
        if (_governorateId == null) return t.classifiedsGovernoratePick;
        if (_area.text.trim().length < 2) return t.classifiedsRequired;
        return null;
      default:
        return null;
    }
  }

  int? get _downPaymentPiasters => _paymentMethod == 'INSTALLMENT' ? parseEgpToPiastres(_downPayment.text) : null;

  Map<String, Object> _specs() {
    if (_vehicles) {
      return {
        'brand': _brand!,
        'model': _model.text.trim(),
        'year': int.parse(_year.text),
        'mileageKm': int.parse(_mileage.text),
        'transmission': _transmission!,
        'fuel': _fuel!,
        'condition': _condition!,
        if (_engineCc.text.trim().isNotEmpty) 'engineCc': int.parse(_engineCc.text),
        if (_color.text.trim().isNotEmpty) 'color': _color.text.trim(),
        if (_owners.text.trim().isNotEmpty) 'ownersCount': int.parse(_owners.text),
        if (_license.text.trim().isNotEmpty) 'licenseValidUntil': _license.text.trim(),
      };
    }
    return {
      'listingKind': _listingKind!,
      'propertyType': _propertyType!,
      'areaSqm': int.parse(_areaSqm.text),
      if (_rooms.text.trim().isNotEmpty) 'rooms': int.parse(_rooms.text),
      if (_bathrooms.text.trim().isNotEmpty) 'bathrooms': int.parse(_bathrooms.text),
      if (_floor.text.trim().isNotEmpty) 'floor': int.parse(_floor.text),
      'finishing': _finishing!,
      'furnished': _furnished!,
      'paymentMethod': _paymentMethod!,
      'downPaymentPiasters': ?_downPaymentPiasters,
      if (_compound.text.trim().isNotEmpty) 'compound': _compound.text.trim(),
    };
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= _maxPhotos) return;
    final picked = await pickPhoto(context, ref);
    if (picked == null) return;
    setState(() => _photos.add((picked.bytes, picked.name)));
  }

  Future<void> _submit() async {
    final t = EdmnLocalizations.of(context);
    setState(() => _busy = true);
    final api = ref.read(mobileApiProvider);
    try {
      final fields = <String, String>{
        'section': _section!,
        'category': _category!,
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'pricePiasters': '${parseEgpToPiastres(_price.text)}',
        // z.coerce.boolean() on the server reads any non-empty string as true, so the flag is only ever sent when set.
        if (_negotiable) 'negotiable': 'true',
        'governorateId': '$_governorateId',
        'area': _area.text.trim(),
        'specs': jsonEncode(_specs()),
      };
      final String createdId;
      if (_createdId == null) {
        createdId = (await api.createClassifiedListing(fields: fields, photos: _photos, idempotencyKey: _createKey ??= newIdempotencyKey())).id;
        _createdId = createdId;
      } else {
        createdId = _createdId!;
        await api.updateClassifiedListing(createdId, fields: fields, photos: _photos, idempotencyKey: _updateKey ??= newIdempotencyKey());
      }
      final published = await api.publishClassifiedListing(createdId, idempotencyKey: _publishKey ??= newIdempotencyKey());
      if (!mounted) return;
      refreshClassifieds(ref, listingId: createdId);
      showEdmnMessage(context, published.reviewRequired ? t.classifiedsPublishedReview : t.classifiedsPublishedLive);
      context.pushReplacement('/classifieds/mine');
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    final problem = _validateStep();
    if (problem != null) {
      showEdmnMessage(context, problem, error: true);
      return;
    }
    if (_step == 4) {
      _submit();
      return;
    }
    setState(() => _step += 1);
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final steps = [t.classifiedsStepSection, t.classifiedsSpecs, t.classifiedsStepPhotos, t.classifiedsStepPrice, t.classifiedsStepReview];
    return EdmnAppScaffold(
      title: t.classifiedsWizardTitle,
      // FIX-WIZARDBACK-01: leaving from the first step dropped the whole ad (photos included) with no
      // question; it now asks first, and step navigation is unchanged.
      onBack: _step == 0
          ? () async {
              final leave = await showEdmnConfirmation(
                context,
                title: t.classifiedsWizardTitle,
                message: t.classifiedsDiscardDraftConfirm,
                confirmLabel: t.confirmAction,
                destructive: true,
              );
              if (leave && context.mounted) Navigator.of(context).maybePop();
            }
          : () => setState(() => _step -= 1),
      body: AsyncView(
        value: ref.watch(classifiedTaxonomyProvider),
        onRetry: () => ref.invalidate(classifiedTaxonomyProvider),
        data: (tx) {
          final section = tx.sections.where((s) => s.slug == _section).firstOrNull;
          return ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(EdmnSpacing.screen, EdmnSpacing.md, EdmnSpacing.screen, EdmnSpacing.xxl),
            children: [
              LinearProgressIndicator(value: (_step + 1) / steps.length),
              const SizedBox(height: EdmnSpacing.sm),
              Text('${_step + 1}/${steps.length} · ${steps[_step]}', style: EdmnType.caption),
              const SizedBox(height: EdmnSpacing.md),
              if (_step == 0) ...[
                for (final s in tx.sections)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
                    child: EdmnCard(
                      onTap: () => setState(() {
                        _section = s.slug;
                        _category = null;
                      }),
                      color: _section == s.slug ? EdmnColors.primaryLight : EdmnColors.surface,
                      child: Row(children: [
                        Expanded(child: Text(s.label, style: EdmnType.bodyStrong)),
                        if (_section == s.slug) const Icon(Icons.check_circle, color: EdmnColors.primary),
                      ]),
                    ),
                  ),
                if (section != null) ...[
                  const SizedBox(height: EdmnSpacing.sm),
                  EdmnSectionHeader(title: t.classifiedsCategoryField, icon: Icons.category_outlined),
                  for (final c in section.categories)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.xs),
                      child: EdmnCard(
                        onTap: () => setState(() => _category = c.slug),
                        color: _category == c.slug ? EdmnColors.primaryLight : EdmnColors.surface,
                        padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
                        child: Row(children: [
                          Expanded(child: Text(c.label, style: EdmnType.body)),
                          if (_category == c.slug) const Icon(Icons.check_circle, color: EdmnColors.primary),
                        ]),
                      ),
                    ),
                ],
              ],
              if (_step == 1) ...[
                EdmnTextField(controller: _title, hint: t.classifiedsTitleField),
                const SizedBox(height: EdmnSpacing.sm),
                EdmnTextField(controller: _description, hint: t.classifiedsDescriptionHint, maxLines: 5),
                const SizedBox(height: EdmnSpacing.md),
                EdmnSectionHeader(title: t.classifiedsSpecs, icon: Icons.list_alt_outlined),
                if (_vehicles) ...[
                  ChoiceField<String>(label: t.classifiedsBrand, value: _brand, options: _brandOptions(t), onChanged: (v) => setState(() => _brand = v)),
                  EdmnTextField(controller: _model, hint: t.classifiedsModel),
                  const SizedBox(height: EdmnSpacing.sm),
                  Row(children: [
                    Expanded(child: EdmnTextField(controller: _year, hint: t.classifiedsYearFrom, keyboardType: TextInputType.number)),
                    const SizedBox(width: EdmnSpacing.sm),
                    Expanded(child: EdmnTextField(controller: _mileage, hint: t.classifiedsMileageMax, keyboardType: TextInputType.number)),
                  ]),
                  const SizedBox(height: EdmnSpacing.sm),
                  ChoiceField<String>(label: t.classifiedsTransmission, value: _transmission, options: _transmissionOptions(t), onChanged: (v) => setState(() => _transmission = v)),
                  ChoiceField<String>(label: t.classifiedsFuel, value: _fuel, options: _fuelOptions(t), onChanged: (v) => setState(() => _fuel = v)),
                  ChoiceField<String>(label: t.classifiedsCondition, value: _condition, options: _conditionOptions(t), onChanged: (v) => setState(() => _condition = v)),
                  EdmnTextField(controller: _engineCc, hint: t.classifiedsEngineCc, keyboardType: TextInputType.number),
                  const SizedBox(height: EdmnSpacing.sm),
                  EdmnTextField(controller: _color, hint: t.classifiedsColor),
                  const SizedBox(height: EdmnSpacing.sm),
                  EdmnTextField(controller: _owners, hint: t.classifiedsOwnersCount, keyboardType: TextInputType.number),
                  const SizedBox(height: EdmnSpacing.sm),
                  EdmnTextField(controller: _license, hint: t.classifiedsLicenseValidUntil),
                ] else ...[
                  ChoiceField<String>(
                    label: t.classifiedsListingKind,
                    value: _listingKind,
                    options: [('SALE', t.listingKindSale), ('RENT', t.listingKindRent)],
                    onChanged: (v) => setState(() => _listingKind = v),
                  ),
                  ChoiceField<String>(label: t.classifiedsPropertyType, value: _propertyType, options: _propertyTypeOptions(t), onChanged: (v) => setState(() => _propertyType = v)),
                  EdmnTextField(controller: _areaSqm, hint: t.classifiedsAreaSqm, keyboardType: TextInputType.number),
                  const SizedBox(height: EdmnSpacing.sm),
                  Row(children: [
                    Expanded(child: EdmnTextField(controller: _rooms, hint: t.classifiedsRooms, keyboardType: TextInputType.number)),
                    const SizedBox(width: EdmnSpacing.sm),
                    Expanded(child: EdmnTextField(controller: _bathrooms, hint: t.classifiedsBathrooms, keyboardType: TextInputType.number)),
                  ]),
                  const SizedBox(height: EdmnSpacing.sm),
                  EdmnTextField(controller: _floor, hint: t.classifiedsFloor, keyboardType: TextInputType.number),
                  const SizedBox(height: EdmnSpacing.sm),
                  ChoiceField<String>(label: t.classifiedsFinishing, value: _finishing, options: _finishingOptions(t), onChanged: (v) => setState(() => _finishing = v)),
                  ChoiceField<String>(
                    label: t.furnishedYes,
                    value: _furnished,
                    options: [('YES', t.furnishedYes), ('NO', t.furnishedNo)],
                    onChanged: (v) => setState(() => _furnished = v),
                  ),
                  ChoiceField<String>(
                    label: t.paymentCash,
                    value: _paymentMethod,
                    options: [('CASH', t.paymentCash), ('INSTALLMENT', t.paymentInstallment)],
                    onChanged: (v) => setState(() => _paymentMethod = v),
                  ),
                  if (_paymentMethod == 'INSTALLMENT') EdmnTextField(controller: _downPayment, hint: t.classifiedsDownPayment, keyboardType: TextInputType.number),
                  if (_paymentMethod == 'INSTALLMENT') const SizedBox(height: EdmnSpacing.sm),
                  EdmnTextField(controller: _compound, hint: t.classifiedsCompound),
                ],
              ],
              if (_step == 2) ...[
                Text(t.classifiedsPhotosHint, style: EdmnType.secondary),
                const SizedBox(height: EdmnSpacing.xs),
                Text(t.classifiedsPhotosCount(_photos.length, _minPhotos), style: EdmnType.caption),
                const SizedBox(height: EdmnSpacing.sm),
                Wrap(spacing: EdmnSpacing.xs, runSpacing: EdmnSpacing.xs, children: [
                  for (var i = 0; i < _photos.length; i++)
                    Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(EdmnRadii.small),
                        child: Image.memory(_photos[i].$1, width: 96, height: 96, fit: BoxFit.cover),
                      ),
                      PositionedDirectional(
                        top: 0,
                        end: 0,
                        child: InkWell(
                          onTap: () => setState(() => _photos.removeAt(i)),
                          child: Container(
                            decoration: const BoxDecoration(color: EdmnColors.scrim, shape: BoxShape.circle),
                            padding: const EdgeInsetsDirectional.all(2),
                            child: const Icon(Icons.close, size: 16, color: Colors.white),
                          ),
                        ),
                      ),
                    ]),
                ]),
                const SizedBox(height: EdmnSpacing.sm),
                if (_photos.length < _maxPhotos) EdmnSecondaryButton(label: t.classifiedsAddPhoto, icon: Icons.add_a_photo_outlined, onPressed: _addPhoto),
              ],
              if (_step == 3) ...[
                EdmnTextField(controller: _price, hint: t.classifiedsPriceRange, keyboardType: TextInputType.number),
                const SizedBox(height: EdmnSpacing.xs),
                EdmnInkSwitchListTile(
                  value: _negotiable,
                  onChanged: (v) => setState(() => _negotiable = v),
                  title: Text(t.classifiedsNegotiable, style: EdmnType.body),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: EdmnSpacing.sm),
                GovernorateField(value: _governorateId, onChanged: (v) => setState(() => _governorateId = v), label: t.classifiedsGovernorate),
                EdmnTextField(controller: _area, hint: t.classifiedsArea),
              ],
              if (_step == 4) ...[
                EdmnCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_title.text.trim(), style: EdmnType.cardTitle),
                    const SizedBox(height: EdmnSpacing.xxs),
                    // FIX-CLSPRICE-01: the review card printed the typed price as raw text ("12000") while the
                    // card and the details screen of the same listing use the shared money format.
                    Text(formatEgp(parseEgpToPiastres(_price.text), languageCode: languageOf(context)), style: EdmnType.price.copyWith(color: EdmnColors.primary)),
                    if (_negotiable) Text(t.classifiedsNegotiable, style: EdmnType.caption),
                    const SizedBox(height: EdmnSpacing.xs),
                    Text('${section?.label ?? ''} · ${section?.categories.where((c) => c.slug == _category).map((c) => c.label).firstOrNull ?? ''}', style: EdmnType.secondary),
                    const SizedBox(height: EdmnSpacing.xxs),
                    Text('${_photos.length} · ${_area.text.trim()}', style: EdmnType.caption),
                  ]),
                ),
                const SizedBox(height: EdmnSpacing.md),
                EdmnNotice(message: tx.safetyWarning, tone: EdmnTone.warning, title: t.classifiedsSafetyTitle),
                const SizedBox(height: EdmnSpacing.sm),
                Text(t.classifiedsReviewNote, style: EdmnType.caption),
              ],
              const SizedBox(height: EdmnSpacing.lg),
              EdmnPrimaryButton(
                key: const Key('classifieds-wizard-next'),
                label: _step == 4 ? t.classifiedsSubmit : t.classifiedsNext,
                loading: _busy,
                onPressed: _busy ? null : _next,
              ),
              if (_step > 0) ...[
                const SizedBox(height: EdmnSpacing.xs),
                EdmnSecondaryButton(label: t.classifiedsBack, onPressed: _busy ? null : () => setState(() => _step -= 1)),
              ],
            ],
          );
        },
      ),
    );
  }
}

List<(String, String)> _brandOptions(EdmnLocalizations t) => [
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
List<(String, String)> _transmissionOptions(EdmnLocalizations t) => [('AUTOMATIC', t.transmissionAutomatic), ('MANUAL', t.transmissionManual)];
List<(String, String)> _fuelOptions(EdmnLocalizations t) => [
      ('PETROL', t.fuelPetrol),
      ('DIESEL', t.fuelDiesel),
      ('GAS', t.fuelGas),
      ('ELECTRIC', t.fuelElectric),
      ('HYBRID', t.fuelHybrid),
    ];
List<(String, String)> _conditionOptions(EdmnLocalizations t) => [('ZERO', t.conditionZero), ('USED', t.conditionUsed)];
List<(String, String)> _propertyTypeOptions(EdmnLocalizations t) => [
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
List<(String, String)> _finishingOptions(EdmnLocalizations t) => [
      ('BRICK', t.finishingBrick),
      ('SEMI_FINISHED', t.finishingSemiFinished),
      ('FULLY_FINISHED', t.finishingFullyFinished),
      ('SUPER_LUX', t.finishingSuperLux),
    ];

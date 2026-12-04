import 'package:edmn_api/mobile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// PKG-CLASSIFIEDS-01: the two sections, their sub-categories and the fixed safety warning come from the API, so the
/// app can never show a taxonomy or a warning the server does not use.
final classifiedTaxonomyProvider =
    FutureProvider<GetClassifiedTaxonomyResponse>((ref) => ref.watch(mobileApiProvider).classifiedTaxonomy());

/// One listing (gallery, specs table, advertiser, the mandatory safety warning, my phone request state).
final classifiedListingProvider =
    FutureProvider.autoDispose.family<GetClassifiedListingResponse, String>((ref, id) => ref.watch(mobileApiProvider).classifiedListing(id));

/// My ads in both sections with how many are live out of the allowed maximum.
final classifiedMineProvider = FutureProvider<MyClassifiedListingsResponse>((ref) async {
  if (!ref.watch(signedInProvider)) return const MyClassifiedListingsResponse(items: [], activeCount: 0, max: 0);
  return ref.watch(mobileApiProvider).myClassifiedListings();
});

final classifiedFavoritesProvider = FutureProvider<MyClassifiedFavoritesResponse>((ref) async {
  if (!ref.watch(signedInProvider)) return const MyClassifiedFavoritesResponse(items: []);
  return ref.watch(mobileApiProvider).myClassifiedFavorites();
});

/// Number requests waiting for my approval on my own ads.
final classifiedPhoneRequestsProvider = FutureProvider<MyClassifiedPhoneRequestsResponse>((ref) async {
  if (!ref.watch(signedInProvider)) return const MyClassifiedPhoneRequestsResponse(items: []);
  return ref.watch(mobileApiProvider).myClassifiedPhoneRequests();
});

/// After any listing action (publish, renew, status, favorite, phone decision) refresh everything it can change.
void refreshClassifieds(WidgetRef ref, {String? listingId}) {
  ref.invalidate(classifiedMineProvider);
  ref.invalidate(classifiedFavoritesProvider);
  ref.invalidate(classifiedPhoneRequestsProvider);
  if (listingId != null) ref.invalidate(classifiedListingProvider(listingId));
}

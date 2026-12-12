import 'package:edmn_design/edmn_design.dart';

/// One mapping from a product status to its chip tone, shared by the products list and the editor.
///
/// FIX-STATUSTONE-01: the list painted every status that is not LIVE as neutral while the editor painted
/// REJECTED red and the rest amber, so the same product looked different in the two screens.
EdmnTone productStatusTone(String status) => switch (status) {
      'LIVE' => EdmnTone.success,
      'REJECTED' => EdmnTone.danger,
      'SUSPENDED' => EdmnTone.danger,
      _ => EdmnTone.warning,
    };

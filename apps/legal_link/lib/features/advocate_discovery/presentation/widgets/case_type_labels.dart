import '../../../../l10n/app_localizations.dart';

/// Maps the six wire case types (criminal|bail|family|property|labor|
/// women_child) to localized labels. Reuses the existing ARB
/// `specialization*` keys (same taxonomy, PRD F2).
String caseTypeLabel(String wire, AppLocalizations l10n) {
  switch (wire) {
    case 'criminal':
      return l10n.specializationCriminal;
    case 'bail':
      return l10n.specializationBail;
    case 'family':
      return l10n.specializationFamily;
    case 'property':
      return l10n.specializationProperty;
    case 'labor':
      return l10n.specializationLabor;
    case 'women_child':
      return l10n.specializationWomenChild;
    default:
      return wire;
  }
}

const caseTypeWireValues = [
  'bail',
  'criminal',
  'family',
  'property',
  'labor',
  'women_child',
];

String? inviteFragmentFromLink(String link, {bool allowQuery = false}) {
  final uri = Uri.tryParse(link);
  if (uri == null) return null;
  final fragment = uri.fragment;
  if (fragment.startsWith('bagatelle=v1.')) return '#$fragment';
  if (!allowQuery) return null;
  final values = uri.queryParametersAll['bagatelle'];
  if (values == null || values.length != 1) return null;
  final value = values.single;
  return value.startsWith('v1.') ? '#bagatelle=$value' : null;
}

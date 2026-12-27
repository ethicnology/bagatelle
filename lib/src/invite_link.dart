String? inviteFragmentFromLink(String link) {
  final uri = Uri.tryParse(link);
  if (uri == null) return null;
  final fragment = uri.fragment;
  if (fragment.startsWith('bagatelle=v1.')) return '#$fragment';
  return null;
}

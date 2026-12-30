import 'package:kit/kit.dart';

Uri resolveInviteBase({required String configuredWebOrigin, Uri? webLocation}) {
  if (configuredWebOrigin.isNotEmpty) {
    final uri = Uri.parse(configuredWebOrigin);
    if (uri.scheme != 'https' ||
        !KitGroupInvite.allowsOrigin(uri) ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'BAGATELLE_WEB_ORIGIN must be an HTTPS origin',
      );
    }
    return uri.replace(path: '/');
  }
  if (webLocation != null &&
      (webLocation.scheme == 'https' || webLocation.scheme == 'http') &&
      KitGroupInvite.allowsOrigin(webLocation)) {
    // Preserve a subpath deployment, but never share unrelated URL state.
    return Uri.parse(webLocation.origin).replace(path: webLocation.path);
  }
  return Uri.parse('bagatelle://invite');
}

String? inviteFragmentFromLink(String link) {
  final uri = Uri.tryParse(link);
  if (uri == null) return null;
  final fragment = uri.fragment;
  // Route unknown capability versions to the decoder's visible error too.
  if (fragment.startsWith('bagatelle=') || fragment.startsWith('/join/v')) {
    return '#$fragment';
  }
  return null;
}

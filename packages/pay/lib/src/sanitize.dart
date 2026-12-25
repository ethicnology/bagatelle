final _controls = RegExp(r'[\x00-\x1f\x7f]');

String sanitizeNote(String value) => value.replaceAll(_controls, '').trim();

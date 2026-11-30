final _separators = RegExp(r'[\s-]');
final _format = RegExp(r'^(?:08|\+?62)[0-9]{8,13}$');

String stripPhoneSeparators(String value) =>
    value.trim().replaceAll(_separators, '');

bool isIndonesianPhone(String value) => _format.hasMatch(value);

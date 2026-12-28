import 'constants.dart';

String? validatePin(String pin) {
  if (pin.isEmpty) return 'Inserisci un PIN';
  if (!RegExp(r'^[0-9]+$').hasMatch(pin)) {
    return 'Il PIN deve contenere solo numeri';
  }
  if (pin.length < pinMinLength) {
    return 'Il PIN deve avere almeno $pinMinLength cifre';
  }
  if (pin.length > pinMaxLength) {
    return 'Il PIN deve avere al massimo $pinMaxLength cifre';
  }
  return null;
}

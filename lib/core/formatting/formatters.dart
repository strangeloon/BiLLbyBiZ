import 'package:intl/intl.dart';

String formatCurrency(
  num amount, {
  String locale = 'en_IN',
  String? currencyCode,
}) {
  return NumberFormat.currency(locale: locale, name: currencyCode)
      .format(amount);
}

String formatDate(DateTime date, {String locale = 'en_IN'}) {
  return DateFormat.yMMMd(locale).format(date);
}

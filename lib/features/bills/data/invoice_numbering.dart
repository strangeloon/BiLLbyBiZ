String generateNextInvoiceNumber(
  DateTime billDate,
  Iterable<String> existingBillNumbers,
) {
  final startYear = billDate.month >= 4 ? billDate.year : billDate.year - 1;
  final endYear = startYear + 1;
  final financialYear =
      '${(startYear % 100).toString().padLeft(2, '0')}-'
      '${(endYear % 100).toString().padLeft(2, '0')}';
  final matchingNumber = RegExp('^([0-9]+)/${RegExp.escape(financialYear)}\$');
  var highestSequence = 0;
  for (final billNumber in existingBillNumbers) {
    final match = matchingNumber.firstMatch(billNumber.trim());
    final sequence = match == null ? null : int.tryParse(match.group(1)!);
    if (sequence != null && sequence > highestSequence) {
      highestSequence = sequence;
    }
  }
  return '${(highestSequence + 1).toString().padLeft(3, '0')}/$financialYear';
}

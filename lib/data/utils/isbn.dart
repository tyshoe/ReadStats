/// Checks on scanned barcodes.
abstract final class Isbn {
  /// The ISBN-13 a book's barcode carries, or null when [code] isn't one:
  /// thirteen digits starting 978 or 979 with a valid check digit. 979-0 is
  /// left out — that range is sheet music (ISMN), not books.
  ///
  /// A book's barcode is always the 13-digit form, even on a book printed
  /// with only an ISBN-10, so price stickers, shop labels and other products
  /// (any other EAN) are what this turns away.
  static String? fromBarcode(String code) {
    final digits = code.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^97[89]\d{10}$').hasMatch(digits)) return null;
    if (digits.startsWith('9790')) return null;
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += (digits.codeUnitAt(i) - 48) * (i.isEven ? 1 : 3);
    }
    final check = (10 - sum % 10) % 10;
    return check == digits.codeUnitAt(12) - 48 ? digits : null;
  }
}

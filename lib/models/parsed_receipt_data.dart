/// Распознанные из текста чека данные.
class ParsedReceiptData {
  /// Дата совершения покупки
  final DateTime? purchaseDate;

  /// Распознанное название магазина или бренда
  final String? shopName;

  /// Общая сумма чека (если удалось определить)
  final String? totalAmount;

  /// Распознанный срок гарантии в месяцах
  final int? warrantyMonths;

  /// Главное предложенное название товара
  final String? productName;

  /// Список всех кандидатов на названия товаров из чека
  final List<String> productCandidates;

  const ParsedReceiptData({
    this.purchaseDate,
    this.shopName,
    this.totalAmount,
    this.warrantyMonths,
    this.productName,
    this.productCandidates = const [],
  });

  /// Флаг наличия хотя бы одного распознанного поля
  bool get hasData =>
      purchaseDate != null ||
      shopName != null ||
      totalAmount != null ||
      warrantyMonths != null ||
      productName != null ||
      productCandidates.isNotEmpty;

  @override
  String toString() {
    return 'ParsedReceiptData(product: "$productName", shop: "$shopName", date: $purchaseDate, warranty: $warrantyMonths мес., total: "$totalAmount", candidates: $productCandidates)';
  }
}

import 'dart:convert';

class MaterialProduct {
  MaterialProduct({
    required this.name,
    this.quantity = 1,
    this.price = 0.0,
  });

  String name;
  int quantity;
  double price; // unit price

  double get subtotal => quantity * price;

  Map<String, dynamic> toMap() => {
    'name': name,
    'quantity': quantity,
    'price': price,
  };

  factory MaterialProduct.fromMap(Map<String, dynamic> map) => MaterialProduct(
    name: map['name']?.toString() ?? '',
    quantity: (map['quantity'] as num?)?.toInt() ?? 1,
    price: (map['price'] as num?)?.toDouble() ?? 0.0,
  );
}

class MaterialItem {
  MaterialItem({
    required this.name,
    int? quantity,
    double? price,
    double? totalSpend,
    String? id,
    DateTime? datePurchased,
    this.supplier = '',
    this.receiptPath,
    this.notes = '',
    List<MaterialProduct>? items,
    List<String>? relatedServices,
    this.voidedAt,
    this.voidReason = '',
  })  : id = id ?? 'mat_${DateTime.now().millisecondsSinceEpoch}',
        datePurchased = datePurchased ?? DateTime.now(),
        items = items ?? [],
        relatedServices = relatedServices ?? [],
        quantity = quantity ??
            (items != null && items.isNotEmpty
                ? items.fold<int>(0, (s, i) => s + i.quantity)
                : 1),
        price = price ?? 0.0,
        totalSpend = totalSpend ??
            (items != null && items.isNotEmpty
                ? items.fold<double>(0.0, (s, i) => s + i.subtotal)
                : (price ?? 0.0) * (quantity ?? 1));

  final String id;
  String name;
  int quantity;
  double price; // unit cost / price
  double totalSpend; // Overall spend on this receipt
  DateTime datePurchased;
  String supplier;
  String? receiptPath;
  String notes;
  List<MaterialProduct> items;
  List<String> relatedServices;
  DateTime? voidedAt;
  String voidReason;

  bool get isVoided => voidedAt != null;

  double get totalExpense => totalSpend > 0 ? totalSpend : (quantity * price);

  Map<String, dynamic> toMap() {
    final payload = {
      'user_notes': notes,
      'total_spend': totalSpend,
      'services': relatedServices,
      'items': items.map((i) => i.toMap()).toList(),
    };

    return {
      'id': id,
      'name': name,
      'quantity': quantity,
      'price': price,
      'date_purchased': datePurchased.toIso8601String(),
      'supplier': supplier,
      'receipt_path': receiptPath,
      'voided_at': voidedAt?.toIso8601String(),
      'void_reason': voidReason,
      'notes': jsonEncode(payload),
    };
  }

  factory MaterialItem.fromMap(Map<String, dynamic> map) {
    final rawNotes = map['notes']?.toString() ?? '';
    String parsedNotes = rawNotes;
    double? parsedTotalSpend;
    List<String> parsedServices = [];
    List<MaterialProduct> parsedItems = [];

    if (rawNotes.startsWith('{') && rawNotes.endsWith('}')) {
      try {
        final decoded = jsonDecode(rawNotes);
        if (decoded is Map<String, dynamic>) {
          parsedNotes = decoded['user_notes']?.toString() ?? '';
          parsedTotalSpend = (decoded['total_spend'] as num?)?.toDouble();
          if (decoded['services'] is List) {
            parsedServices = (decoded['services'] as List)
                .map((e) => e.toString())
                .toList();
          }
          if (decoded['items'] is List) {
            parsedItems = (decoded['items'] as List)
                .map((e) =>
                    MaterialProduct.fromMap(Map<String, dynamic>.from(e)))
                .toList();
          }
        }
      } catch (_) {}
    }

    final q = (map['quantity'] as num?)?.toInt() ?? 1;
    final p = (map['price'] as num?)?.toDouble() ?? 0.0;

    return MaterialItem(
      id: map['id']?.toString(),
      name: map['name'] ?? '',
      quantity: q,
      price: p,
      totalSpend: parsedTotalSpend ?? (q * p),
      datePurchased: map['date_purchased'] != null
          ? (DateTime.tryParse(map['date_purchased']) ?? DateTime.now())
          : DateTime.now(),
      supplier: map['supplier'] ?? '',
      receiptPath: map['receipt_path'] ?? map['receiptPath'],
      notes: parsedNotes,
      items: parsedItems,
      relatedServices: parsedServices,
      voidedAt: map['voided_at'] != null
          ? DateTime.tryParse(map['voided_at'].toString())
          : null,
      voidReason: map['void_reason']?.toString() ?? '',
    );
  }
}

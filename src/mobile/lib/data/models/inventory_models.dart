enum InventoryStatus {
  planned,
  ordered,
  received,
  used;

  static InventoryStatus fromApi(String value) {
    return InventoryStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => InventoryStatus.planned,
    );
  }
}

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.teamId,
    required this.name,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.purchaseDate,
    required this.status,
    required this.supplier,
    required this.expectedUnitCost,
    required this.actualUnitCost,
    required this.productUrl,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String teamId;
  final String name;
  final String? description;
  final String quantity;
  final String? unit;
  final String? purchaseDate;
  final InventoryStatus status;
  final String? supplier;
  final String? expectedUnitCost;
  final String? actualUnitCost;
  final String? productUrl;
  final String createdBy;
  final String updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    return InventoryItem(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      quantity: json['quantity'].toString(),
      unit: json['unit'] as String?,
      purchaseDate: json['purchase_date'] as String?,
      status: InventoryStatus.fromApi(json['status'] as String),
      supplier: json['supplier'] as String?,
      expectedUnitCost: json['expected_unit_cost']?.toString(),
      actualUnitCost: json['actual_unit_cost']?.toString(),
      productUrl: json['product_url'] as String?,
      createdBy: json['created_by'] as String,
      updatedBy: json['updated_by'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}

class InventoryAttachment {
  const InventoryAttachment({
    required this.id,
    required this.inventoryItemId,
    required this.uploaderId,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.mediaType,
    required this.createdAt,
  });

  final String id;
  final String inventoryItemId;
  final String uploaderId;
  final String originalFilename;
  final int fileSizeBytes;
  final String mediaType;
  final DateTime createdAt;

  factory InventoryAttachment.fromJson(Map<String, dynamic> json) {
    return InventoryAttachment(
      id: json['id'] as String,
      inventoryItemId: json['inventory_item_id'] as String,
      uploaderId: json['uploader_id'] as String,
      originalFilename: json['original_filename'] as String,
      fileSizeBytes: (json['file_size_bytes'] as num).toInt(),
      mediaType: json['media_type'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    );
  }
}

class InventoryStatusCostSummary {
  const InventoryStatusCostSummary({
    required this.status,
    required this.itemCount,
    required this.expectedTotalCost,
    required this.actualTotalCost,
  });

  final InventoryStatus status;
  final int itemCount;
  final String expectedTotalCost;
  final String actualTotalCost;

  factory InventoryStatusCostSummary.fromJson(Map<String, dynamic> json) {
    return InventoryStatusCostSummary(
      status: InventoryStatus.fromApi(json['status'] as String),
      itemCount: (json['item_count'] as num).toInt(),
      expectedTotalCost: json['expected_total_cost'].toString(),
      actualTotalCost: json['actual_total_cost'].toString(),
    );
  }
}

class InventoryBudgetSummary {
  const InventoryBudgetSummary({
    required this.teamId,
    required this.itemCount,
    required this.expectedTotalCost,
    required this.actualTotalCost,
    required this.byStatus,
  });

  final String teamId;
  final int itemCount;
  final String expectedTotalCost;
  final String actualTotalCost;
  final List<InventoryStatusCostSummary> byStatus;

  factory InventoryBudgetSummary.fromJson(Map<String, dynamic> json) {
    final statuses = json['by_status'] as List<dynamic>? ?? const [];
    return InventoryBudgetSummary(
      teamId: json['team_id'] as String,
      itemCount: (json['item_count'] as num).toInt(),
      expectedTotalCost: json['expected_total_cost'].toString(),
      actualTotalCost: json['actual_total_cost'].toString(),
      byStatus: statuses
          .map(
            (value) => InventoryStatusCostSummary.fromJson(
              value as Map<String, dynamic>,
            ),
          )
          .toList(growable: false),
    );
  }
}

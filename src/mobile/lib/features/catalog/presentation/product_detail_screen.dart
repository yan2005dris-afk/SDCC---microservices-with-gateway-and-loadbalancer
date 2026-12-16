import 'package:flutter/widgets.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({required this.productCode, super.key});

  final String productCode;

  @override
  Widget build(BuildContext context) {
    return FeaturePlaceholder(
      title: 'Product details',
      message: 'SKU: $productCode',
    );
  }
}

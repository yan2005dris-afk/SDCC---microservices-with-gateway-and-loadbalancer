import 'package:flutter/widgets.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({required this.orderNumber, super.key});

  final String orderNumber;

  @override
  Widget build(BuildContext context) {
    return FeaturePlaceholder(
      title: 'Order details',
      message: 'Order number: $orderNumber',
    );
  }
}

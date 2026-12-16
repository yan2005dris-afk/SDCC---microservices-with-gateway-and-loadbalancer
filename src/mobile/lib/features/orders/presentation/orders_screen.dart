import 'package:flutter/widgets.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeaturePlaceholder(
      title: 'Orders',
      message: 'Order history is a scaffold placeholder.',
    );
  }
}

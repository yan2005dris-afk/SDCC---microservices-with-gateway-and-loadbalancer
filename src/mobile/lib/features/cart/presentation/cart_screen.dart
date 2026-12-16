import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: const FeaturePlaceholder(
        title: 'Cart',
        message: 'The cart is a scaffold placeholder.',
      ),
    );
  }
}

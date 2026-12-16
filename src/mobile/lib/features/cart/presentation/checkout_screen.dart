import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: const FeaturePlaceholder(
        title: 'Checkout',
        message: 'Checkout is a scaffold placeholder.',
      ),
    );
  }
}

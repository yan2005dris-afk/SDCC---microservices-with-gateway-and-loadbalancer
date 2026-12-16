import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: const FeaturePlaceholder(
        title: 'Login',
        message: 'Sign-in is a scaffold placeholder.',
      ),
    );
  }
}

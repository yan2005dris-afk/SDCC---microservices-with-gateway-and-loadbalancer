import 'package:flutter/widgets.dart';
import 'package:sdcc_mobile/shared/widgets/feature_placeholder.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeaturePlaceholder(
      title: 'Profile',
      message: 'Profile is a scaffold placeholder.',
    );
  }
}

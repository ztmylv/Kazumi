import 'package:flutter/material.dart';
import 'package:kazumi/custom/pages/custom_shell.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/storage/custom_storage.dart'; // [CUSTOM-UI]
import 'package:kazumi/pages/menu/menu.dart';
import 'package:kazumi/services/deep_links/app_deep_links.dart';

class IndexPage extends StatefulWidget {
  const IndexPage({super.key, required this.location});

  final String location;

  @override
  State<IndexPage> createState() => _IndexPageState();
}

class _IndexPageState extends State<IndexPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // Startup and onboarding both end here; earlier pushes would be cleared.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppDeepLinks().markReady();
    });
  }

  @override
  Widget build(BuildContext context) {
    // [CUSTOM-UI] Switch live between Liquid Glass shell and original Kazumi UI
    return ListenableBuilder(
      listenable: CustomStorage.instance,
      builder: (context, _) {
        if (CustomStorage.instance.customUiEnabled) {
          return CustomShell(location: widget.location);
        }
        return Stack(
          children: [
            ScaffoldMenu(location: widget.location),
            Positioned(
              right: 16,
              bottom: 16,
              child: SafeArea(
                child: FilledButton.tonalIcon(
                  onPressed: () =>
                      CustomStorage.instance.setCustomUiEnabled(true),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('切换回 Liquid Glass UI'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

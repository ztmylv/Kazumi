import 'package:flutter/widgets.dart'; // [CUSTOM-UI]
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/custom/pages/custom_search_page.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/storage/custom_storage.dart'; // [CUSTOM-UI]
import 'package:kazumi/pages/search/image_search_page.dart';
import 'package:kazumi/pages/search/search_controller.dart';
import 'package:kazumi/pages/search/search_page.dart';
import 'package:kazumi/utils/search_parser.dart';

void _provideSearchController(Scoped scoped) {
  scoped.add<SearchPageController>(SearchPageController.new);
}

final searchModule = createModule(
  path: '/search',
  register: (c) {
    c
      ..route(
        '/',
        provide: _provideSearchController,
        child: (context, state) {
          final controller = context.read<SearchPageController>();
          final initialQuery = state.uri.queryParameters['query'] ?? '';
          // [CUSTOM-UI] Switch live between CustomSearchPage and original SearchPage
          return ListenableBuilder(
            listenable: CustomStorage.instance,
            builder: (context, _) => CustomStorage.instance.customUiEnabled
                ? CustomSearchPage(
                    controller: controller,
                    initialQuery: initialQuery,
                  )
                : SearchPage(
                    controller: controller,
                    initialQuery: initialQuery,
                  ),
          );
        },
      )
      ..route(
        '/image',
        provide: _provideSearchController,
        child: (context, state) => ImageSearchPage(
          controller: context.read<SearchPageController>(),
        ),
      )
      ..route(
        '/:tag',
        provide: _provideSearchController,
        child: (context, state) {
          final controller = context.read<SearchPageController>();
          final initialQuery = SearchParser.fromFilterState(SearchFilterState(
              tags: [Uri.decodeComponent(state['tag'] ?? '')]));
          // [CUSTOM-UI] Switch live between CustomSearchPage and original SearchPage
          return ListenableBuilder(
            listenable: CustomStorage.instance,
            builder: (context, _) => CustomStorage.instance.customUiEnabled
                ? CustomSearchPage(
                    controller: controller,
                    initialQuery: initialQuery,
                  )
                : SearchPage(
                    controller: controller,
                    initialQuery: initialQuery,
                  ),
          );
        },
      );
  },
);

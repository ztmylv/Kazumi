import 'package:flutter/widgets.dart'; // [CUSTOM-UI]
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/custom/pages/custom_info_page.dart'; // [CUSTOM-UI]
import 'package:kazumi/custom/storage/custom_storage.dart'; // [CUSTOM-UI]
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/pages/info/info_controller.dart';
import 'package:kazumi/pages/info/info_page.dart';
import 'package:kazumi/pages/route_error_page.dart';
import 'package:kazumi/plugins/plugins_controller.dart';

final infoModule = createModule(
  path: '/info',
  register: (c) {
    c.route(
      '/',
      provide: (s) => s.add<InfoController>(InfoController.new),
      child: (context, state) {
        final bangumiItem = state.arguments;
        if (bangumiItem is! BangumiItem) {
          return const RouteErrorPage(message: '番组详情参数无效，请返回后重新打开。');
        }
        final infoController = context.read<InfoController>();
        final pluginsController = inject<PluginsController>();
        // [CUSTOM-UI] Switch live between CustomInfoPage and original InfoPage
        return ListenableBuilder(
          listenable: CustomStorage.instance,
          builder: (context, _) {
            if (CustomStorage.instance.customUiEnabled) {
              return CustomInfoPage(
                inputBangumiItem: bangumiItem,
                infoController: infoController,
                pluginsController: pluginsController,
              );
            }
            return InfoPage(
              inputBangumiItem: bangumiItem,
              infoController: infoController,
              pluginsController: pluginsController,
            );
          },
        );
      },
    );
  },
);

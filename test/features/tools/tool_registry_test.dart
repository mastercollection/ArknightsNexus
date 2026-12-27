import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/dps/dps_tool.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/gacha/gacha_tool.dart';
import 'package:arknight_nexus/features/gacha_planner/gacha_planner_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/recruit/recruit_tool.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/sim/sim_tool.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_messages.g.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/tool_test_support.dart';

const _locales = ['kr', 'cn', 'jp', 'tw', 'en'];

/// Whether [key] has a string of its own in [locale] (no English fallback).
bool _resolves(String locale, String key) {
  if (nexusMessages[locale]?.containsKey(key) ?? false) {
    return true;
  }
  return nexusExtraMessages.any(
    (extra) => extra[locale]?.containsKey(key) ?? false,
  );
}

Page<void> _page(
  GoRouterState state,
  Widget child, {
  Object? transition,
}) =>
    MaterialPage<void>(child: child);

// Invariants of the real list only: which tools exist and which are available
// changes with every wave, so nothing here names a tool as registered.
void main() {
  group('nexusTools', () {
    test('ids are unique and usable as key prefixes', () {
      final ids = [for (final tool in nexusTools) tool.id];
      expect(ids.toSet(), hasLength(ids.length));
      for (final id in ids) {
        expect(id, matches(RegExp(r'^[a-z][a-z0-9_]*$')));
      }
    });

    test('slugs are unique and usable as path segments', () {
      final slugs = [for (final tool in nexusTools) tool.slug];
      expect(slugs.toSet(), hasLength(slugs.length));
      for (final slug in slugs) {
        expect(slug, matches(RegExp(r'^[a-z][a-z0-9-]*$')));
      }
    });

    test('titles and summaries have a string in all five locales', () {
      final missing = [
        for (final tool in nexusTools)
          for (final key in [tool.titleKey, tool.summaryKey])
            for (final locale in _locales)
              if (!_resolves(locale, key)) '$locale: $key',
      ];
      expect(missing, isEmpty);
    });

    test('group titles have a string in all five locales', () {
      final missing = [
        for (final group in NexusToolGroup.values)
          for (final locale in _locales)
            if (!_resolves(locale, 'tools.group.${group.name}'))
              '$locale: ${group.name}',
      ];
      expect(missing, isEmpty);
    });

    test('a tool starts at its path and stays under it', () {
      for (final tool in nexusTools) {
        final routes = tool.routes(_page);
        expect(routes, isNotEmpty, reason: tool.id);
        final paths = [
          for (final route in routes)
            if (route is GoRoute) route.path,
        ];
        expect(paths.first, tool.path, reason: tool.id);
        for (final path in paths.skip(1)) {
          expect(path, startsWith('${tool.path}/'), reason: tool.id);
        }
      }
    });
  });

  group('link functions', () {
    test('lead under their tool', () {
      expect(
        enemyPath('enemy_1007_slime'),
        '${enemiesTool.path}/enemy_1007_slime',
      );
      expect(eventPath('act12side'), '${eventsTool.path}/act12side');
      expect(
        recruitLookupPath('char_002_amiya'),
        '${recruitTool.path}?operator=char_002_amiya',
      );
      expect(farmItemPath('30012'), '${farmTool.path}?item=30012');
      expect(skinsOperatorPath('x_1'), '${skinsTool.path}?operator=x_1');
      expect(dpsOperatorPath('x_1'), '${dpsTool.path}?operator=x_1');
      expect(gachaPoolPath('x_1'), '${gachaTool.path}?pool=x_1');
      expect(modulesStagePath('x_1'), '${modulesTool.path}?stage=x_1');
      expect(modulesOperatorPath('x_1'), '${modulesTool.path}?operator=x_1');
      expect(simPath('x_1'), '${simTool.path}/x_1');
      expect(roguePath('x_1'), '${rogueTool.path}/x_1');
      expect(sssTowerPath('x_1'), '${sssTool.path}/x_1');
      expect(
        gachaPlannerPoolPath('x_1'),
        '${gachaPlannerTool.path}?pool=x_1',
      );
      expect(storySetPath('x_1'), '${storiesTool.path}/x_1');
      expect(storyEpisodePath('x_1', 'y-2'), '${storiesTool.path}/x_1/y-2');
      expect(galleryGroupPath('x_1'), '${galleryTool.path}/x_1');
      expect(crisisStagePath('x_1'), '${crisisTool.path}/x_1');
      expect(raSeasonPath('x_1'), '${raTool.path}/x_1');
      expect(autochessSeasonPath('x_1'), '${autochessTool.path}/x_1');
      expect(
        autochessSeasonPath('x_1', page: 'items'),
        '${autochessTool.path}/x_1/items',
      );
      expect(
        autochessPiecePath('x_1', 'y_2'),
        '${autochessTool.path}/x_1/operators?piece=y_2',
      );
      expect(autochessDeckPath('x_1'), '${autochessTool.path}/x_1/deck');
      expect(
        autochessDeckPath('x_1', code: 'y'),
        '${autochessTool.path}/x_1/deck?code=y',
      );
      expect(medalPath('x_1'), '${medalsTool.path}?medal=x_1');
      expect(medalGroupPath('x_1'), '${medalsTool.path}?set=x_1');
    });

    test('encode ids so they stay one segment or one value', () {
      const id = 'a/b?c&d=e#f g';

      for (final (path, tool) in [
        (enemyPath(id), enemiesTool),
        (eventPath(id), eventsTool),
        (simPath(id), simTool),
        (roguePath(id), rogueTool),
        (sssTowerPath(id), sssTool),
        (storySetPath(id), storiesTool),
        (galleryGroupPath(id), galleryTool),
        (crisisStagePath(id), crisisTool),
        (raSeasonPath(id), raTool),
        (autochessSeasonPath(id), autochessTool),
      ]) {
        final uri = Uri.parse(path);
        expect(uri.pathSegments, ['tools', tool.slug, id]);
        expect(uri.hasQuery, isFalse);
        expect(uri.hasFragment, isFalse);
      }
      for (final (path, tool, name) in [
        (recruitLookupPath(id), recruitTool, 'operator'),
        (farmItemPath(id), farmTool, 'item'),
        (skinsOperatorPath(id), skinsTool, 'operator'),
        (dpsOperatorPath(id), dpsTool, 'operator'),
        (gachaPoolPath(id), gachaTool, 'pool'),
        (modulesStagePath(id), modulesTool, 'stage'),
        (modulesOperatorPath(id), modulesTool, 'operator'),
        (gachaPlannerPoolPath(id), gachaPlannerTool, 'pool'),
        (medalPath(id), medalsTool, 'medal'),
        (medalGroupPath(id), medalsTool, 'set'),
      ]) {
        final uri = Uri.parse(path);
        expect(uri.path, tool.path);
        expect(uri.queryParameters, {name: id});
        expect(uri.hasFragment, isFalse);
      }
      expect(
        Uri.parse(storyEpisodePath(id, id)).pathSegments,
        ['tools', storiesTool.slug, id, id],
      );
      final piece = Uri.parse(autochessPiecePath(id, id));
      expect(
        piece.pathSegments,
        ['tools', autochessTool.slug, id, 'operators'],
      );
      expect(piece.queryParameters, {'piece': id});
      // A share code can have any mark.
      expect(
        Uri.parse(autochessDeckPath(id, code: 'a+/=&')).queryParameters,
        {'code': 'a+/=&'},
      );
    });

    test('an episode is named by the last segment of its script', () {
      expect(
        storyEpisodeIdOf('obt/main/level_main_14-20_beg'),
        'level_main_14-20_beg',
      );
      expect(storyEpisodeIdOf('level_x'), 'level_x');
    });
  });

  group('NexusTool', () {
    test('derives its path and string keys', () {
      final tool = fakeTool('base_skills');

      expect(tool.path, '/tools/base_skills');
      expect(tool.titleKey, 'base_skills.tool.title');
      expect(tool.summaryKey, 'base_skills.tool.summary');
    });

    test('is hidden until its owner turns it on', () {
      const tool = NexusTool(
        id: 'x',
        slug: 'x',
        group: NexusToolGroup.planners,
        icon: Icons.build_outlined,
        routes: _noRoutes,
      );

      expect(tool.available, isFalse);
      expect(tool.order, 0);
    });
  });

  group('providers', () {
    test('nexusToolsProvider is the registered list', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(nexusToolsProvider), same(nexusTools));
      expect(
        container.read(toolsHubEnabledProvider),
        nexusTools.any((tool) => tool.available),
      );
    });

    test('the hub is on once any tool is available', () {
      bool hub(List<NexusTool> tools) {
        final container = ProviderContainer(
          overrides: [nexusToolsProvider.overrideWithValue(tools)],
        );
        addTearDown(container.dispose);
        return container.read(toolsHubEnabledProvider);
      }

      expect(hub(const []), isFalse);
      expect(hub([fakeTool('x', available: false)]), isFalse);
      expect(hub([fakeTool('x', available: false), fakeTool('y')]), isTrue);
    });
  });
}

List<RouteBase> _noRoutes(NexusPageBuilder page) => const [];

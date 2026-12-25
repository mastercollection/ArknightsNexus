import 'extra/account.dart';
import 'extra/common.dart';
import 'extra/enemies.dart';
import 'extra/events.dart';
import 'extra/farm.dart';
import 'extra/home.dart';
import 'extra/items.dart';
import 'extra/kit.dart';
import 'extra/levels.dart';
import 'extra/operators.dart';
import 'extra/operators_detail.dart';
import 'extra/operators_list.dart';
import 'extra/plan.dart';
import 'extra/recruit.dart';
import 'extra/settings.dart';
import 'extra/shell.dart';
import 'extra/stages.dart';
import 'extra/tools.dart';

/// Strings added by the redesign, per area, consulted after the generated
/// `nexusMessages` (so the original copy always wins for shared keys).
const List<Map<String, Map<String, String>>> nexusExtraMessages = [
  commonExtraMessages,
  shellExtraMessages,
  homeExtraMessages,
  operatorsExtraMessages,
  itemsExtraMessages,
  planExtraMessages,
  settingsExtraMessages,
  accountExtraMessages,
  stagesExtraMessages,
  kitExtraMessages,
  levelsExtraMessages,
  toolsExtraMessages,
  enemiesExtraMessages,
  eventsExtraMessages,
  recruitExtraMessages,
  farmExtraMessages,
  operatorsListExtraMessages,
  operatorsDetailExtraMessages,
];

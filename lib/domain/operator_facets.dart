/// What the operator list filters and sorts by, beyond the names an
/// [OperatorSummary] already carries. Ids and enum values are the game's
/// own (raw), so they match across regions; their names are in
/// `RegionReference`.
class OperatorFacets {
  const OperatorFacets({
    this.position = '',
    this.subProfessionId = '',
    this.nationId,
    this.groupId,
    this.teamId,
    this.damageKind = '',
    this.moduleTypes = const [],
    this.hasSpecialModule = false,
    this.maxHp = 0,
    this.maxAtk = 0,
    this.maxDef = 0,
    this.maxCost = 0,
    this.obtainApproach = '',
    this.recruitable = false,
    this.kernel = false,
    this.limited = false,
    this.isSummoner = false,
    this.hasAmmoSkill = false,
  });

  /// `MELEE`, `RANGED` or `ALL`.
  final String position;

  /// Such as `corecaster`; its name is in `RegionReference.subProfessions`.
  final String subProfessionId;

  /// Ids of `RegionReference.powers`.
  final String? nationId;
  final String? groupId;
  final String? teamId;

  /// What the branch deals: `PHYSICAL`, `MAGICAL`, `HEAL` or `NONE`; empty
  /// when the data does not say.
  final String damageKind;

  /// The module types the operator has (`X`, `Y`, `A`, `D`, ...), sorted.
  final List<String> moduleTypes;

  /// Whether one of its modules is a special one (the Integrated Strategies
  /// badges).
  final bool hasSpecialModule;

  /// Stats at the last level of the last elite phase, without trust,
  /// potential or module.
  final int maxHp;
  final int maxAtk;
  final int maxDef;
  final int maxCost;

  /// How the game says the operator is obtained, in the region's language.
  final String obtainApproach;

  /// Whether public recruitment offers the operator (`RecruitData.pool`).
  final bool recruitable;

  /// Whether the operator is in the kernel (classic) headhunting pool.
  final bool kernel;

  /// Whether the handbook marks the operator as limited.
  final bool limited;

  /// Whether the game lists summons for the operator.
  final bool isSummoner;

  /// Whether some skill counts ammunition instead of time.
  final bool hasAmmoSkill;

  factory OperatorFacets.fromJson(Object? json) {
    if (json is! Map) {
      return const OperatorFacets();
    }
    return OperatorFacets(
      position: _string(json['position']),
      subProfessionId: _string(json['subProfessionId']),
      nationId: _optString(json['nationId']),
      groupId: _optString(json['groupId']),
      teamId: _optString(json['teamId']),
      damageKind: _string(json['damageKind']),
      moduleTypes: _strings(json['moduleTypes']),
      hasSpecialModule: json['hasSpecialModule'] == true,
      maxHp: _int(json['maxHp']),
      maxAtk: _int(json['maxAtk']),
      maxDef: _int(json['maxDef']),
      maxCost: _int(json['maxCost']),
      obtainApproach: _string(json['obtainApproach']),
      recruitable: json['recruitable'] == true,
      kernel: json['kernel'] == true,
      limited: json['limited'] == true,
      isSummoner: json['isSummoner'] == true,
      hasAmmoSkill: json['hasAmmoSkill'] == true,
    );
  }

  /// Only the fields that differ from their defaults.
  Map<String, Object?> toJson() {
    return {
      if (position.isNotEmpty) 'position': position,
      if (subProfessionId.isNotEmpty) 'subProfessionId': subProfessionId,
      if (nationId != null) 'nationId': nationId,
      if (groupId != null) 'groupId': groupId,
      if (teamId != null) 'teamId': teamId,
      if (damageKind.isNotEmpty) 'damageKind': damageKind,
      if (moduleTypes.isNotEmpty) 'moduleTypes': moduleTypes,
      if (hasSpecialModule) 'hasSpecialModule': hasSpecialModule,
      if (maxHp != 0) 'maxHp': maxHp,
      if (maxAtk != 0) 'maxAtk': maxAtk,
      if (maxDef != 0) 'maxDef': maxDef,
      if (maxCost != 0) 'maxCost': maxCost,
      if (obtainApproach.isNotEmpty) 'obtainApproach': obtainApproach,
      if (recruitable) 'recruitable': recruitable,
      if (kernel) 'kernel': kernel,
      if (limited) 'limited': limited,
      if (isSummoner) 'isSummoner': isSummoner,
      if (hasAmmoSkill) 'hasAmmoSkill': hasAmmoSkill,
    };
  }

  /// These facets with [recruitable] replaced.
  OperatorFacets withRecruitable(bool value) {
    if (value == recruitable) {
      return this;
    }
    return OperatorFacets(
      position: position,
      subProfessionId: subProfessionId,
      nationId: nationId,
      groupId: groupId,
      teamId: teamId,
      damageKind: damageKind,
      moduleTypes: moduleTypes,
      hasSpecialModule: hasSpecialModule,
      maxHp: maxHp,
      maxAtk: maxAtk,
      maxDef: maxDef,
      maxCost: maxCost,
      obtainApproach: obtainApproach,
      recruitable: value,
      kernel: kernel,
      limited: limited,
      isSummoner: isSummoner,
      hasAmmoSkill: hasAmmoSkill,
    );
  }
}

String _string(Object? value) => value is String ? value : '';

String? _optString(Object? value) => value is String ? value : null;

int _int(Object? value) => value is num ? value.toInt() : 0;

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

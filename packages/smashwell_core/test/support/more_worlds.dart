import 'package:smashwell_core/smashwell_core.dart';

import 'balance_file.dart';

/// Mixes for made-up worlds from 13 on. All types that can be in one are.
const madeUpMixes = [
  ['gapPane', 'rotatingPane'],
  ['door', 'rods'],
  ['thickPane', 'irisPane'],
  ['frostedPane', 'linkedPanes'],
  ['windZone', 'gapPane', 'rods'],
  ['door', 'frostedPane'],
  ['rotatingPane', 'irisPane', 'linkedPanes'],
  ['thickPane', 'door', 'windZone'],
  ['rods', 'frostedPane', 'irisPane'],
  ['linkedPanes', 'windZone'],
  ['door', 'rotatingPane', 'gapPane'],
  ['frostedPane', 'windZone', 'door'],
];

/// The balance file with 24 worlds. The numbers of 13 to 24 are made up.
Map<String, dynamic> moreWorldsJson() {
  final json = balanceJson();
  final levels = json['levels'] as Map<String, dynamic>;
  final budgets = levels['budgets'] as List;
  final depths = json['worldRoomDepths'] as List;
  budgets.length = depths.length = 12;
  levels['featuredMixes'] = [
    for (final (i, types) in madeUpMixes.indexed)
      {'world': 13 + i, 'types': types},
  ];
  for (var i = 0; i < madeUpMixes.length; i++) {
    // Up to 11.8 m/s.
    depths.add(288 + i * 6);
    budgets.add({
      'panes': 20 + i ~/ 4,
      'thick': 7,
      'amber': 3,
      'jade': 4 + i ~/ 6,
      'star': 2,
    });
  }
  return json;
}

Balance moreWorlds() => Balance.fromJson(moreWorldsJson());

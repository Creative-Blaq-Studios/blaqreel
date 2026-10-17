/// Every look a narrated reel can wear, by id: the builders beside the
/// catalogue's entries.
library;

import '../packs/brand.dart';
import 'bleed.dart';
import 'blocks.dart';
import 'clean.dart';
import 'data.dart';
import 'drawn.dart';
import 'glass.dart';
import 'glow.dart';
import 'hero.dart';
import 'kinetic.dart';
import 'look.dart';
import 'macro.dart';
import 'neon.dart';
import 'orbit.dart';
import 'pills.dart';
import 'saas.dart';
import 'shapes.dart';
import 'spot.dart';
import 'steps.dart';
import 'story.dart';
import 'tilt.dart';
import 'tunnel.dart';
import 'type.dart';
import 'violet.dart';
import 'wall.dart';
import 'words.dart';

/// Builds a look for a brand and a frame.
typedef LookBuilder = Look Function(Brand brand, LookContext ctx);

/// Each look's builder, by id. Every id here has an entry in
/// `lookCatalogue` and the other way round (a test checks).
const Map<String, LookBuilder> lookRegistry = {
  'clean': cleanLook,
  'glass': glassLook,
  'kinetic': kineticLook,
  'glow': glowLook,
  'story': storyLook,
  'steps': stepsLook,
  'type': typeLook,
  'bleed': bleedLook,
  'saas': saasLook,
  'violet': violetLook,
  'blocks': blocksLook,
  'wall': wallLook,
  'spot': spotLook,
  'tilt': tiltLook,
  'pills': pillsLook,
  'macro': macroLook,
  'words': wordsLook,
  'shapes': shapesLook,
  'neon': neonLook,
  'data': dataLook,
  'tunnel': tunnelLook,
  'drawn': drawnLook,
  'orbit': orbitLook,
  'hero': heroLook,
};

/// The look [id] for [brand] in [ctx]; an unknown id fails, naming the
/// known ones.
Look buildLook(String id, Brand brand, LookContext ctx) {
  final b =
      lookRegistry[id] ??
      (throw FormatException(
        'Unknown look "$id". Known looks: ${lookRegistry.keys.join(', ')}',
      ));
  return b(brand, ctx);
}

/// The look [pick] names, its borrowed slots taken from their looks. The
/// spec's own ground (in [ctx]) goes on the parts that come from
/// [reelLook]. Looks built along the way are kept in [cache], by id, so
/// picks that share a look share its parts.
Look buildPick(
  LookPick pick,
  Brand brand,
  LookContext ctx, {
  String? reelLook,
  Map<String, Look>? cache,
}) {
  final built = cache ?? <String, Look>{};
  Look one(String id) => built[id] ??= buildLook(
    id,
    brand,
    id == reelLook ? ctx : LookContext(format: ctx.format),
  );
  var look = one(pick.look);
  for (final e in pick.borrow.entries) {
    look = look.borrow(e.key, one(e.value));
  }
  return look;
}

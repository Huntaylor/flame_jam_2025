import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame_forge2d/flame_forge2d.dart';
import 'package:flame_jam_2025/game/forge_components/asteroids/asteroid_component.dart';
import 'package:flame_jam_2025/game/forge_components/satellite/satellite_component.dart';
import 'package:flame_jam_2025/game/satellites_game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:logging/logging.dart';

class JupiterGravityComponent extends BodyComponent<SatellitesGame>
    with ContactCallbacks {
  JupiterGravityComponent({super.priority})
      : super(
          paint: Paint()
            ..color = Colors.blue
            ..strokeWidth = 0.15
            ..style = PaintingStyle.stroke,
        );
  static final Logger _log = Logger('Jupiter Gravity Component');
  final double jupiterGravity = 24.79;
  final double jupiterMass = 254.0;

  final double limiter = 50;
  final double minDistance = 5;

  /// How aggressively asteroids get nudged toward a clean circular orbit.
  /// Higher = snaps into a ring faster; lower = looser, more natural drift.
  final double correctionStrength = 1.5;

  @override
  Future<void> onLoad() {
    debugMode = true;
    return super.onLoad();
  }

  @override
  void beginContact(Object other, Contact contact) async {
    if (other is SatelliteComponent && !other.isTooLate) {
      game.audioComponent.onEnterOrbit();
      if (other.currentHealth > 0) {
        final newSatellite = SatelliteComponent(
          key: other.key,
          originCountry: other.originCountry,
          newPosition: other.position,
          isTooLate: true,
          isBelow: other.isBelow,
          difficulty: other.difficulty,
        );
        try {
          game.world.remove(other);
        } catch (e) {
          _log.severe('Satellite did not remove', e);
        }

        //This is creating two on a rare edgecase? I've noticed it with the fastest ones
        final check = game.orbitingSatellites.firstWhere(
          (component) => component.key == newSatellite.key,
          orElse: () => SatelliteComponent(
            originCountry: other.originCountry,
            newPosition: other.position,
            isTooLate: true,
            isBelow: other.isBelow,
            difficulty: other.difficulty,
          ),
        );
        if (check.key == null) {
          game.orbitingSatellites.add(newSatellite);
          game.world.add(newSatellite);
          await Future.wait([newSatellite.loaded]);
          createGravityJoint(newSatellite.body);
        }
      } else {
        other.controllerBehavior.destroySatellite(true);
      }
    } else if (other is AsteroidComponent) {
      if (!other.isFiring) {
        other.state = AsteroidState.orbitingJupiter;
        if (!game.asteroids.contains(other)) {
          game.asteroids.add(other);
        }
      } else {
        other.isWithinOrbit = true;
      }
    }
    super.beginContact(other, contact);
  }

  @override
  void endContact(Object other, Contact contact) {
    if (other is AsteroidComponent && other.isFiring) {
      other.isWithinOrbit = false;
    }
    super.endContact(other, contact);
  }

  @override
  void update(double dt) {
    // ASTEROIDS
    if (game.asteroids.isNotEmpty) {
      for (var asteroid in game.asteroids) {
        if (asteroid.isOrbiting && !asteroid.shouldRepel) {
          applyGravity(asteroid.body, dt);
        }
      }
    }

    super.update(dt);
  }

  void createGravityJoint(Body satelliteBody) {
    final distanceJointDef = DistanceJointDef(
      bodyA: satelliteBody,
      bodyB: body,
      localAnchorA: satelliteBody.worldCenterOfMass,
      localAnchorB: game.jupiterPosition,
      length: 25,
      dampingRatio: 0.9,
      hertz: 0.7,
    );
    game.world.physicsWorld.createDistanceJoint(distanceJointDef);
  }

  @override
  Body createBody() {
    final bodyDef = BodyDef(position: Vector2.zero());

    final circle = Circle(
      center: game.jupiterPosition,
      radius: game.jupiterSize * 4,
    );

    final _body = world.createBody(bodyDef)
      ..userData = this
      ..createShape(
          circle,
          ShapeDef(
              isSensor: true,
              enableSensorEvents: true,
              enableContactEvents: true));

    return _body;
  }

  void applyGravity(Body objectBody, double dt) {
    final toJupiter = game.jupiterPosition - objectBody.worldCenterOfMass;
    final distance = max(toJupiter.length, minDistance);
    final radialDir = toJupiter.normalized();

    final gravity =
        jupiterGravity * objectBody.massData.mass * jupiterMass / (distance * distance);

    objectBody.applyForce(
      radialDir.clone()..scale(gravity),
      point: objectBody.worldCenterOfMass,
    );

    // Nudge velocity toward a stable circular orbit at the current radius,
    // instead of leaving the asteroid to whatever ellipse/decay pure
    // inverse-square gravity would produce from its entry velocity.
    final tangentDir = Vector2(-radialDir.y, radialDir.x);
    final velocity = objectBody.linearVelocity;
    final currentTangentialSpeed = velocity.dot(tangentDir);
    final currentRadialSpeed = velocity.dot(radialDir);

    final tangentSign = currentTangentialSpeed < 0 ? -1.0 : 1.0;
    final idealTangentialSpeed = sqrt(jupiterGravity * jupiterMass / distance);
    final tangentialError = idealTangentialSpeed - currentTangentialSpeed.abs();

    final correction =
        (tangentDir.clone()..scale(tangentSign * tangentialError * correctionStrength))
          ..add(radialDir.clone()..scale(-currentRadialSpeed * correctionStrength));

    objectBody.applyForce(correction, point: objectBody.worldCenterOfMass);

    //Max 50, starts to get too fast after that
    if (objectBody.linearVelocity.length > limiter) {
      objectBody.linearVelocity =
          objectBody.linearVelocity.normalized()..scale(limiter);
    }
  }
}

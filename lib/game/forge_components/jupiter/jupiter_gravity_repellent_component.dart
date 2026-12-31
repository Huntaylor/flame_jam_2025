import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame_forge2d/flame_forge2d.dart';
import 'package:flame_jam_2025/game/forge_components/asteroids/asteroid_component.dart';
import 'package:flame_jam_2025/game/satellites_game.dart';
import 'package:material_ui/material_ui.dart';

class JupiterGravityRepellentComponent extends BodyComponent<SatellitesGame>
    with ContactCallbacks {
  JupiterGravityRepellentComponent({super.priority})
      : super(
          paint: Paint()
            ..color = Colors.red
            // ..color = Colors.transparent
            ..strokeWidth = 0.5
            ..style = PaintingStyle.stroke,
        );

  List<AsteroidComponent> orbitingAsteroids = [];

  final double jupiterGravity = 24.79;
  final double jupiterMass = 254.0;

  @override
  void beginContact(Object other, Contact contact) {
    if (other is AsteroidComponent) {
      orbitingAsteroids.add(other);
      other.shouldRepel = true;
    }

    super.beginContact(other, contact);
  }

  @override
  void endContact(Object other, Contact contact) {
    if (other is AsteroidComponent) {
      if (orbitingAsteroids.isNotEmpty) {
        other.shouldRepel = false;
        final asteroidBody = orbitingAsteroids.firstWhere(
          (i) {
            return i.body == other.body;
          },

          // (i) => i.body == contact.getOtherBody(body),
        );

        orbitingAsteroids.remove(asteroidBody);
      }
    }
    super.endContact(other, contact);
  }

  @override
  void update(double dt) {
    // ASTEROIDS
    if (orbitingAsteroids.isNotEmpty) {
      for (var asteroid in orbitingAsteroids) {
        if (asteroid.isOrbiting && asteroid.shouldRepel) {
          applyRepellent(asteroid.body, dt);
        }
      }
    }
    super.update(dt);
  }

  @override
  Body createBody() {
    final bodyDef = BodyDef(position: Vector2.zero());

    final circle = Circle(
      center: game.jupiterPosition,
      radius: game.jupiterSize * 1.5,
    );

    final body = world.createBody(bodyDef)
      ..userData = this
      ..createShape(
          circle,
          ShapeDef(
              isSensor: true,
              enableSensorEvents: true,
              enableContactEvents: true));

    return body;
  }

  void applyRepellent(Body objectBody, double dt) {
    final jupiterPosition = game.jupiterPosition.clone();

    Vector2 gravityDirection = jupiterPosition
      ..sub(objectBody.worldCenterOfMass);

    final distance = objectBody.worldCenterOfMass.distanceTo(
      jupiterPosition,
    );

    final gravity = (jupiterGravity *
        (objectBody.massData.mass * jupiterMass % pow(distance, 2)));

    gravityDirection.scaleTo(gravity * dt);

    objectBody.applyForce(
      (gravityDirection / 6).inverted(),
      point: objectBody.worldCenterOfMass,
    );
  }
}

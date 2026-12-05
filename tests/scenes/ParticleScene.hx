package scenes;

import gx.display.BlendMode;
import gx.particles.ParticleBatch;
import scenes.TypicalScene.SceneWay;

/** Sparks that are added up and dust that isn't, of several pictures, between things that stand there. **/
class ParticleScene extends TypicalScene {
	final clouds:Array<ParticleBatch> = [];

	public function new(way:SceneWay) {
		super(way, 15);
		for (i in 0...4) art.add('spark$i', 8, 8, i);
		for (i in 0...4) art.add('thing$i', 24, 24, 20 + i, i == 0);
		for (i in 0...many(4)) {
			root.addChild(TypicalScene.image(art.get('thing${i % 4}'), lot.below(width - 24), lot.below(height - 24)));
			var cloud = new ParticleBatch(art.get("spark0"), 64);
			if (i % 2 == 1) for (k in 1...4) cloud.addTextureVariant(art.get('spark$k'));
			if (i % 4 < 2) cloud.blendMode = BlendMode.ADD;
			cloud.x = lot.below(width);
			cloud.y = lot.below(height);
			clouds.push(cloud);
			root.addChild(cloud);
		}
	}

	override public function step(n:Int):Void for (i => cloud in clouds) {
		var quads = cloud.quads, count = 24 + (n * 5 + i * 11) % 40;
		quads.count = count;
		for (k in 0...count) {
			// Each goes its way out from the middle and begins again
			var age = (k * 7 + n * 3) % 60, angle = k * 2.4 + i;
			quads.x[k] = Math.cos(angle) * age;
			quads.y[k] = Math.sin(angle) * age + age * age * 0.01;
			quads.rotation[k] = angle + n * 0.1;
			quads.scaleX[k] = quads.scaleY[k] = 0.5 + k % 4 * 0.5;
			quads.red[k] = 1;
			quads.green[k] = 0.5 + k % 3 * 0.25;
			quads.blue[k] = k % 2 * 0.5;
			quads.alpha[k] = 1 - age / 60;
			quads.frame[k] = i % 2 == 1 ? k % 4 : 0;
		}
		cloud.setParticlesChanged();
	}
}

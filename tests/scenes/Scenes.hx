package scenes;

import scenes.TypicalScene.SceneWay;

/** Every scene there is, by name. **/
class Scenes {
	public static final ALL:Array<{name:String, make:SceneWay->TypicalScene}> = [
		{name: "ground", make: way -> new GroundScene(way)}, {name: "crowd", make: way -> new CrowdScene(way)}, {name: "lights", make: way -> new LightScene(way)},
		{name: "interface", make: way -> new InterfaceScene(way)}, {name: "particles", make: way -> new ParticleScene(way)}, {name: "walk", make: way -> new WalkScene(way)}
	];
}

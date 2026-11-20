package gx.particles._internal;

@:dox(hide)
class Particle
{
	public var alpha:Float;
	public var color:Int;
	/** The colour it turns to by the end of its life (its `color` when it doesn't change). */
	public var endColor:Int;
	public var life:Float;
	public var maxLife:Float;
	public var rotation:Float;
	public var scale:Float;
	public var scaleVelocity:Float;
	public var spin:Float;
	public var textureIndex:Int;
	public var vx:Float;
	public var vy:Float;
	public var x:Float;
	public var y:Float;

	public function new(x:Float = 0.0, y:Float = 0.0, vx:Float = 0.0, vy:Float = 0.0, life:Float = 0.0, scale:Float = 0.0, scaleVelocity:Float = 0.0,
			rotation:Float = 0.0, spin:Float = 0.0, color:Int = 0xFFFFFF, alpha:Float = 1.0, textureIndex:Int = 0)
	{
		setTo(x, y, vx, vy, life, scale, scaleVelocity, rotation, spin, color, color, alpha, textureIndex);
	}

	public inline function setTo(x:Float, y:Float, vx:Float, vy:Float, life:Float, scale:Float, scaleVelocity:Float, rotation:Float, spin:Float, color:Int,
			endColor:Int, alpha:Float, textureIndex:Int = 0):Void
	{
		this.x = x;
		this.y = y;
		this.vx = vx;
		this.vy = vy;
		this.life = life;
		this.maxLife = life;
		this.scale = scale;
		this.scaleVelocity = scaleVelocity;
		this.rotation = rotation;
		this.spin = spin;
		this.color = color;
		this.endColor = endColor;
		this.alpha = alpha;
		this.textureIndex = textureIndex;
	}
}

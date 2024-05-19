package gx.rendering._internal;

@:dox(hide)
class Projection3DLocal
{
	public var m00:Float = 0.0;
	public var m01:Float = 0.0;
	public var m02:Float = 0.0;
	public var m03:Float = 0.0;
	public var m10:Float = 0.0;
	public var m11:Float = 0.0;
	public var m12:Float = 0.0;
	public var m13:Float = 0.0;
	public var m20:Float = 0.0;
	public var m21:Float = 0.0;
	public var m22:Float = 0.0;
	public var m23:Float = 0.0;

	public function new() {}

	public function setTo(m00:Float, m01:Float, m02:Float, m03:Float, m10:Float, m11:Float, m12:Float, m13:Float, m20:Float, m21:Float, m22:Float,
			m23:Float):Projection3DLocal
	{
		this.m00 = m00;
		this.m01 = m01;
		this.m02 = m02;
		this.m03 = m03;
		this.m10 = m10;
		this.m11 = m11;
		this.m12 = m12;
		this.m13 = m13;
		this.m20 = m20;
		this.m21 = m21;
		this.m22 = m22;
		this.m23 = m23;
		return this;
	}
}

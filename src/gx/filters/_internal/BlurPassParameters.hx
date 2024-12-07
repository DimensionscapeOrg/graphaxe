package gx.filters._internal;

@:dox(hide)
class BlurPassParameters
{
	public var offset1X:Float;
	public var offset1Y:Float;
	public var offset2X:Float;
	public var offset2Y:Float;
	public var weight0:Float;
	public var weight1:Float;
	public var weight2:Float;

	public function new()
	{
		offset1X = 0.0;
		offset1Y = 0.0;
		offset2X = 0.0;
		offset2Y = 0.0;
		weight0 = 0.0;
		weight1 = 0.0;
		weight2 = 0.0;
	}

	public inline function setTo(offset1X:Float, offset1Y:Float, offset2X:Float, offset2Y:Float, weight0:Float, weight1:Float, weight2:Float):BlurPassParameters
	{
		this.offset1X = offset1X;
		this.offset1Y = offset1Y;
		this.offset2X = offset2X;
		this.offset2Y = offset2Y;
		this.weight0 = weight0;
		this.weight1 = weight1;
		this.weight2 = weight2;
		return this;
	}
}

package gx.particles;

import haxe.ds.Vector;

/**
 * The particles a {@link ParticleBatch} draws, as columns: one array for each thing a particle has, all indexed by the
 * particle. Whatever moves the particles writes the columns in place, so drawing them copies nothing.
 *
 * The first `count` entries are drawn, in order. A column's other entries hold whatever was last there.
 */
class ParticleQuads
{
	/** How many particles the columns hold at most. */
	public var capacity(default, null):Int;
	/** How many particles are live, from the start of each column: 0 to `capacity`. */
	public var count:Int = 0;
	/** Where each particle's middle is. */
	public var x(default, null):Vector<Float>;
	public var y(default, null):Vector<Float>;
	/** Which way each particle is turned, in radians. */
	public var rotation(default, null):Vector<Float>;
	/** Each particle's size, as a multiple of its texture's. */
	public var scaleX(default, null):Vector<Float>;
	public var scaleY(default, null):Vector<Float>;
	/** Each particle's colour, 0 to 1, not multiplied by its alpha. */
	public var red(default, null):Vector<Float>;
	public var green(default, null):Vector<Float>;
	public var blue(default, null):Vector<Float>;
	public var alpha(default, null):Vector<Float>;
	/** Which of the batch's texture variants each particle draws. */
	public var frame(default, null):Vector<Int>;

	/**
	 * Creates columns for up to `capacity` particles.
	 *
	 * @param capacity The most particles they hold.
	 */
	public function new(capacity:Int)
	{
		this.capacity = capacity > 0 ? capacity : 1;
		x = column(0.0);
		y = column(0.0);
		rotation = column(0.0);
		scaleX = column(1.0);
		scaleY = column(1.0);
		red = column(1.0);
		green = column(1.0);
		blue = column(1.0);
		alpha = column(1.0);
		frame = new Vector<Int>(this.capacity);
		for (index in 0...this.capacity) frame[index] = 0;
	}

	/** Copies one particle over another: closing the gap a dead one leaves with the last live one. */
	public inline function copy(from:Int, to:Int):Void
	{
		x[to] = x[from];
		y[to] = y[from];
		rotation[to] = rotation[from];
		scaleX[to] = scaleX[from];
		scaleY[to] = scaleY[from];
		red[to] = red[from];
		green[to] = green[from];
		blue[to] = blue[from];
		alpha[to] = alpha[from];
		frame[to] = frame[from];
	}

	private function column(value:Float):Vector<Float>
	{
		// Filled as it is made: an unfilled JavaScript array is a slower kind
		var column = new Vector<Float>(capacity);
		for (index in 0...capacity) column[index] = value;
		return column;
	}
}

package gx.display;

import gx.utils.Color;

/** A color and opacity at a position along a canvas gradient. */
typedef CanvasGradientStop =
{
	final offset:Float;
	final color:Color;
	final alpha:Float;
}

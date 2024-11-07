package gx.filters;

/**
 * Supported uniform payload shapes for fragment filters.
 */
enum abstract FilterUniformType(String) from String to String
{
	/** Single float value. */
	var FLOAT1 = "float1";
	/** Two-float vector. */
	var FLOAT2 = "float2";
	/** Four-float vector. */
	var FLOAT4 = "float4";
	/** 4x4 matrix packed as sixteen floats. */
	var MATRIX4 = "matrix4";
}

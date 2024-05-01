package gx.rendering;

/**
 * Supported uniform layouts for {@link ShaderMaterial}.
 */
enum abstract ShaderUniformType(String) from String to String
{
	/** Single float. */
	var FLOAT1 = "float1";
	/** Two-component float vector. */
	var FLOAT2 = "float2";
	/** Four-component float vector. */
	var FLOAT4 = "float4";
	/** 4x4 matrix stored as 16 floats. */
	var MATRIX4 = "matrix4";
}

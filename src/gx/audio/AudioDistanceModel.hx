package gx.audio;

/**
 * Distance attenuation models supported by the audio backend.
 */
enum abstract AudioDistanceModel(String) to String
{
	/** Disable distance attenuation. */
	var NONE = "none";
	/** Inverse attenuation without clamping. */
	var INVERSE = "inverse";
	/** Inverse attenuation with clamped falloff. */
	var INVERSE_CLAMPED = "inverseClamped";
	/** Linear attenuation without clamping. */
	var LINEAR = "linear";
	/** Linear attenuation with clamped falloff. */
	var LINEAR_CLAMPED = "linearClamped";
	/** Exponential attenuation without clamping. */
	var EXPONENT = "exponent";
	/** Exponential attenuation with clamped falloff. */
	var EXPONENT_CLAMPED = "exponentClamped";
}

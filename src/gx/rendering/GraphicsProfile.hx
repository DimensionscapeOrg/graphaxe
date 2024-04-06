package gx.rendering;

/**
 * Describes Graphaxe's resolved hardware feature contract.
 *
 * This is the public-facing profile applications should target. It reflects what Graphaxe can
 * actually assume after Graphaxe classifies the exposed GL surface family, validates key rendering
 * features, and checks important limits such as texture units. It is intentionally broader than any
 * single capability flag and intentionally narrower than raw backend identity.
 */
enum abstract GraphicsProfile(String) from String to String
{
	/** Detect the live renderer at boot and choose the best supported hardware profile automatically. */
	var AUTO = "auto";

	/**
	 * Conservative fallback profile for runtimes that could not be classified cleanly or that failed
	 * important validation very early.
	 */
	var BASELINE_CONSTRAINED = "baseline_constrained";

	/** Stable baseline programmable-pipeline contract for older or more limited GL surfaces. */
	var BASELINE = "baseline";

	/**
	 * A modern-ish GL surface was detected, but one or more important standard-tier features were
	 * rejected during validation, so Graphaxe must stay on a constrained standard path.
	 */
	var STANDARD_CONSTRAINED = "standard_constrained";

	/**
	 * Conservative modern standard contract.
	 *
	 * This is the lowest standard-tier profile Graphaxe exposes once texture arrays and the rest of
	 * the standard path validate successfully.
	 */
	var STANDARD = "standard";

	/**
	 * Stronger standard contract for GL surfaces with additional validated headroom beyond
	 * {@link STANDARD}, including a 16-slot batching cap.
	 */
	var STANDARD_EXTENDED = "standard_extended";

	/**
	 * Highest standard-tier contract Graphaxe currently exposes, intended for the strongest validated
	 * GL surfaces and hardware limits Graphaxe chooses to target publicly, including a 32-slot
	 * batching cap.
	 */
	var STANDARD_FULL = "standard_full";

	public inline function getLabel():String
	{
		return switch (this)
		{
			case BASELINE_CONSTRAINED: "Baseline Constrained";
			case BASELINE: "Baseline";
			case STANDARD_CONSTRAINED: "Standard Constrained";
			case STANDARD: "Standard";
			case STANDARD_EXTENDED: "Standard Extended";
			case STANDARD_FULL: "Standard Full";
			default: "Auto";
		}
	}

	public inline function supportsTextureArrays():Bool
	{
		return getRank() >= STANDARD.getRank();
	}

	public inline function getTextureSlotCap():Int
	{
		return switch (this)
		{
			case BASELINE_CONSTRAINED: 2;
			case BASELINE, STANDARD_CONSTRAINED: 4;
			case STANDARD: 8;
			case STANDARD_EXTENDED: 16;
			case STANDARD_FULL: 32;
			default: 4;
		}
	}

	public inline function getRank():Int
	{
		return switch (this)
		{
			case BASELINE_CONSTRAINED: 0;
			case BASELINE: 1;
			case STANDARD_CONSTRAINED: 2;
			case STANDARD: 3;
			case STANDARD_EXTENDED: 4;
			case STANDARD_FULL: 5;
			default: -1;
		}
	}

	/**
	 * Picks the strongest standard-tier profile Graphaxe can safely expose after the GL surface family
	 * has already been classified, texture arrays have been validated, and the raw fragment texture
	 * slot count has been probed.
	 *
	 * @param textureSlotCount Reported fragment texture unit count from the backend.
	 * @return The strongest matching standard-tier profile, or `STANDARD_CONSTRAINED` if none fit.
	 */
	public static inline function resolveValidatedStandardTier(textureSlotCount:Int):GraphicsProfile
	{
		if (textureSlotCount >= STANDARD_FULL.getTextureSlotCap()) return STANDARD_FULL;
		if (textureSlotCount >= STANDARD_EXTENDED.getTextureSlotCap()) return STANDARD_EXTENDED;
		if (textureSlotCount >= STANDARD.getTextureSlotCap()) return STANDARD;
		return STANDARD_CONSTRAINED;
	}

	public inline function canSatisfy(requested:GraphicsProfile):Bool
	{
		if (requested == null || requested == AUTO) return true;
		return getRank() >= requested.getRank();
	}
}

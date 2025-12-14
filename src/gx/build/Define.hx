package gx.build;

import gx.build.BuildCondition.BuildToken;

@:structInit
/**
 * Declares a Haxe define contributed by the Graphaxe build DSL.
 */
class Define
{
	/** Define name. */
	public var name:String = "";

	/** Optional define value. */
	public var value:String = null;

	/** Optional build condition controlling when the define applies. */
	public var condition:BuildCondition = null;

	/** Creates an empty define entry. */
	public function new() {}

	/**
	 * Creates a named define entry.
	 *
	 * @param name Define name.
	 * @param value Optional define value.
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function named(name:String, ?value:String, ?condition:BuildCondition):Define
	{
		var define = new Define();
		define.name = name;
		define.value = value;
		define.condition = BuildCondition.clone(condition);
		return define;
	}

	/**
	 * Alias for {@link named}.
	 *
	 * @param name Define name.
	 * @param value Optional define value.
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function custom(name:String, ?value:String, ?condition:BuildCondition):Define
	{
		return named(name, value, condition);
	}

	/**
	 * Enables the `advanced_stats` feature define.
	 *
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function advancedStats(?condition:BuildCondition):Define
	{
		return named(BuildToken.ADVANCED_STATS, null, condition);
	}

	/**
	 * Enables the `telemetry` feature define.
	 *
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function telemetry(?condition:BuildCondition):Define
	{
		return named(BuildToken.TELEMETRY, null, condition);
	}

	/**
	 * Enables the `texture_compression` feature define.
	 *
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function textureCompression(?condition:BuildCondition):Define
	{
		return named(BuildToken.TEXTURE_COMPRESSION, null, condition);
	}

	/**
	 * Enables the `multiwindow` feature define.
	 *
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function multiwindow(?condition:BuildCondition):Define
	{
		return named(BuildToken.MULTIWINDOW, null, condition);
	}

	/**
	 * Declares the `openfl` define with an explicit version value.
	 *
	 * @param version OpenFL version string.
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function openfl(version:String, ?condition:BuildCondition):Define
	{
		return named(BuildToken.OPENFL, version, condition);
	}

	/**
	 * Creates a define from a known build token.
	 *
	 * @param token Token-backed define name.
	 * @param value Optional define value.
	 * @param condition Optional build condition.
	 * @return A configured define.
	 */
	public static function token(token:BuildToken, ?value:String, ?condition:BuildCondition):Define
	{
		return named(token, value, condition);
	}
}

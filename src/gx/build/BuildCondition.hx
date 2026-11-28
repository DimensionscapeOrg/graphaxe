package gx.build;

@:structInit
/**
 * XML-style `if` and `unless` token conditions for build-time rules.
 */
class BuildCondition
{
	/** XML-style `if` tokens. All listed tokens must be active. */
	public var ifTokens:Array<BuildToken> = [];

	/** XML-style `unless` tokens. None of the listed tokens may be active. */
	public var unlessTokens:Array<BuildToken> = [];

	/** Creates an empty build condition. */
	public function new() {}

	/**
	 * Creates a condition that requires one active token.
	 *
	 * @param token Required token.
	 * @return A new build condition.
	 */
	public static function when(token:BuildToken):BuildCondition
	{
		var condition = new BuildCondition();
		condition.ifTokens.push(token);
		return condition;
	}

	/**
	 * Creates a condition that requires all listed tokens.
	 *
	 * @param tokens Required tokens.
	 * @return A new build condition.
	 */
	public static function whenAll(tokens:Array<BuildToken>):BuildCondition
	{
		var condition = new BuildCondition();
		condition.ifTokens = tokens != null ? tokens.copy() : [];
		return condition;
	}

	/**
	 * Creates a condition that excludes one active token.
	 *
	 * @param token Excluded token.
	 * @return A new build condition.
	 */
	public static function unless(token:BuildToken):BuildCondition
	{
		var condition = new BuildCondition();
		condition.unlessTokens.push(token);
		return condition;
	}

	/**
	 * Creates a condition that excludes any of the listed tokens.
	 *
	 * @param tokens Excluded tokens.
	 * @return A new build condition.
	 */
	public static function unlessAny(tokens:Array<BuildToken>):BuildCondition
	{
		var condition = new BuildCondition();
		condition.unlessTokens = tokens != null ? tokens.copy() : [];
		return condition;
	}

	/**
	 * Creates a condition with both required and excluded token lists.
	 *
	 * @param ifTokens Tokens that must be active.
	 * @param unlessTokens Tokens that must be inactive.
	 * @return A new build condition.
	 */
	public static function both(?ifTokens:Array<BuildToken>, ?unlessTokens:Array<BuildToken>):BuildCondition
	{
		var condition = new BuildCondition();
		condition.ifTokens = ifTokens != null ? ifTokens.copy() : [];
		condition.unlessTokens = unlessTokens != null ? unlessTokens.copy() : [];
		return condition;
	}

	/**
	 * Merges two build conditions.
	 *
	 * @param left Left-hand condition.
	 * @param right Right-hand condition.
	 * @return A new combined condition.
	 */
	public static function combine(left:BuildCondition, right:BuildCondition):BuildCondition
	{
		if (left == null) return clone(right);
		if (right == null) return clone(left);

		var condition = new BuildCondition();
		condition.ifTokens = normalizeTokens(left.ifTokens);
		for (token in normalizeTokens(right.ifTokens))
		{
			if (condition.ifTokens.indexOf(token) == -1) condition.ifTokens.push(token);
		}

		condition.unlessTokens = normalizeTokens(left.unlessTokens);
		for (token in normalizeTokens(right.unlessTokens))
		{
			if (condition.unlessTokens.indexOf(token) == -1) condition.unlessTokens.push(token);
		}

		return condition;
	}

	/**
	 * Copies a build condition.
	 *
	 * @param value Condition to clone.
	 * @return A cloned condition, or `null` when `value` is `null`.
	 */
	public static function clone(value:BuildCondition):BuildCondition
	{
		if (value == null) return null;
		var condition = new BuildCondition();
		condition.ifTokens = normalizeTokens(value.ifTokens);
		condition.unlessTokens = normalizeTokens(value.unlessTokens);
		return condition;
	}

	/**
	 * Tests whether a build condition is active against a token map.
	 *
	 * @param value Condition to evaluate.
	 * @param activeTokens Active token map keyed by token name.
	 * @return `true` when the condition passes.
	 */
	public static function isActive(value:BuildCondition, activeTokens:Map<String, Bool>):Bool
	{
		if (value == null) return true;

		for (token in normalizeTokens(value.ifTokens))
		{
			if (activeTokens == null || !activeTokens.exists(token)) return false;
		}

		for (token in normalizeTokens(value.unlessTokens))
		{
			if (activeTokens != null && activeTokens.exists(token)) return false;
		}

		return true;
	}

	/**
	 * Formats the `if` side of a build condition as a Lime XML attribute value.
	 *
	 * @param value Condition to format.
	 * @return A space-delimited token string, or `null` when no `if` tokens exist.
	 */
	public static function toIfAttribute(value:BuildCondition):String
	{
		return joinTokens(value != null ? value.ifTokens : null, " ");
	}

	/**
	 * Formats the `unless` side of a build condition as a Lime XML attribute value.
	 *
	 * @param value Condition to format.
	 * @return The tokens with `||` between them, or `null` when no `unless` tokens exist. Lime takes a space to mean "and",
	 * which would let the rule through until every one of them was active.
	 */
	public static function toUnlessAttribute(value:BuildCondition):String
	{
		return joinTokens(value != null ? value.unlessTokens : null, " || ");
	}

	private static function joinTokens(tokens:Array<BuildToken>, separator:String):String
	{
		var normalized = normalizeTokens(tokens);
		return normalized.length > 0 ? normalized.join(separator) : null;
	}

	private static function normalizeTokens(tokens:Array<BuildToken>):Array<BuildToken>
	{
		var results:Array<BuildToken> = [];
		if (tokens == null) return results;

		for (token in tokens)
		{
			if (token == null) continue;
			var text = Std.string(token);
			if (text.length == 0 || results.indexOf(token) != -1) continue;
			results.push(token);
		}

		return results;
	}
}

/** Well-known build tokens understood by Graphaxe's XML-style condition system. */
abstract BuildToken(String) from String to String
{
	/** Windows target token. */
	public static inline final WINDOWS:BuildToken = "windows";
	/** macOS target token. */
	public static inline final MAC:BuildToken = "mac";
	/** Linux target token. */
	public static inline final LINUX:BuildToken = "linux";
	/** HTML5 target token. */
	public static inline final HTML5:BuildToken = "html5";
	/** Generic web target token. */
	public static inline final WEB:BuildToken = "web";
	/** HashLink target token. */
	public static inline final HL:BuildToken = "hl";
	/** hxcpp target token. */
	public static inline final CPP:BuildToken = "cpp";
	/** Neko target token. */
	public static inline final NEKO:BuildToken = "neko";
	/** Flash target token. */
	public static inline final FLASH:BuildToken = "flash";
	/** AIR target token. */
	public static inline final AIR:BuildToken = "air";
	/** iOS target token. */
	public static inline final IOS:BuildToken = "ios";
	/** Android target token. */
	public static inline final ANDROID:BuildToken = "android";
	/** Debug build token. */
	public static inline final DEBUG:BuildToken = "debug";
	/** OpenFL integration token. */
	public static inline final OPENFL:BuildToken = "openfl";
	/** Multiwindow feature token. */
	public static inline final MULTIWINDOW:BuildToken = "multiwindow";
	/** Advanced stats feature token. */
	public static inline final ADVANCED_STATS:BuildToken = "advanced_stats";
	/** Advanced telemetry feature token. */
	public static inline final TELEMETRY:BuildToken = "telemetry";
	/** Packed texture compression feature token. */
	public static inline final TEXTURE_COMPRESSION:BuildToken = "texture_compression";

	/**
	 * Creates a custom build token.
	 *
	 * @param name Token name.
	 * @return A custom token value.
	 */
	public static inline function custom(name:String):BuildToken
	{
		return cast name;
	}
}

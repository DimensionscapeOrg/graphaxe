package gx.build;

@:structInit
/**
 * Describes an external command hook to run during the Graphaxe build pipeline.
 */
class BuildCommand
{
	/** Executable or shell command to invoke. */
	public var command:String = "";

	/** Positional arguments passed to {@link command}. */
	public var args:Array<String> = [];

	/** Optional working directory for the command. */
	public var cwd:String = null;

	/** Extra environment variables applied only to this command. */
	public var environment:Array<BuildEnvironmentVariable> = [];

	/** Build phase at which the hook should run. */
	public var phase:BuildHookPhase = BuildHookPhase.PREBUILD;

	/** Optional build condition controlling when the hook runs. */
	public var condition:BuildCondition = null;

	/** Creates an empty build command description. */
	public function new() {}

	/**
	 * Creates a prebuild hook command.
	 *
	 * @param command Executable or shell command to invoke.
	 * @param args Optional positional arguments.
	 * @param cwd Optional working directory.
	 * @param condition Optional build condition controlling when the hook runs.
	 * @return A configured prebuild hook.
	 */
	public static function prebuild(command:String, ?args:Array<String>, ?cwd:String, ?condition:BuildCondition):BuildCommand
	{
		var hook = new BuildCommand();
		hook.command = command;
		hook.args = args != null ? args.copy() : [];
		hook.cwd = cwd;
		hook.phase = BuildHookPhase.PREBUILD;
		hook.condition = BuildCondition.clone(condition);
		return hook;
	}

	/**
	 * Creates a postbuild hook command.
	 *
	 * @param command Executable or shell command to invoke.
	 * @param args Optional positional arguments.
	 * @param cwd Optional working directory.
	 * @param condition Optional build condition controlling when the hook runs.
	 * @return A configured postbuild hook.
	 */
	public static function postbuild(command:String, ?args:Array<String>, ?cwd:String, ?condition:BuildCondition):BuildCommand
	{
		var hook = new BuildCommand();
		hook.command = command;
		hook.args = args != null ? args.copy() : [];
		hook.cwd = cwd;
		hook.phase = BuildHookPhase.POSTBUILD;
		hook.condition = BuildCondition.clone(condition);
		return hook;
	}
}

@:structInit
/** Environment variable applied to a build hook command. */
class BuildEnvironmentVariable
{
	/** Environment variable name. */
	public var name:String = "";

	/** Environment variable value. */
	public var value:String = "";

	/** Creates an empty environment variable entry. */
	public function new() {}
}

/** Build hook phase names understood by the Graphaxe build pipeline. */
abstract BuildHookPhase(String) from String to String
{
	/** Run before Graphaxe prepares assets or exports project files. */
	public static inline final PREBUILD:BuildHookPhase = "prebuild";

	/** Run after Graphaxe completes the build/export pipeline. */
	public static inline final POSTBUILD:BuildHookPhase = "postbuild";
}

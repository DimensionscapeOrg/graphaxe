package gx.build;

import lime.app.Application;
#if graphaxe_generated_project_runtime
import gx.build.ProjectBuildRuntimeGenerated;
#end

/**
 * Entry point used by generated Graphaxe build output to apply project-time runtime wiring.
 */
class ProjectBuildRuntime
{
	/**
	 * Applies generated runtime wiring when the project was built with Graphaxe code generation.
	 *
	 * @param app Active Lime application.
	 * @param mainClassName Fully-qualified application main class name.
	 */
	public static function tryApply(app:Application, mainClassName:String):Void
	{
		#if graphaxe_generated_project_runtime
		ProjectBuildRuntimeGenerated.tryApply(app, mainClassName);
		#end
	}
}

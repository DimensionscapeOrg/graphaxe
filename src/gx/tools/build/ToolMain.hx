package gx.tools.build;

import gx.tools.build.internal.AssetPackBuilder;
import haxe.Http;
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.BuildCommand.BuildHookPhase;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.LibrarySpec;
import gx.telemetry._internal.link.ProfilerWire;
import gx.tools.build.internal.ApplicationId;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.FontPipelineBuilder;
import gx.tools.build.internal.FontToolProvisioner;
import gx.tools.build.internal.GeneratedEntryWriter;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.ManifestPipelineBuilder;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.PicturePipelineBuilder;
import gx.tools.build.internal.ProfilerCompanionBuilder;
import gx.tools.build.internal.ProfilerToolBuilder;
import gx.tools.build.internal.ProfilerToolBuilder.ProfilerToolBuildReport;
import gx.tools.build.internal.WindowsTestLaunch;
import gx.tools.build.internal.ProcessTools;
import gx.tools.build.internal.ProjectExtractor;
import gx.tools.build.internal.ProjectProviderDiscovery.DiscoveredProjectProvider;
import gx.tools.build.internal.ProjectProviderDiscovery.ProjectProviderKind;
import gx.tools.build.internal.ProjectProviderDiscovery;
import gx.tools.build.internal.ProjectResolver;
import gx.tools.build.internal.ProjectScaffolder;
import gx.tools.build.internal.ResolvedProject;
import gx.tools.build.internal.ShaderToolProvisioner;
import gx.tools.build.internal.ToolEnvironment;
import gx.tools.build.internal.TextureToolProvisioner;
import gx.tools.build.internal.TexturePipelineBuilder;
import gx.tools.internal.CliSetup;

@:dox(hide)
class ToolMain
{
	private static inline final ASSET_PREP_LOCK_TIMEOUT_SECONDS:Float = 120.0;
	private static inline final ASSET_PREP_LOCK_POLL_SECONDS:Float = 0.1;
	private static inline final ASSET_PREP_LOCK_REFRESH_SECONDS:Float = 10.0;
	private static inline final CLEAN_CACHE_FLAG:String = "--cache";
	private static inline final CLEAN_ALL_CACHE_FLAG:String = "--all-cache";
	private static inline final CLEAN_PURGE_CACHE_FLAG:String = "--purge-cache";
	private static inline final PROFILER_FLAG:String = "--profiler";
	private static inline final PROFILER_COMPAT_FLAG:String = "-profiler";
	private static inline final PROFILER_CPU_FLAG:String = "--profiler-cpu";
	private static inline final TELEMETRY_CPU_DEFINE:String = "telemetry_cpu";
	private static inline final TEXTURE_JOBS_FLAG:String = "--texture-jobs";
	private static inline final TEXTURE_JOBS_ENV:String = "GRAPHAXE_TEXTURE_JOBS";
	private static inline final PROFILER_BASE_PORT:Int = 17355;
	private static inline final PROFILER_READY_TIMEOUT_SECONDS:Float = 20.0;
	private static inline final PROFILER_READY_POLL_SECONDS:Float = 0.1;

	public static function run(args:Array<String>):Int
	{
		return runInternal(args, null, null, null);
	}

	public static function runWithProject(args:Array<String>, cwd:String, project:ProjectSpec, ?providerClassName:String):Int
	{
		return runInternal(args, cwd, project, providerClassName);
	}

	private static function runInternal(args:Array<String>, injectedCwd:String, injectedProject:ProjectSpec, providerClassName:String):Int
	{
		try
		{
			if (args == null || args.length == 0)
			{
				printUsage();
				return 0;
			}

			var command = args.shift();
			if (command == "-version")
			{
				// Lime's flag. The Lime VS Code extension runs `<lime.executable> -version` and expects Lime's version.
				printLimeCompatibleVersion();
				return 0;
			}
			if (command == "--version" || command == "version")
			{
				printGraphaxeVersion();
				return 0;
			}
			if (command == "help" || command == "--help" || command == "-help" || command == "-h")
			{
				printUsage();
				return 0;
			}
			var cwd = injectedCwd != null ? PathTools.normalize(injectedCwd) : Sys.getCwd();
			var outputPath:String = null;
			var target:String = null;
			var passthrough:Array<String> = [];

			var index = 0;
			while (index < args.length)
			{
				var argument = args[index];
				switch (argument)
				{
					case "--cwd":
						cwd = PathTools.toAbsolute(Sys.getCwd(), args[index + 1]);
						index += 2;
					case "--output":
						outputPath = args[index + 1];
						index += 2;
					case "--target":
						target = args[index + 1];
						index += 2;
					default:
						passthrough.push(argument);
						index++;
				}
			}

			switch (command)
			{
				case "create":
					var force = consumeFlag(passthrough, "--force");
					if (passthrough.length == 0)
					{
						throw new BuildError("`graphaxe create` requires a project name or path, for example `graphaxe create hello-graphaxe`.");
					}
					var createdPath = ProjectScaffolder.create(cwd, passthrough.shift(), force);
					Sys.println("Created Graphaxe project at " + createdPath);
					Sys.println("Next: `cd " + Path.withoutDirectory(createdPath) + "` then run `graphaxe test html5`.");
					return 0;
				case "init":
					var force = consumeFlag(passthrough, "--force");
					var initializedPath = ProjectScaffolder.init(cwd, force);
					Sys.println("Initialized Graphaxe project in " + initializedPath);
					Sys.println("Next: run `graphaxe test html5`.");
					return 0;
				case "provision-texture-tools":
					var force = passthrough.indexOf("--force") >= 0;
					var report = TextureToolProvisioner.provision(ToolEnvironment.getGraphaxeRoot(), force);
					describeProvision(report);
					return provisionExitCode([for (outcome in report.outcomes) outcome.action]);
				case "provision-font-tools":
					var force = passthrough.indexOf("--force") >= 0;
					var report = FontToolProvisioner.provision(ToolEnvironment.getGraphaxeRoot(), force);
					describeFontProvision(report);
					return provisionExitCode([for (outcome in report.outcomes) outcome.action]);
				case "provision-shader-tools":
					var force = passthrough.indexOf("--force") >= 0;
					var report = ShaderToolProvisioner.provision(ToolEnvironment.getGraphaxeRoot(), force);
					describeShaderProvision(report);
					return provisionExitCode([for (outcome in report.outcomes) outcome.action]);
				case "setup":
					if (isVulkanSetup(passthrough))
					{
						var force = passthrough.indexOf("--force") >= 0;
						var report = ShaderToolProvisioner.provision(ToolEnvironment.getGraphaxeRoot(), force);
						describeShaderProvision(report);
						return provisionExitCode([for (outcome in report.outcomes) outcome.action]);
					}
					return CliSetup.run(passthrough);
				case "rebuild":
					return rebuildCommand(passthrough);
			}

			var compatibility = normalizeLimeCompatibility(command, cwd, target, passthrough);
			cwd = compatibility.cwd;
			target = compatibility.target;
			passthrough = compatibility.passthrough;
			var textureJobCount = resolveTextureJobCount(consumeOptionValue(passthrough, TEXTURE_JOBS_FLAG));
			var extractionTarget = inferRequestedTarget(command, target, passthrough);
			var extractionProfile = inferRequestedProfile(command, passthrough);

			var resolved = injectedProject != null
				? loadResolvedProjectFromSpec(cwd, injectedProject, providerClassName)
				: loadResolvedProject(cwd, extractionTarget, extractionProfile);

			switch (command)
			{
				case "explain":
					if (target == null && passthrough.length > 0) target = passthrough.shift();
					Sys.println(describe(resolved, target, extractCliDefines(passthrough)));
					return 0;
				case "export-xml":
					writeGeneratedFiles(resolved, outputPath, true, target, true, true, extractCliDefines(passthrough), true, textureJobCount);
					return 0;
				case "sync":
					withAssetPreparationLock(resolved.cwd, function()
					{
						prepareProcessedAssets(resolved, target, true, extractCliDefines(passthrough), true, textureJobCount);
						GeneratedEntryWriter.write(resolved);
						Sys.println("Synced " + PathTools.join(resolved.cwd, ResolvedProject.GENERATED_SOURCE_PATH));
					});
					return 0;
				case "build":
					var buildCpuProfiling = consumeFlag(passthrough, PROFILER_CPU_FLAG);
					var buildProfilerEnabled = consumeProfilerFlag(passthrough) || buildCpuProfiling;
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe build` requires a target, for example `graphaxe build windows`.");
						target = passthrough.shift();
					}
					if (buildCpuProfiling) enableCpuProfiling(target, passthrough);
					return buildProject(resolved, target, passthrough, outputPath, buildProfilerEnabled, textureJobCount);
				case "test":
					var testCpuProfiling = consumeFlag(passthrough, PROFILER_CPU_FLAG);
					var testProfilerEnabled = consumeProfilerFlag(passthrough) || testCpuProfiling;
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe test` requires a target, for example `graphaxe test html5`.");
						target = passthrough.shift();
					}
					if (testCpuProfiling) enableCpuProfiling(target, passthrough);
					return testProject(resolved, target, passthrough, outputPath, testProfilerEnabled, textureJobCount);
				case "profile":
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe profile` requires a target, for example `graphaxe profile windows`.");
						target = passthrough.shift();
					}
					return profileProject(resolved, target);
				case "display":
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe display` requires a target, for example `graphaxe display html5 --output-file`.");
						target = passthrough.shift();
					}
					return displayProject(resolved, target, passthrough, outputPath, textureJobCount);
				case "clean":
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe clean` requires a target, for example `graphaxe clean windows`.");
						target = passthrough.shift();
					}
					return cleanProject(resolved, target, passthrough, outputPath);
				case "update":
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe update` requires a target, for example `graphaxe update html5`.");
						target = passthrough.shift();
					}
					return updateProject(resolved, target, passthrough, outputPath, textureJobCount);
				case "run":
					if (compatibility.limeStyle)
					{
						if (target == null)
						{
							if (passthrough.length == 0) throw new BuildError("`graphaxe run` requires a target, for example `graphaxe run html5`.");
							target = passthrough.shift();
						}
						return executeLimeCommand("run", resolved, target, passthrough, outputPath, true, true, true, true, textureJobCount);
					}
					if (target == null)
					{
						if (passthrough.length == 0) throw new BuildError("`graphaxe run` requires a target, for example `graphaxe run html5`.");
						target = passthrough.shift();
					}
					return runProject(resolved, target, passthrough);
				default:
					throw new BuildError("Unknown Graphaxe tool command `" + command + "`. Run `graphaxe help` for the list of commands.");
			}
		}
		catch (error:BuildError)
		{
			Sys.println(error.message);
			return 1;
		}
		catch (error:Dynamic)
		{
			Sys.println(Std.string(error));
			return 1;
		}
	}

	private static function loadResolvedProject(cwd:String, ?target:String, ?profileName:String):ResolvedProject
	{
		var provider = ProjectProviderDiscovery.discover(cwd);
		var project = ProjectExtractor.extract(cwd, provider, target, profileName);
		return ProjectResolver.resolve(cwd, provider, project);
	}

	private static function inferRequestedTarget(command:String, target:String, passthrough:Array<String>):String
	{
		if (target != null && target.length > 0) return target;
		return switch (command)
		{
			case "explain", "build", "test", "profile", "display", "clean", "update", "run":
				firstNonFlagArg(passthrough);
			default:
				null;
		};
	}

	private static function inferRequestedProfile(command:String, passthrough:Array<String>):String
	{
		return switch (command)
		{
			case "build", "test", "run":
				if (passthrough != null)
				{
					if (passthrough.indexOf("-debug") >= 0) "debug" else if (passthrough.indexOf("-final") >= 0) "final" else null;
				}
				else null;
			default:
				null;
		};
	}

	private static function firstNonFlagArg(values:Array<String>):String
	{
		if (values == null) return null;
		for (value in values)
		{
			if (value != null && value.length > 0 && !StringTools.startsWith(value, "-")) return value;
		}
		return null;
	}

	private static function loadResolvedProjectFromSpec(cwd:String, project:ProjectSpec, ?providerClassName:String):ResolvedProject
	{
		var className = providerClassName != null && providerClassName.length > 0
			? providerClassName
			: (project != null && project.app != null ? project.app.mainClass : "GraphaxeBridgeProject");
		var provider = new DiscoveredProjectProvider(ProjectProviderKind.BUILD_FILE, className, PathTools.join(cwd, ".graphaxe/GeneratedBridgeProject.hx"), cwd);
		return ProjectResolver.resolve(cwd, provider, project);
	}

	private static function writeGeneratedFiles(resolved:ResolvedProject, outputPath:String, includeHooks:Bool, ?target:String,
			?includePackedVariants:Bool = true, ?verbose:Bool = true, ?cliDefineNames:Array<String>, ?prepareAssets:Bool = true,
			?textureJobCount:Int = 1):String
	{
		// Prebuild hooks have run by now and may have created asset roots
		ProjectResolver.validateAssetSources(resolved, resolved.buildActiveTokens(target, cliDefineNames));
		return withAssetPreparationLock(resolved.cwd, function()
		{
			if (prepareAssets)
			{
				prepareProcessedAssets(resolved, target, includePackedVariants, cliDefineNames, verbose, textureJobCount);
			}
			else
			{
				resolved.processedAssetSources = new haxe.ds.ObjectMap();
				resolved.processedAssetManifestPaths = new haxe.ds.ObjectMap();
				resolved.packedAssetRules.clear();
				resolved.assetPacks = [];
				resolved.packedAssetOutput = AssetPackBuilder.usesPackedOutput(target, resolved.buildActiveTokens(target, cliDefineNames));
			}
			var destination = outputPath != null ? PathTools.toAbsolute(resolved.cwd, outputPath) : PathTools.join(resolved.cwd, ResolvedProject.GENERATED_XML_PATH);
			GeneratedEntryWriter.write(resolved);
			var xml = LimeXmlExporter.export(resolved, includeHooks, destination);
			PathTools.ensureDirectory(haxe.io.Path.directory(destination));
			File.saveContent(destination, xml);
			if (verbose) Sys.println("Wrote " + destination);
			return destination;
		});
	}

	private static function withAssetPreparationLock<T>(cwd:String, action:()->T):T
	{
		var lockDirectory = acquireAssetPreparationLock(cwd);
		var stopKeeping = keepAssetPreparationLock(lockDirectory, ASSET_PREP_LOCK_REFRESH_SECONDS);
		try
		{
			var result = action();
			stopKeeping();
			releaseAssetPreparationLock(lockDirectory);
			return result;
		}
		catch (error:Dynamic)
		{
			stopKeeping();
			releaseAssetPreparationLock(lockDirectory);
			throw error;
		}
	}

	/**
	 * Writes the lock's owner file again and again on a thread, so a lock is stale only when its owner is gone, however long
	 * it works: the first compression of a large project's textures takes longer than any fixed time.
	 *
	 * @return Ends it. Returns once no write is under way.
	 */
	private static function keepAssetPreparationLock(lockDirectory:String, everySeconds:Float):()->Void
	{
		var ownerPath = PathTools.join(lockDirectory, "owner.txt");
		var ended = false;
		var finished = new sys.thread.Lock();
		sys.thread.Thread.create(function():Void
		{
			var next = Sys.time() + everySeconds;
			while (true)
			{
				// Short sleeps, not a wait on a lock: on the interpreter only the first of those times out
				Sys.sleep(ASSET_PREP_LOCK_POLL_SECONDS);
				if (ended) break;
				if (Sys.time() < next) continue;
				next = Sys.time() + everySeconds;
				try
				{
					if (FileSystem.exists(ownerPath)) File.saveContent(ownerPath, buildLockOwnerText());
				}
				catch (_:Dynamic) {}
			}
			finished.release();
		});
		return function():Void
		{
			ended = true;
			finished.wait();
		};
	}

	private static function acquireAssetPreparationLock(cwd:String):String
	{
		var graphaxeDirectory = PathTools.join(cwd, ".graphaxe");
		PathTools.ensureDirectory(graphaxeDirectory);
		var locksDirectory = PathTools.join(graphaxeDirectory, "locks");
		PathTools.ensureDirectory(locksDirectory);
		var lockDirectory = PathTools.join(locksDirectory, "asset-prep.lock");
		var deadline = haxe.Timer.stamp() + ASSET_PREP_LOCK_TIMEOUT_SECONDS;

		while (true)
		{
			var pendingDirectory = PathTools.join(locksDirectory, "asset-prep.pending-" + buildLockToken());
			var pendingOwnerPath = PathTools.join(pendingDirectory, "owner.txt");
			try
			{
				FileSystem.createDirectory(pendingDirectory);
				File.saveContent(pendingOwnerPath, buildLockOwnerText());
				FileSystem.rename(pendingDirectory, lockDirectory);
				return lockDirectory;
			}
			catch (_:Dynamic)
			{
				if (FileSystem.exists(pendingOwnerPath))
				{
					FileSystem.deleteFile(pendingOwnerPath);
				}
				if (FileSystem.exists(pendingDirectory))
				{
					FileSystem.deleteDirectory(pendingDirectory);
				}
			}

			if (isStaleAssetPreparationLock(lockDirectory))
			{
				releaseAssetPreparationLock(lockDirectory);
				continue;
			}

			if (haxe.Timer.stamp() >= deadline)
			{
				var ownerPath = PathTools.join(lockDirectory, "owner.txt");
				var ownerText = FileSystem.exists(ownerPath) ? StringTools.trim(File.getContent(ownerPath)) : "unknown owner";
				throw new BuildError("Timed out waiting for the Graphaxe asset pipeline lock. Another build/sync may still be running. Lock: `" + lockDirectory
					+ "` owner: " + ownerText + ".");
			}

			Sys.sleep(ASSET_PREP_LOCK_POLL_SECONDS);
		}
	}

	private static function releaseAssetPreparationLock(lockDirectory:String):Void
	{
		if (lockDirectory == null || !FileSystem.exists(lockDirectory)) return;
		var ownerPath = PathTools.join(lockDirectory, "owner.txt");
		if (FileSystem.exists(ownerPath))
		{
			FileSystem.deleteFile(ownerPath);
		}
		if (FileSystem.exists(lockDirectory))
		{
			FileSystem.deleteDirectory(lockDirectory);
		}
	}

	private static function isStaleAssetPreparationLock(lockDirectory:String):Bool
	{
		if (lockDirectory == null || !FileSystem.exists(lockDirectory)) return false;
		try
		{
			var ownerPath = PathTools.join(lockDirectory, "owner.txt");
			var statTarget = FileSystem.exists(ownerPath) ? ownerPath : lockDirectory;
			var stat = FileSystem.stat(statTarget);
			if (stat == null || stat.mtime == null) return false;
			var ageSeconds = haxe.Timer.stamp() - (stat.mtime.getTime() / 1000.0);
			return ageSeconds >= ASSET_PREP_LOCK_TIMEOUT_SECONDS;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function buildLockOwnerText():String
	{
		return "owner=" + buildLockToken() + " time=" + Date.now().toString();
	}

	private static function buildLockToken():String
	{
		return StringTools.replace(Std.string(haxe.Timer.stamp()), ".", "_") + "-" + Std.string(Std.random(0x3fffffff));
	}

	private static function buildProject(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String, profilerEnabled:Bool,
			textureJobCount:Int):Int
	{
		var activeProfiler = resolveProfilerEnabled(resolved, target, passthrough, profilerEnabled);
		if (activeProfiler) ensureProfilerLibrary(resolved);
		var result = executeLimeCommand("build", resolved, target, passthrough, outputPath, true, true, true, true, textureJobCount);
		if (activeProfiler && result == 0)
		{
			describeProfilerPreparation(ensureProfilerToolCache(), target, getProfilerTracePath(resolved, target), false);
		}
		return result;
	}

	private static function testProject(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String, profilerEnabled:Bool,
			textureJobCount:Int):Int
	{
		var activeProfiler = resolveProfilerEnabled(resolved, target, passthrough, profilerEnabled);
		if (activeProfiler) ensureProfilerLibrary(resolved);
		if (activeProfiler) ensureProfilerToolCache();
		if (activeProfiler) launchProfilerCompanion(resolved, target);
		// The app reaches the companion over the live link; the companion writes the trace file.
		if (activeProfiler) Sys.putEnv("GRAPHAXE_PROFILER_URI", "tcp://127.0.0.1:" + readCompanionRpcPort());

		var result = WindowsTestLaunch.applies(target, passthrough, Sys.systemName())
			? testWindowsExecutable(resolved, target, passthrough, outputPath, textureJobCount)
			: executeLimeCommand("test", resolved, target, passthrough, outputPath, true, true, true, true, textureJobCount);

		if (activeProfiler && result == 0)
		{
			describeProfilerPreparation(ensureProfilerToolCache(), target, getProfilerTracePath(resolved, target), true);
		}
		return result;
	}

	/** Builds with Lime, then starts the executable by its full path; see `WindowsTestLaunch`. */
	private static function testWindowsExecutable(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String,
			textureJobCount:Int):Int
	{
		var result = executeLimeCommand("build", resolved, target, passthrough, outputPath, true, true, true, true, textureJobCount);
		if (result != 0) return result;
		var executable = getWindowsExecutablePath(resolved);
		// A `windows.output-directory` override puts it elsewhere; Lime knows where.
		if (!sys.FileSystem.exists(executable)) return executeLimeCommand("run", resolved, target, passthrough, outputPath, false, false, true, false);
		return ProcessTools.run(executable, WindowsTestLaunch.appArguments(passthrough), haxe.io.Path.directory(executable));
	}

	private static function getWindowsExecutablePath(resolved:ResolvedProject):String
	{
		return PathTools.join(PathTools.join(PathTools.join(resolved.cwd, resolved.buildOutputPath()), "windows/bin"), resolved.app.file + ".exe");
	}

	private static function profileProject(resolved:ResolvedProject, target:String):Int
	{
		ensureProfilerSupportedTarget(target, true);
		var profiler = ensureProfilerToolCache();
		describeProfilerPreparation(profiler, target, getProfilerTracePath(resolved, target), false);
		Sys.println("  Telemetry builds connect by themselves (native: tcp://127.0.0.1:" + ProfilerWire.DEFAULT_TCP_PORT + ", html5: ws://127.0.0.1:"
			+ ProfilerWire.DEFAULT_WS_PORT + ProfilerWire.DEFAULT_WS_PATH + ").");
		Sys.println("  If the companion reports another port, start the app with GRAPHAXE_PROFILER_URI (native) or ?gxProfilerUri= (html5).");
		launchProfilerCompanion(resolved, target);
		return 0;
	}

	private static function displayProject(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String, textureJobCount:Int):Int
	{
		var xmlPath = writeGeneratedFiles(resolved, outputPath, false, target, true, false, extractCliDefines(passthrough), true, textureJobCount);
		var args = ["display", xmlPath, target];
		for (argument in passthrough) args.push(argument);
		return runLime(args, resolved.cwd);
	}

	private static function cleanProject(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String):Int
	{
		consumeFlag(passthrough, CLEAN_CACHE_FLAG);
		consumeFlag(passthrough, CLEAN_PURGE_CACHE_FLAG);
		consumeFlag(passthrough, CLEAN_ALL_CACHE_FLAG);
		purgeAssetCaches(resolved.cwd, target, true);
		return executeLimeCommand("clean", resolved, target, passthrough, outputPath, false, false, false, false);
	}

	private static function updateProject(resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String, textureJobCount:Int):Int
	{
		return executeLimeCommand("update", resolved, target, passthrough, outputPath, false, true, true, true, textureJobCount);
	}

	private static function runProject(resolved:ResolvedProject, target:String, passthrough:Array<String>):Int
	{
		var normalizedTarget = target != null ? target.toLowerCase() : "";
		return switch (normalizedTarget)
		{
			case "windows":
				resolved.packedAssetOutput = AssetPackBuilder.usesPackedOutput(target, resolved.buildActiveTokens(target, extractCliDefines(passthrough)));
				var executable = getWindowsExecutablePath(resolved);
				if (!sys.FileSystem.exists(executable))
				{
					var packFlag = resolved.packedAssetOutput ? " -Dasset_packs" : "";
					throw new BuildError("Built Windows executable not found at `" + executable + "`. Run `graphaxe build windows" + packFlag + "` first.");
				}
				ProcessTools.run(executable, stripPackDefine(passthrough), haxe.io.Path.directory(executable));
			case "html5":
				var htmlPath = PathTools.join(PathTools.join(PathTools.join(resolved.cwd, resolved.app.path), "html5/bin"), "index.html");
				if (!sys.FileSystem.exists(htmlPath))
				{
					throw new BuildError("Built HTML5 entry page not found at `" + htmlPath + "`. Run `graphaxe build html5` first.");
				}
				ProcessTools.openPath(htmlPath);
			default:
				throw new BuildError("`graphaxe run` currently supports `windows` and `html5`. The current target was `" + target + "`.");
		};
	}

	private static function stripPackDefine(args:Array<String>):Array<String>
	{
		var values:Array<String> = [];
		var index = 0;
		while (index < args.length)
		{
			var arg = args[index++];
			if (arg == "-D" && index < args.length && extractDefineName(args[index]) == AssetPackBuilder.DEFINE)
				index++;
			else if (!StringTools.startsWith(arg, "-D") || extractDefineName(arg.substr(2)) != AssetPackBuilder.DEFINE)
				values.push(arg);
		}
		return values;
	}

	private static function ensureCliDefine(args:Array<String>, defineName:String):Void
	{
		if (defineName == null || defineName.length == 0) return;
		var names = extractCliDefines(args);
		if (names.indexOf(defineName) >= 0) return;
		args.push("-D");
		args.push(defineName);
	}

	private static function resolveProfilerEnabled(resolved:ResolvedProject, target:String, passthrough:Array<String>, explicitProfiler:Bool):Bool
	{
		if (explicitProfiler) ensureProfilerSupportedTarget(target, true);
		if (explicitProfiler) ensureCliDefine(passthrough, BuildToken.TELEMETRY);
		if (resolved == null) return explicitProfiler;
		if (!supportsProfilerTarget(target)) return false;
		var activeTokens = resolved.buildActiveTokens(target, extractCliDefines(passthrough));
		return activeTokens.exists(BuildToken.TELEMETRY);
	}

	private static function consumeProfilerFlag(args:Array<String>):Bool
	{
		return consumeFlag(args, PROFILER_FLAG) || consumeFlag(args, PROFILER_COMPAT_FLAG);
	}

	private static function supportsProfilerTarget(target:String):Bool
	{
		if (target == null) return false;
		return switch (target.toLowerCase())
		{
			default:
				true;
		};
	}

	/** Adds the defines for hxcpp CPU sampling. Native targets only: browsers cannot sample Haxe stacks. */
	private static function enableCpuProfiling(target:String, passthrough:Array<String>):Void
	{
		if (target != null && target.toLowerCase() == "html5")
		{
			throw new BuildError("`" + PROFILER_CPU_FLAG + "` needs a native target; html5 profiling streams zones and frames through `" + PROFILER_FLAG
				+ "`.");
		}
		ensureCliDefine(passthrough, TELEMETRY_CPU_DEFINE);
		ensureCliDefine(passthrough, "HXCPP_TELEMETRY");
		ensureCliDefine(passthrough, "HXCPP_STACK_TRACE");
	}

	/** Telemetry builds made with the profiler reach the companion through the crossbyte haxelib. */
	private static function ensureProfilerLibrary(resolved:ResolvedProject):Void
	{
		ensureCrossbyteInstalled();
		for (library in resolved.libraries) if (library.name == "crossbyte") return;
		resolved.libraries.push(LibrarySpec.haxelib("crossbyte", null, null, BuildCondition.when(BuildToken.TELEMETRY)));
	}

	private static var crossbyteChecked:Bool = false;

	private static function ensureCrossbyteInstalled():Void
	{
		if (crossbyteChecked) return;
		var result = ProcessTools.capture("haxelib", ["path", "crossbyte"]);
		if (result.code != 0)
		{
			throw new BuildError("The Graphaxe live profiler needs the `crossbyte` haxelib. Install it with `haxelib install crossbyte`.");
		}
		crossbyteChecked = true;
	}

	/** The link port the running companion bound, from its active-instance file. */
	private static function readCompanionRpcPort():Int
	{
		var path = ToolEnvironment.getProfilerActiveInstancePath();
		try
		{
			if (path != null && FileSystem.exists(path))
			{
				var payload:Dynamic = Json.parse(File.getContent(path));
				var port:Dynamic = payload != null ? Reflect.field(payload, "rpcPort") : null;
				if (port != null && Std.int(port) > 0) return Std.int(port);
			}
		}
		catch (_:Dynamic) {}
		return ProfilerWire.DEFAULT_TCP_PORT;
	}

	private static function getProfilerTracePath(resolved:ResolvedProject, target:String):String
	{
		var root = getProfilerTargetRoot(resolved, target);
		return PathTools.join(PathTools.join(root, "trace"), "live.ndjson");
	}

	private static function ensureProfilerToolCache(?force:Bool = false):ProfilerToolBuildReport
	{
		return ProfilerToolBuilder.ensure(force);
	}

	private static function describeProfilerPreparation(profiler:ProfilerToolBuildReport, target:String, tracePath:String,
			launchedBuild:Bool):Void
	{
		Sys.println("Profiler prepared for " + target + ":");
		Sys.println("  Tool: " + profiler.launchPath + (profiler.rebuilt ? " (rebuilt)" : " (cached)"));
		if (supportsProfilerTarget(target))
		{
			Sys.println("  Trace: " + tracePath);
		}
		if (launchedBuild)
		{
			Sys.println("  Tip: `graphaxe profile " + target + "` launches the native profiler companion.");
		}
	}

	private static function getProfilerTargetRoot(resolved:ResolvedProject, target:String):String
	{
		// Lime writes the `mac` target into a `macos` folder; the runtime derives its trace path from that folder.
		var folder = target != null && target.toLowerCase() == "mac" ? "macos" : target;
		return PathTools.join(PathTools.join(resolved.cwd, resolved.app.path), PathTools.join("telemetry", sanitizeCacheSegment(folder)));
	}

	private static function launchProfilerCompanion(resolved:ResolvedProject, target:String):Void
	{
		ensureProfilerSupportedTarget(target, true);
		ensureCrossbyteInstalled();
		var runningRootUrl = findRunningProfilerCompanionRootUrl();
		if (runningRootUrl != null)
		{
			ensureProfilerCompanionViewer(runningRootUrl);
			Sys.println("Reusing Graphaxe profiler companion at " + runningRootUrl);
			return;
		}

		var normalizedTarget = target != null ? target.toLowerCase() : "";
		var graphaxeRoot = ToolEnvironment.getGraphaxeRoot();
		// Companion arguments; the launcher (native executable or interpreter) is chosen below.
		var args:Array<String> = [];
		var profiler = ensureProfilerToolCache();
		var root:String = profiler.bundleRoot;
		var openPaths:Array<String>;
		var readyFile = getProfilerReadyFilePath(resolved, target);
		if (FileSystem.exists(readyFile))
		{
			FileSystem.deleteFile(readyFile);
		}

		switch (normalizedTarget)
		{
			default:
				var tracePath = getProfilerTracePath(resolved, target);
				if (!FileSystem.exists(tracePath))
				{
					PathTools.ensureDirectory(haxe.io.Path.directory(tracePath));
					File.saveContent(tracePath, "");
				}
				openPaths = [
					"index.html?traceApi=" + StringTools.urlEncode("/api/native/poll")
				];
		}

		args.push("--root");
		args.push(root);
		args.push("--port");
		args.push(Std.string(PROFILER_BASE_PORT));
		args.push("--ready-file");
		args.push(readyFile);
		if (supportsProfilerTarget(target))
		{
			args.push("--trace-file");
			args.push(getProfilerTracePath(resolved, target));
		}
		for (relative in openPaths)
		{
			args.push("--open");
			args.push(relative);
		}

		// Native apps can stream allocation data, which needs the compiled companion. Browser apps send little,
		// so the interpreter serves them without a build step.
		var companion = normalizedTarget != "html5" ? ProfilerCompanionBuilder.ensure() : null;
		var exitCode = companion != null
			? ProcessTools.launchDetached(companion, args, graphaxeRoot)
			: ProcessTools.launchDetached("haxe", ["-cp", PathTools.join(graphaxeRoot, "src"), "-lib", "crossbyte", "--run", "gx.tools.profiler.CompanionMain"].concat(args),
				graphaxeRoot);
		if (exitCode != 0)
		{
			throw new BuildError("Failed to launch the Graphaxe profiler companion.");
		}
		waitForProfilerCompanionReady(readyFile);
	}

	private static function findRunningProfilerCompanionRootUrl():String
	{
		var activePath = ToolEnvironment.getProfilerActiveInstancePath();
		var recordedRootUrl = readRecordedProfilerRootUrl(activePath);
		if (recordedRootUrl != null && isProfilerCompanionReachable(recordedRootUrl))
		{
			return recordedRootUrl;
		}
		if (activePath != null && activePath.length > 0 && FileSystem.exists(activePath))
		{
			try FileSystem.deleteFile(activePath) catch (_:Dynamic) {}
		}

		var fallbackRootUrl = "http://127.0.0.1:" + PROFILER_BASE_PORT + "/";
		if (isProfilerCompanionReachable(fallbackRootUrl))
		{
			return fallbackRootUrl;
		}
		return null;
	}

	private static function readRecordedProfilerRootUrl(path:String):String
	{
		if (path == null || path.length == 0 || !FileSystem.exists(path)) return null;
		try
		{
			var payload:Dynamic = Json.parse(File.getContent(path));
			if (payload == null) return null;
			var value:Dynamic = Reflect.field(payload, "rootUrl");
			if (value == null) return null;
			var text = StringTools.trim(Std.string(value));
			return text.length > 0 ? text : null;
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private static function isProfilerCompanionReachable(rootUrl:String):Bool
	{
		if (rootUrl == null || rootUrl.length == 0) return false;
		var normalizedRootUrl = StringTools.endsWith(rootUrl, "/") ? rootUrl : rootUrl + "/";
		var responseBody:String = null;
		var error:String = null;
		var http = new Http(normalizedRootUrl + "api/native/status?t=" + Date.now().getTime());
		http.onData = function(data:String):Void responseBody = data;
		http.onError = function(message:String):Void error = message;
		try
		{
			http.request(false);
		}
		catch (_:Dynamic)
		{
			return false;
		}
		if (error != null || responseBody == null || responseBody.length == 0) return false;
		try
		{
			var payload:Dynamic = Json.parse(responseBody);
			return payload != null && Reflect.field(payload, "ok") == true;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function ensureProfilerCompanionViewer(rootUrl:String):Void
	{
		if (rootUrl == null || rootUrl.length == 0) return;

		var normalizedRootUrl = StringTools.endsWith(rootUrl, "/") ? rootUrl : rootUrl + "/";
		var responseBody:String = null;
		var error:String = null;
		var http = new Http(normalizedRootUrl + "api/viewer/ensure?t=" + Date.now().getTime());
		http.onData = function(data:String):Void responseBody = data;
		http.onError = function(message:String):Void error = message;

		try
		{
			http.request(false);
		}
		catch (_:Dynamic)
		{
			responseBody = null;
			error = "request_failed";
		}

		if (error != null || responseBody == null || responseBody.length == 0)
		{
			ProcessTools.openPath(normalizedRootUrl + "index.html?traceApi=" + StringTools.urlEncode("/api/native/poll"));
			return;
		}

		try
		{
			var payload:Dynamic = Json.parse(responseBody);
			var launchRequested = payload != null && Reflect.field(payload, "launchRequested") == true;
			if (launchRequested)
			{
				Sys.println("Opened Graphaxe profiler viewer.");
			}
		}
		catch (_:Dynamic)
		{
			ProcessTools.openPath(normalizedRootUrl + "index.html?traceApi=" + StringTools.urlEncode("/api/native/poll"));
		}
	}

	private static function getProfilerReadyFilePath(resolved:ResolvedProject, target:String):String
	{
		return PathTools.join(ToolEnvironment.getProfilerRuntimeCacheRoot(),
			"companion-ready-" + sanitizeCacheSegment(target) + "-" + buildLockToken() + ".txt");
	}

	private static function waitForProfilerCompanionReady(readyFile:String):Void
	{
		if (readyFile == null || readyFile.length == 0) return;

		var deadline = haxe.Timer.stamp() + PROFILER_READY_TIMEOUT_SECONDS;
		while (haxe.Timer.stamp() < deadline)
		{
			if (FileSystem.exists(readyFile)) return;
			Sys.sleep(PROFILER_READY_POLL_SECONDS);
		}

		throw new BuildError("Timed out waiting for the Graphaxe profiler companion to become ready.");
	}

	private static function ensureProfilerSupportedTarget(target:String, explicit:Bool):Void
	{
		if (supportsProfilerTarget(target)) return;
		if (explicit)
		{
			throw new BuildError("The Graphaxe profiler needs a target, for example `graphaxe profile html5`.");
		}
	}

	private static function rebuildCommand(args:Array<String>):Int
	{
		if (args.length == 0)
		{
			throw new BuildError("`graphaxe rebuild` currently supports `tools`, for example `graphaxe rebuild tools`.");
		}

		var subject = StringTools.trim(args.shift()).toLowerCase();
		return switch (subject)
		{
			case "tools":
				var profiler = ensureProfilerToolCache(true);
				var companion = ProfilerCompanionBuilder.ensure(true);
				Sys.println("Rebuilt Graphaxe tool cache:");
				Sys.println("  Profiler UI: " + profiler.launchPath);
				Sys.println("  Profiler companion: " + (companion != null ? companion : "not built (the interpreter will be used)"));
				0;
			default:
				throw new BuildError("Unknown rebuild target `" + subject + "`. Try `graphaxe rebuild tools`.");
		};
	}

	private static function runHooks(resolved:ResolvedProject, phase:BuildHookPhase, target:String, passthrough:Array<String>):Void
	{
		var activeTokens = resolved.buildActiveTokens(target, extractCliDefines(passthrough));
		for (hook in resolved.hooks)
		{
			if (hook.phase != phase) continue;
			if (!BuildCondition.isActive(hook.condition, activeTokens)) continue;
			if (hook.environment != null && hook.environment.length > 0)
			{
				throw new BuildError("Build hook environment overrides are not supported yet for `" + hook.command + "`.");
			}

			var hookArgs = hook.args != null ? hook.args.copy() : [];
			var hookCwd = hook.cwd != null && hook.cwd.length > 0 ? PathTools.toAbsolute(resolved.cwd, hook.cwd) : resolved.cwd;
			var exitCode = ProcessTools.run(hook.command, hookArgs, hookCwd);
			if (exitCode != 0)
			{
				throw new BuildError("Build hook `" + hook.command + "` failed with exit code " + exitCode + ".");
			}
		}
	}

	private static function describe(resolved:ResolvedProject, target:String, cliDefines:Array<String>):String
	{
		var lines:Array<String> = [];
		lines.push("Provider: " + resolved.provider.className + " (" + resolved.provider.kind + ")");
		lines.push("Main: " + resolved.mainClass);
		lines.push("Generated Runtime Helper: gx.build.ProjectBuildRuntimeGenerated");
		lines.push("App: " + resolved.app.title + " [" + resolved.app.file + "] -> " + resolved.app.path);
		lines.push("Window: " + resolved.window.width + "x" + resolved.window.height + " fps=" + resolved.window.fps + " bg=0x" + StringTools.hex(resolved.window.background, 6));
		lines.push("Sources: " + resolved.sources.join(", "));
		lines.push("Libraries: " + describeLibraries(resolved));
		lines.push("Defines: " + describeDefines(resolved));
		lines.push("Haxe Flags: " + resolved.haxeflags.length);
		lines.push("Assets: " + resolved.assets.length + " textureRoots=" + countTextureRoots(resolved));
		lines.push("Generated Asset Catalog: " + resolved.getAssetCatalogPackage()
			+ " bundles=" + (resolved.assetCatalog != null && resolved.assetCatalog.bundles != null ? resolved.assetCatalog.bundles.length : 0)
			+ " decoders=" + (resolved.assetCatalog != null && resolved.assetCatalog.decoders != null ? resolved.assetCatalog.decoders.length : 0));
		lines.push("Native Libraries: " + resolved.nativeLibraries.length);
		lines.push("Hooks: " + resolved.hooks.length);
		if (resolved.graphaxe != null)
		{
			lines.push("Graphaxe Runtime: " + resolved.graphaxe.stageWidth + "x" + resolved.graphaxe.stageHeight + " scale=" + resolved.graphaxe.scaleMode);
		}

		if (target != null)
		{
			var activeTokens = resolved.buildActiveTokens(target, cliDefines);
			var activeHookCount = 0;
			for (hook in resolved.hooks)
			{
				if (BuildCondition.isActive(hook.condition, activeTokens)) activeHookCount++;
			}
			lines.push("Active Target: " + target + " tokens=" + describeTokenMap(activeTokens));
			lines.push("Active Hooks: " + activeHookCount);
		}

		return lines.join("\n");
	}

	private static function describeLibraries(resolved:ResolvedProject):String
	{
		var parts:Array<String> = [];
		for (library in resolved.libraries)
		{
			if (library == null) continue;
			parts.push(library.name + (library.path != null ? "@" + library.path : ""));
		}
		return parts.join(", ");
	}

	private static function describeDefines(resolved:ResolvedProject):String
	{
		var parts:Array<String> = [];
		for (define in resolved.defines)
		{
			if (define == null) continue;
			parts.push(define.value != null ? define.name + "=" + define.value : define.name);
		}
		return parts.join(", ");
	}

	private static function describeTokenMap(tokens:Map<String, Bool>):String
	{
		var names:Array<String> = [];
		for (name in tokens.keys()) names.push(name);
		names.sort(Reflect.compare);
		return names.join(", ");
	}

	private static function extractCliDefines(args:Array<String>):Array<String>
	{
		var names:Array<String> = [];
		var profile = "release";
		var index = 0;
		while (index < args.length)
		{
			var argument = args[index];
			if (argument == "--args") break;
			switch (argument)
			{
				case "-debug": profile = "debug";
				case "-final" if (profile != "debug"): profile = "final";
				case "-neko", "-hl", "-hlc", "-java", "-nodejs", "-cs", "-cpp", "-mingw", "-uwp", "-winjs": names.push(argument.substr(1));
				default:
			}
			if (argument == "-D" && index + 1 < args.length)
			{
				names.push(extractDefineName(args[index + 1]));
				index += 2;
				continue;
			}

			if (StringTools.startsWith(argument, "-D"))
			{
				names.push(extractDefineName(argument.substr(2)));
			}

			index++;
		}
		names.push(profile);
		return names;
	}

	private static function extractDefineName(argument:String):String
	{
		var equals = argument.indexOf("=");
		return equals >= 0 ? argument.substr(0, equals) : argument;
	}

	private static function isVulkanSetup(args:Array<String>):Bool
	{
		if (args == null) return false;
		for (argument in args)
		{
			var normalized = argument != null ? StringTools.trim(argument).toLowerCase() : "";
			if (normalized == "--force") continue;
			if (normalized == "vulkan" || normalized == "--vulkan") return true;
			if (normalized.length > 0) return false;
		}
		return false;
	}

	private static function printUsage():Void
	{
		printBanner();
		Sys.println("Graphaxe Build Tool");
		Sys.println("  graphaxe create [--cwd DIR] [--force] NAME");
		Sys.println("  graphaxe init [--cwd DIR] [--force]");
		Sys.println("  graphaxe explain [--cwd DIR] [--target TARGET]");
		Sys.println("  graphaxe export-xml [--cwd DIR] [--output FILE]");
		Sys.println("  graphaxe sync [--cwd DIR]");
		Sys.println("  graphaxe setup [status|remove|vulkan]");
		Sys.println("  graphaxe rebuild tools");
		Sys.println("  graphaxe provision-texture-tools [--cwd DIR] [--force]");
		Sys.println("  graphaxe provision-font-tools [--cwd DIR] [--force]");
		Sys.println("  graphaxe provision-shader-tools [--cwd DIR] [--force]");
		Sys.println("  graphaxe build [--cwd DIR] [--output FILE] TARGET [lime args]");
		Sys.println("  graphaxe test [--cwd DIR] [--output FILE] TARGET [lime args]");
		Sys.println("  graphaxe profile [--cwd DIR] TARGET");
		Sys.println("  graphaxe display [--cwd DIR] [--output FILE] TARGET [lime args]");
		Sys.println("  graphaxe clean [--cwd DIR] [--output FILE] TARGET [lime args]");
		Sys.println("  graphaxe update [--cwd DIR] [--output FILE] TARGET [lime args]");
		Sys.println("  graphaxe help");
		Sys.println("  graphaxe --version   (`-version` prints Lime's version alone, for Lime tooling)");
		Sys.println("");
		Sys.println("Texture compression:");
		Sys.println("  Add `" + TEXTURE_JOBS_FLAG + " N` to asset-producing commands to encode packed texture variants in parallel.");
		Sys.println("  Or set `" + TEXTURE_JOBS_ENV + "=N` to make that the default for the current shell.");
		Sys.println("");
		Sys.println("Profiler:");
		Sys.println("  Add `" + PROFILER_FLAG + "` to `build` or `test` to stream live telemetry (frames, zones) to the Graphaxe profiler.");
		Sys.println("  Add `" + PROFILER_CPU_FLAG + "` instead to also sample CPU stacks (hxcpp targets; the app runs slower).");
		Sys.println("  Both need the crossbyte haxelib.");
	}

	private static function printBanner():Void
	{
		Sys.println("   ____                 __                  ");
		Sys.println("  / ___|_ __ __ _ _ __ | |__   __ ___  _____");
		Sys.println(" | |  _| '__/ _` | '_ \\| '_ \\ / _` \\ \\/ / _ \\");
		Sys.println(" | |_| | | | (_| | |_) | | | | (_| |>  <  __/");
		Sys.println("  \\____|_|  \\__,_| .__/|_| |_|\\__,_/_/\\_\\___|");
		Sys.println("                 |_|                         ");
		Sys.println("  Framework v" + graphaxeVersion());
		Sys.println("");
	}

	private static var limeCommandAvailable:Null<Bool> = null;

	/**
	 * Runs Lime's command-line tools: the `lime` command when it is installed, otherwise `haxelib run lime`, so a
	 * Lime installed from haxelib works without `lime setup`.
	 */
	private static function runLime(args:Array<String>, cwd:String):Int
	{
		if (limeCommandAvailable == null) limeCommandAvailable = tryCaptureVersion("lime", ["-version"]) != null;
		return limeCommandAvailable ? ProcessTools.run("lime", args, cwd) : ProcessTools.run("haxelib", ["run", "lime"].concat(args), cwd);
	}

	/** What haxelib.json says, so a release changes it in one place. */
	private static function graphaxeVersion():String
	{
		var meta:{version:String} = haxe.Json.parse(File.getContent(PathTools.join(ToolEnvironment.getGraphaxeRoot(), "haxelib.json")));
		return meta.version;
	}

	private static function printGraphaxeVersion():Void
	{
		var lime = tryCaptureVersion("lime", ["-version"]);
		if (lime == null) lime = tryCaptureVersion("haxelib", ["run", "lime", "-version"]);
		Sys.println("Graphaxe " + graphaxeVersion() + (lime != null ? " (Lime " + lime + ")" : ""));
	}

	private static function printLimeCompatibleVersion():Void
	{
		var result = tryCaptureVersion("lime", ["-version"]);
		if (result == null) result = tryCaptureVersion("haxelib", ["run", "lime", "-version"]);
		if (result == null || result.length == 0)
		{
			throw new BuildError("Unable to determine the installed Lime version.");
		}
		Sys.println(result);
	}

	private static function countTextureRoots(resolved:ResolvedProject):Int
	{
		var count = 0;
		for (asset in resolved.assets)
		{
			if (asset != null && asset.texturePack != null) count++;
		}
		return count;
	}

	/** 1 when none of the tools is there now, so a script that needs one stops; one that isn't made for this system is fine. */
	private static function provisionExitCode(actions:Array<String>):Int
	{
		for (action in actions) if (action != "warning") return 0;
		return 1;
	}

	private static function describeProvision(report:gx.tools.build.internal.TextureToolProvisionReport):Void
	{
		Sys.println("Texture tools for " + report.host.platform + " " + report.host.architecture + ":");
		for (outcome in report.outcomes)
		{
			var suffix = outcome.executablePath != null ? " -> " + outcome.executablePath : "";
			var archive = outcome.archive != null ? " [" + outcome.archive + "]" : "";
			Sys.println("  " + outcome.id + ": " + outcome.action + " - " + outcome.message + archive + suffix);
		}
	}

	private static function describeFontProvision(report:gx.tools.build.internal.FontToolProvisionReport):Void
	{
		Sys.println("Font tools for " + report.host.platform + " " + report.host.architecture + ":");
		for (outcome in report.outcomes)
		{
			var suffix = outcome.executablePath != null ? " -> " + outcome.executablePath : "";
			var archive = outcome.archive != null ? " [" + outcome.archive + "]" : "";
			Sys.println("  " + outcome.id + ": " + outcome.action + " - " + outcome.message + archive + suffix);
		}
	}

	private static function describeShaderProvision(report:gx.tools.build.internal.ShaderToolProvisionReport):Void
	{
		Sys.println("Vulkan shader tools for " + report.host.platform + " " + report.host.architecture + ":");
		for (outcome in report.outcomes)
		{
			var suffix = outcome.executablePath != null ? " -> " + outcome.executablePath : "";
			var archive = outcome.archive != null ? " [" + outcome.archive + "]" : "";
			Sys.println("  " + outcome.id + ": " + outcome.action + " - " + outcome.message + archive + suffix);
		}
		if (provisionExitCode([for (outcome in report.outcomes) outcome.action]) != 0) return;
		Sys.println("");
		Sys.println("Graphaxe Vulkan shader builds will use this compiler automatically when a static GLSL ShaderEffect needs SPIR-V.");
	}

	private static function prepareProcessedAssets(resolved:ResolvedProject, ?target:String, ?includePackedVariants:Bool = true, ?cliDefineNames:Array<String>,
			verbose:Bool = true, ?textureJobCount:Int = 1):Void
	{
		resolved.processedAssetSources = new haxe.ds.ObjectMap();
		resolved.processedAssetManifestPaths = new haxe.ds.ObjectMap();

		// First, so the steps after it work on what it makes
		for (set in PicturePipelineBuilder.prepare(resolved, target, cliDefineNames))
		{
			if (!verbose) continue;
			for (warning in set.warnings) Sys.println("Picture pipeline warning: " + warning);
			Sys.println("Picture pipeline: " + set.pictures.length + " picture(s) kept as " + set.storedCount()
				+ (set.pages.length > 0 ? " on " + set.pages.length + " page(s)" : "") + (set.reused ? ", unchanged." : "."));
		}
		var packedVariantsEnabled = shouldPreparePackedVariants(resolved, target, includePackedVariants, cliDefineNames);

		var textureOutputs = TexturePipelineBuilder.prepare(resolved, target, packedVariantsEnabled, !verbose, textureJobCount);
		var generatedTextureVariantCount = 0;
		var reusedTextureVariantCount = 0;
		for (output in textureOutputs)
		{
			generatedTextureVariantCount += output.generatedVariants.length;
			reusedTextureVariantCount += output.reusedVariantCount;
			if (!verbose) continue;
			for (warning in output.warnings)
			{
				Sys.println("Texture pipeline warning: " + warning);
			}
		}

		var fontOutputs = FontPipelineBuilder.prepare(resolved, target, cliDefineNames, !verbose);
		var generatedMsdfCount = 0;
		var reusedMsdfCount = 0;
		for (output in fontOutputs)
		{
			generatedMsdfCount += output.generatedMsdf.length;
			reusedMsdfCount += output.reusedMsdfCount;
			if (!verbose) continue;
			for (warning in output.warnings)
			{
				Sys.println("Font pipeline warning: " + warning);
			}
		}

		var manifestOutputs = ManifestPipelineBuilder.prepare(resolved, target, cliDefineNames);
		AssetPackBuilder.prepare(resolved, target, resolved.buildActiveTokens(target, cliDefineNames));

		if (verbose)
		{
			if (generatedTextureVariantCount > 0 || reusedTextureVariantCount > 0)
			{
				Sys.println("Texture pipeline: generated " + generatedTextureVariantCount + " texture variant(s), reused " + reusedTextureVariantCount + ".");
			}

			if (generatedMsdfCount > 0 || reusedMsdfCount > 0)
			{
				Sys.println("Font pipeline: generated " + generatedMsdfCount + " MSDF companion set(s), reused " + reusedMsdfCount + ".");
			}

			if (manifestOutputs.length > 0)
			{
				Sys.println("Manifest pipeline: staged " + manifestOutputs.length + " manifest-backed asset root(s).");
			}
			if (resolved.assetPacks.length > 0)
				Sys.println("Asset packs: staged " + resolved.assetPacks.length + " pack(s).");
		}
	}

	private static function shouldPreparePackedVariants(resolved:ResolvedProject, ?target:String, ?includePackedVariants:Bool = true,
			?cliDefineNames:Array<String>):Bool
	{
		if (!includePackedVariants || resolved == null) return false;
		var activeTokens = resolved.buildActiveTokens(target, cliDefineNames);
		return activeTokens != null && activeTokens.exists(BuildToken.TEXTURE_COMPRESSION);
	}

	private static function executeLimeCommand(command:String, resolved:ResolvedProject, target:String, passthrough:Array<String>, outputPath:String,
			runBuildHooks:Bool, ?prepareAssets:Bool = true, ?includePackedVariants:Bool = true, ?verbose:Bool = true, ?textureJobCount:Int = 1):Int
	{
		if (command != "clean") ApplicationId.require(resolved.app.packageName, target);
		if (runBuildHooks) runHooks(resolved, BuildHookPhase.PREBUILD, target, passthrough);
		var xmlPath = writeGeneratedFiles(resolved, outputPath, false, target, includePackedVariants, verbose, extractCliDefines(passthrough), prepareAssets,
			textureJobCount);
		var args = [command, xmlPath, target];
		for (argument in passthrough) args.push(argument);
		var result = runLime(args, resolved.cwd);
		if (runBuildHooks && result == 0)
		{
			runHooks(resolved, BuildHookPhase.POSTBUILD, target, passthrough);
		}
		return result;
	}

	private static function normalizeLimeCompatibility(command:String, cwd:String, target:String, passthrough:Array<String>):{cwd:String, target:String, passthrough:Array<String>, limeStyle:Bool}
	{
		var normalizedPassthrough = passthrough.copy();
		var normalizedCwd = cwd;
		var normalizedTarget = target;
		var limeStyle = false;

		if (normalizedPassthrough.length > 0 && looksLikeProjectFile(normalizedPassthrough[0]))
		{
			limeStyle = true;
			var projectFile = normalizedPassthrough.shift();
			normalizedCwd = resolveInvocationCwd(cwd, projectFile);
		}

		switch (command)
		{
			case "display", "test", "clean", "update":
				limeStyle = true;
			default:
		}

		if (limeStyle && normalizedTarget == null && normalizedPassthrough.length > 0 && !StringTools.startsWith(normalizedPassthrough[0], "-"))
		{
			normalizedTarget = normalizedPassthrough.shift();
		}

		return {
			cwd: normalizedCwd,
			target: normalizedTarget,
			passthrough: normalizedPassthrough,
			limeStyle: limeStyle
		};
	}

	private static function looksLikeProjectFile(path:String):Bool
	{
		if (path == null) return false;
		var lower = path.toLowerCase();
		return StringTools.endsWith(lower, ".xml") || StringTools.endsWith(lower, ".lime") || StringTools.endsWith(lower, ".hxp");
	}

	private static function resolveInvocationCwd(cwd:String, projectFile:String):String
	{
		var absoluteProjectFile = PathTools.toAbsolute(cwd, projectFile);
		return haxe.io.Path.directory(absoluteProjectFile);
	}

	private static function tryCaptureVersion(command:String, args:Array<String>):String
	{
		try
		{
			var result = ProcessTools.capture(command, args);
			if (result.code != 0) return null;
			var text = StringTools.trim(result.stdout);
			return text.length > 0 ? text : null;
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private static function consumeFlag(args:Array<String>, flag:String):Bool
	{
		var index = args.indexOf(flag);
		if (index < 0) return false;
		args.splice(index, 1);
		return true;
	}

	private static function consumeOptionValue(args:Array<String>, flag:String):String
	{
		var index = 0;
		while (index < args.length)
		{
			var argument = args[index];
			if (argument == flag)
			{
				if (index + 1 >= args.length)
				{
					throw new BuildError("`" + flag + "` requires a positive integer value.");
				}
				var value = args[index + 1];
				args.splice(index, 2);
				return value;
			}

			var prefix = flag + "=";
			if (StringTools.startsWith(argument, prefix))
			{
				args.splice(index, 1);
				return argument.substr(prefix.length);
			}

			index++;
		}

		return null;
	}

	private static function resolveTextureJobCount(rawValue:String):Int
	{
		var value = rawValue;
		if (value == null || StringTools.trim(value).length == 0)
		{
			value = Sys.getEnv(TEXTURE_JOBS_ENV);
		}
		if (value == null || StringTools.trim(value).length == 0) return 1;

		var parsed = Std.parseInt(StringTools.trim(value));
		if (parsed == null || parsed <= 0)
		{
			throw new BuildError("`" + TEXTURE_JOBS_FLAG + "` / `" + TEXTURE_JOBS_ENV + "` must be a positive integer.");
		}
		return parsed;
	}

	private static function purgeAssetCaches(cwd:String, target:String, all:Bool):Void
	{
		withAssetPreparationLock(cwd, function()
		{
			deletePathIfExists(PathTools.join(cwd, ResolvedProject.FONT_BUILD_PATH));
			deletePathIfExists(PathTools.join(cwd, ResolvedProject.MANIFEST_BUILD_PATH));
			deletePathIfExists(PathTools.join(cwd, ResolvedProject.PICTURE_BUILD_PATH));
			deletePathIfExists(PathTools.join(cwd, ResolvedProject.TEXTURE_BUILD_PATH));

			if (all)
			{
				deletePathIfExists(PathTools.join(cwd, ResolvedProject.CACHE_PATH));
				return;
			}

			deletePathIfExists(PathTools.join(cwd, ResolvedProject.FONT_CACHE_PATH));
			if (target != null && target.length > 0)
			{
				deletePathIfExists(PathTools.join(PathTools.join(cwd, ResolvedProject.TEXTURE_CACHE_PATH), sanitizeCacheSegment(target)));
			}
			else
			{
				deletePathIfExists(PathTools.join(cwd, ResolvedProject.TEXTURE_CACHE_PATH));
			}
		});
	}

	private static function deletePathIfExists(path:String):Void
	{
		if (path == null || path.length == 0 || !FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path))
			{
				deletePathIfExists(PathTools.join(path, entry));
			}
			if (FileSystem.exists(path)) FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}

	private static function sanitizeCacheSegment(value:String):String
	{
		var normalized = PathTools.normalize(value);
		var output = new StringBuf();
		var pendingDash = false;
		for (index in 0...normalized.length)
		{
			var code = normalized.charCodeAt(index);
			var isLetter = (code >= "A".code && code <= "Z".code) || (code >= "a".code && code <= "z".code);
			var isDigit = code >= "0".code && code <= "9".code;
			if (isLetter || isDigit)
			{
				if (pendingDash && output.length > 0) output.add("-");
				output.add(String.fromCharCode(code >= "A".code && code <= "Z".code ? code + 32 : code));
				pendingDash = false;
			}
			else pendingDash = true;
		}
		var text = output.toString();
		return text.length > 0 ? text : "all";
	}
}

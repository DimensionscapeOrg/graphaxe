package gx.video._internal;

@:dox(hide)
class NativeVideoRenderSelector
{
	/**
	 * Internal debug/perf lever for forcing a render path without exposing it publicly.
	 */
	public static var preference:NativeVideoRenderPreference = NativeVideoRenderPreference.AUTO;
	private static var environmentPreferenceChecked:Bool = false;

	public static function resolvePreferredPath(surfaceKind:Int, supportsGpuComposite:Bool, supportsDirectYuv:Bool):NativeVideoRenderPath
	{
		var forcedPath = resolveForcedPath();
		if (forcedPath != null)
		{
			return forcedPath;
		}

		return switch (surfaceKind)
		{
			case NativeVideoBackend.SURFACE_KIND_GL_RGBA_TEXTURE_2D:
				resolveRgbaPath();
			case NativeVideoBackend.SURFACE_KIND_GL_YUV_PLANES:
				resolveYuvPath(supportsGpuComposite, supportsDirectYuv);
			default:
				NativeVideoRenderPath.CPU_UPLOAD;
		};
	}

	public static function resolveFallbackPath(currentPath:NativeVideoRenderPath, surfaceKind:Int, supportsGpuComposite:Bool,
			supportsDirectYuv:Bool):Null<NativeVideoRenderPath>
	{
		if (resolveForcedPath() != null || currentPath == null)
		{
			return null;
		}

		return switch (surfaceKind)
		{
			case NativeVideoBackend.SURFACE_KIND_GL_RGBA_TEXTURE_2D:
				resolveRgbaFallbackPath(currentPath);
			case NativeVideoBackend.SURFACE_KIND_GL_YUV_PLANES:
				resolveYuvFallbackPath(currentPath, supportsGpuComposite, supportsDirectYuv);
			default:
				resolveCpuFallbackPath(currentPath);
		};
	}

	public static inline function allowsFallback():Bool
	{
		return resolveForcedPath() == null;
	}

	private static function resolveForcedPath():Null<NativeVideoRenderPath>
	{
		ensureEnvironmentPreference();
		return switch (preference)
		{
			case FORCE_CPU_UPLOAD:
				NativeVideoRenderPath.CPU_UPLOAD;
			case FORCE_GPU_COMPOSITE:
				NativeVideoRenderPath.GPU_COMPOSITE;
			case FORCE_DIRECT_YUV:
				NativeVideoRenderPath.DIRECT_YUV;
			case FORCE_NATIVE_RGBA_TEXTURE:
				NativeVideoRenderPath.NATIVE_RGBA_TEXTURE;
			default:
				null;
		};
	}

	private static function ensureEnvironmentPreference():Void
	{
		if (environmentPreferenceChecked) return;
		environmentPreferenceChecked = true;
		if (preference != NativeVideoRenderPreference.AUTO) return;

		#if sys
		var raw = Sys.getEnv("GRAPHAXE_VIDEO_RENDER_PATH");
		if (raw == null || raw == "") raw = Sys.getEnv("GRAPHAXE_NATIVE_VIDEO_RENDER_PATH");
		if (raw == null || raw == "") return;

		switch (StringTools.trim(raw).toLowerCase())
		{
			case "cpu" | "cpuupload" | "forcecpuupload":
				preference = NativeVideoRenderPreference.FORCE_CPU_UPLOAD;
			case "gpu" | "gpucomposite" | "forcegpucomposite":
				preference = NativeVideoRenderPreference.FORCE_GPU_COMPOSITE;
			case "prefergpu" | "prefergpucomposite":
				preference = NativeVideoRenderPreference.PREFER_GPU_COMPOSITE;
			case "yuv" | "directyuv" | "forcedirectyuv":
				preference = NativeVideoRenderPreference.FORCE_DIRECT_YUV;
			case "preferyuv" | "preferdirectyuv":
				preference = NativeVideoRenderPreference.PREFER_DIRECT_YUV;
			case "rgba" | "nativergba" | "native rgbatexture" | "nativergbatexture" | "forcenativergbatexture":
				preference = NativeVideoRenderPreference.FORCE_NATIVE_RGBA_TEXTURE;
			default:
		}
		#end
	}

	private static function resolveRgbaPath():NativeVideoRenderPath
	{
		return switch (preference)
		{
			default:
				NativeVideoRenderPath.NATIVE_RGBA_TEXTURE;
		};
	}

	private static function resolveYuvPath(supportsGpuComposite:Bool, supportsDirectYuv:Bool):NativeVideoRenderPath
	{
		return switch (preference)
		{
			case PREFER_DIRECT_YUV:
				if (supportsDirectYuv) NativeVideoRenderPath.DIRECT_YUV;
				else if (supportsGpuComposite) NativeVideoRenderPath.GPU_COMPOSITE;
				else NativeVideoRenderPath.CPU_UPLOAD;
			case AUTO, PREFER_GPU_COMPOSITE:
				if (supportsDirectYuv) NativeVideoRenderPath.DIRECT_YUV;
				else if (supportsGpuComposite) NativeVideoRenderPath.GPU_COMPOSITE;
				else NativeVideoRenderPath.CPU_UPLOAD;
			default:
				NativeVideoRenderPath.CPU_UPLOAD;
		};
	}

	private static function resolveRgbaFallbackPath(currentPath:NativeVideoRenderPath):Null<NativeVideoRenderPath>
	{
		return switch (currentPath)
		{
			case NATIVE_RGBA_TEXTURE:
				NativeVideoRenderPath.CPU_UPLOAD;
			default:
				null;
		};
	}

	private static function resolveYuvFallbackPath(currentPath:NativeVideoRenderPath, supportsGpuComposite:Bool, supportsDirectYuv:Bool):Null<NativeVideoRenderPath>
	{
		return switch (preference)
		{
			case PREFER_GPU_COMPOSITE:
				switch (currentPath)
				{
					case GPU_COMPOSITE:
						if (supportsDirectYuv) NativeVideoRenderPath.DIRECT_YUV;
						else NativeVideoRenderPath.CPU_UPLOAD;
					case DIRECT_YUV:
						NativeVideoRenderPath.CPU_UPLOAD;
					default:
						null;
				}
			case AUTO, PREFER_DIRECT_YUV:
				switch (currentPath)
				{
					case DIRECT_YUV:
						if (supportsGpuComposite) NativeVideoRenderPath.GPU_COMPOSITE;
						else NativeVideoRenderPath.CPU_UPLOAD;
					case GPU_COMPOSITE:
						NativeVideoRenderPath.CPU_UPLOAD;
					default:
						null;
				}
			default:
				null;
		};
	}

	private static function resolveCpuFallbackPath(currentPath:NativeVideoRenderPath):Null<NativeVideoRenderPath>
	{
		return currentPath != NativeVideoRenderPath.CPU_UPLOAD ? NativeVideoRenderPath.CPU_UPLOAD : null;
	}
}

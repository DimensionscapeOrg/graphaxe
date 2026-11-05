import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.events.Event;
import gx.rendering.RenderBackend;
import gx.text.TextField;
import gx.text.TextFormat;
import lime.graphics.ImageFileFormat;
import lime.graphics.RenderContextType;
import lime.graphics.opengl.GL;

/** Opt-in initialized-window runner; all captures are made by the application itself. */
class Main {
	static function main():Void {
		#if !graphaxe_video_playback_tests
		throw "Compile with graphaxe_video_playback_tests";
		#end
		var output = Sys.getEnv("GRAPHAXE_VIDEO_TEST_OUTPUT");
		var fixtures = Sys.getEnv("GRAPHAXE_VIDEO_TEST_FIXTURES");
		if (output == null || !sys.FileSystem.isDirectory(output)) throw "Provide an existing GRAPHAXE_VIDEO_TEST_OUTPUT directory";
		if (fixtures == null || !sys.FileSystem.isDirectory(fixtures)) throw "Provide GRAPHAXE_VIDEO_TEST_FIXTURES";
		var config = new GraphaxeConfig(800, 520);
		config.renderBackend = RenderBackend.OPENGL;
		var app = new GraphaxeApplication(config, null, function() return new PlaybackRoot(output, fixtures));
		app.createWindow({title:"Graphaxe native video validation", width:800, height:520, frameRate:60, resizable:false,
			context:{type:RenderContextType.OPENGL, depth:true, stencil:true, vsync:false}});
		app.preloader.load();
		Sys.exit(app.exec());
	}
}

@:access(NativeVideoPlaybackOracle)
@:access(gx.runtime.GraphaxeRuntime)
private class PlaybackRoot extends Sprite {
	var oracle:NativeVideoPlaybackOracle;
	var status:TextField;
	var preview:gx.video.Video;
	var output:String;
	var fixtures:String;
	var completedFrame = -1;
	var frames = 0;
	var report:Dynamic;
	var regressions:Array<Dynamic> = [];
	var scenario:String;

	public function new(output:String, fixtures:String) {
		super();
		this.output = output;
		this.fixtures = fixtures;
		scenario = Sys.getEnv("GRAPHAXE_VIDEO_TEST_SCENARIO");
		if (scenario == null || scenario == "") scenario = "playback";
		addEventListener(Event.ADDED_TO_STAGE, start);
	}

	function start(_:Event):Void {
		removeEventListener(Event.ADDED_TO_STAGE, start);
		runtime.addEventListener(gx.events.UncaughtErrorEvent.UNCAUGHT_ERROR, function(event:gx.events.UncaughtErrorEvent) {
			event.handle();
			var failure = {complete:true, success:false, errors:[event.error.details()], phase:Std.string(event.phase), regressions:regressions};
			sys.io.File.saveContent(output + "/result.json", haxe.Json.stringify(failure, null, "  "));
			Sys.println(haxe.Json.stringify(failure));
			Sys.exit(1);
		});
		if (!Std.isOfType(runtime.context, GLRenderContext)) throw "Expected a real OpenGL renderer";
		status = new TextField(740, 80, "Native video / running", new TextFormat("Arial", 18, 0xFFFFFF, "left"));
		status.x = 30;
		status.y = 20;
		addChild(status);
		addEventListener(Event.ENTER_FRAME, update);
		// Each low-level regression gets its own OS context. These probes may
		// deliberately destroy/reinitialize contexts and bind hostile raw state.
		if (scenario != "playback") {
			var run:GLRenderContext->Dynamic = switch (scenario) {
				case "video_compositor": support.VideoCompositorOracle.run;
				case "capture": support.CaptureStateOracle.run;
				case "target_failures": support.RenderTargetFailureOracle.run;
				case "target_lifetime": support.RenderTargetLifetimeOracle.run;
				case "copy_lifetime": support.TextureCopyLifetimeOracle.run;
				case "backdrop_copy": support.BackdropCopyOracle.run;
				case "renderer_chain": support.RendererInterleavingOracle.run;
				case "vertex_retirement": support.VertexBufferRetirementOracle.run;
				case "binding_ownership": support.NativeBindingOwnershipOracle.run;
				case "context_lifecycle": support.ContextLifecycleOracle.run;
				#if cpp
				case "native_context_ownership": support.NativeContextOwnershipOracle.run;
				case "native_renderer_ownership": support.NativeRendererOwnershipOracle.run;
				case "nanovg_ownership": support.NativeNanoVGOwnershipOracle.run;
				case "native_video_ownership": support.NativeVideoContextOwnershipOracle.run;
				#if graphaxe_engine_context_tests
				case "engine_context_ownership": EngineNativeContextOwnershipOracle.run;
				case "engine_combined_recovery": EngineCombinedRecoveryOracle.run;
				case "engine_renderer_lifecycle": function(_) return RendererLifecycleGpuOracle.run(runtime);
				case "engine_geometry_residency": function(_) return GeometryResidencyGpuOracle.run(runtime);
				case "engine_window_close": EngineWindowCloseOracle.run;
				#end
				case "capability_probe": support.CapabilityProbeStateOracle.run;
				case "geometry_layout": support.GeometryLayoutFailureOracle.run;
				case "vertex_attributes": support.VertexAttributeFailureOracle.run;
				case "draw_submission": support.DrawSubmissionFailureOracle.run;
				#end
				default: throw "Unknown native video test scenario: " + scenario;
			};
			checkRegression(scenario, run);
			runtime.invalidateRenderStateCache();
			return;
		}
		oracle = new NativeVideoPlaybackOracle(runtime, fixtures);
		addChild(oracle);
		preview = new gx.video.Video(640, 360);
		preview.muted = true;
		preview.smoothing = false;
		preview.load(fixtures + "/video-noaudio.mp4");
		preview.x = 30;
		preview.y = 110;
		addChild(preview);
	}

	function update(_:Event):Void {
		frames++;
		var state:Dynamic = oracle != null ? oracle.snapshot() : {complete:true, success:true, assertions:regressions[0].assertions, errors:[], cases:[]};
		if (completedFrame < 0) {
			if (oracle != null) status.text = 'Native video / profile ${state.profile + 1} of 8 / phase ${state.phase}';
			if (!state.complete) return;
			report = state;
			report.target = #if hl "HashLink" #else "C++" #end;
			report.renderer = GL.getString(GL.RENDERER);
			report.version = GL.getString(GL.VERSION);
			report.regressions = regressions;
			report.scenario = scenario;
			status.text = (state.success ? "PASS" : "FAILED") + ' / ${state.assertions} checks / ' + report.target + " OpenGL";
			completedFrame = frames;
		}
		if (frames == completedFrame + 2) {
			try {
				var capture = runtime.capture();
				if (capture == null) throw "Application capture returned no image";
				sys.io.File.saveBytes(output + "/review.png", capture.image.encode(ImageFileFormat.PNG));
				var red = capture.getPixel32(600, 150), blue = capture.getPixel32(100, 400);
				capture.dispose();
				if (preview != null) {
					report.assertions += 2;
					if (((red >> 16) & 255) < 200 || (red & 255) > 55) throw "Host capture is missing the red video marker";
					if ((blue & 255) < 200 || ((blue >> 16) & 255) > 55) throw "Host capture is missing the blue video marker";
					report.hostFrameVerified = true;
				}
			} catch (error:Dynamic) {
				report.success = false;
				report.errors.push("capture: " + Std.string(error));
			}
			sys.io.File.saveContent(output + "/result.json", haxe.Json.stringify(report, null, "  "));
			Sys.println(haxe.Json.stringify(report));
			var success:Bool = report.success;
			stage.window.close();
			if (!success) Sys.exit(1);
		}
	}

	function checkRegression(name:String, run:GLRenderContext->Dynamic):Void {
		var context:GLRenderContext = cast runtime.context;
		var result:Dynamic = run(context);
		result.name = name;
		regressions.push(result);
		if (!result.success) throw name + ": " + haxe.Json.stringify(result.errors);
	}

	public override function dispose():Void {
		if (preview != null) {preview.dispose();preview = null;}
		super.dispose();
	}
}

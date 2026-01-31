package showcase.demo;

import gx.assets.AssetBundleRef;
import gx.audio.AudioEngine;
import gx.audio.AudioVoice;
import gx.audio.PlaybackOptions;
import gx.audio.Sound;
import gx.display.BitmapData;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.display.TileMapRenderMode;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.events.TouchEvent;
import gx.events.TouchPhase;
import gx.filters.BlurFilter;
import gx.filters.ColorMatrixFilter;
import gx.filters.FilterChain;
import gx.filters.GlowFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.FXAAQuality;
import gx.rendering.FXAAQualityTools;
import gx.rendering.SMAAQuality;
import gx.rendering.SMAAQualityTools;
import gx.rendering.ShaderMaterial;
import gx.rendering.TriangleCulling;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.Tileset;
import gx.ui.Button;
import gx.ui.ComponentGroup;
import gx.ui.DataProvider;
import gx.ui.DropDown;
import gx.ui.ProgressBar;
import gx.ui.RadioButton;
import gx.ui.Slider;
import gx.utils.Align;
import gx.utils.CursorStyle;
import gx.video.Video;
#if (cpp || hl)
import gx.video._internal.NativeVideoRenderPreference;
import gx.video._internal.NativeVideoRenderSelector;
#end
import lime.ui.KeyCode;
import showcase.assets.Assets;
import showcase.assets.Bundles;
import showcase.audio.ShowcaseAudioTrackAnalysis;
import showcase.audio.ShowcaseAudioTrackAnalysis.ShowcaseAudioTrackAnalysisBuildJob;
import showcase.core.ShowcaseAtmosphereEffect;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseBundleOrchestrator;
import showcase.core.ShowcaseTelemetry;
import showcase.core.ShowcaseWaveFilter;

class MediaDeckDemo extends BaseShowcaseDemo
{
	private static inline final SCENE_SURFACE_HEIGHT:Float = 564.0;
	private static inline final SCENE_SURFACE_WIDTH:Float = 890.0;
	private static inline final VIDEO_PATH:String = "media/sintel_trailer_480p.mp4";
	private static inline final FACE_SIZE:Float = 210.0;
	private static inline final HALF_FACE:Float = FACE_SIZE * 0.5;
	private static inline final VIDEO_VIEW_WIDTH:Float = 176.0;
	private static inline final VIDEO_VIEW_HEIGHT:Float = 99.0;
	private static inline final PANEL_WIDTH:Float = FACE_SIZE - 12.0;
	private static inline final PANEL_HEIGHT:Float = FACE_SIZE - 12.0;
	private static inline final PANEL_X:Float = -PANEL_WIDTH * 0.5;
	private static inline final PANEL_Y:Float = -PANEL_HEIGHT * 0.5;
	private static inline final PANEL_CENTER_Y:Float = PANEL_Y + PANEL_HEIGHT * 0.5;
	private static inline final BAR_COUNT:Int = 28;
	private static inline final RADIAL_BAR_COUNT:Int = 18;
	private static inline final RADIAL_TILE_COUNT:Int = 40;
	private static inline final WAVE_POINT_COUNT:Int = 26;
	private static inline final HISTORY_COLUMNS:Int = 42;
	private static inline final HISTORY_ROWS:Int = 24;
	private static inline final TOP_GRID_COLUMNS:Int = 12;
	private static inline final TOP_GRID_ROWS:Int = 12;
	private static inline final TOP_GRID_TILE_SIZE:Int = 16;
	private static inline final TOP_GRID_TILE_INSET:Float = 1.0;
	private static inline final BACKGROUND_RING_COUNT:Int = 3;
	private static inline final BACKGROUND_WAVE_X:Float = 34.0;
	private static inline final BACKGROUND_WAVE_Y:Float = 52.0;
	private static inline final BACKGROUND_WAVE_WIDTH:Float = 852.0;
	private static inline final BACKGROUND_WAVE_HEIGHT:Float = 492.0;
	private static inline final SHOW_AUDIO_PERF_DIAGNOSTICS:Bool = true;
	private static inline final AUDIO_PERF_SAMPLE_INTERVAL:Float = 0.5;
	private static inline final WRAPPED_LED_TILE_GLOW_ENABLED:Bool = false;
	private static inline final BAR_WIDTH:Float = 4.4;
	private static inline final BAR_GAP:Float = 1.9;
	private static inline final WRAP_BAR_INSET:Float = 2.2;
	private static inline final WRAP_BAR_GAP:Float = 0.92;
	private static inline final BAR_MAX_HEIGHT:Float = PANEL_HEIGHT - 40.0;
	private static inline final BAR_BASELINE:Float = PANEL_Y + PANEL_HEIGHT - 16.0;
	private static inline final BAR_START_X:Float = PANEL_X + 7.0;
	private static inline final IDLE_ROTATION_X:Float = -0.48;
	private static inline final IDLE_ROTATION_Y:Float = 0.62;
	private static inline final IDLE_DEPTH:Float = 22.0;
	private static inline final MIN_DEPTH:Float = -180.0;
	private static inline final MAX_DEPTH:Float = 210.0;
	private static inline final DRAG_ROTATION_SCALE:Float = 0.0065;
	private static inline final KEY_ROTATION_ACCEL:Float = 4.8;
	private static inline final KEY_DEPTH_ACCEL:Float = 420.0;
	private static inline final AMBIENT_DRIFT_X:Float = -0.08;
	private static inline final AMBIENT_DRIFT_Y:Float = 0.26;
	private static inline final DRIFT_ACCEL:Float = 1.8;
	private static inline final MAX_ROTATION_SPEED:Float = 2.8;
	private static inline final MAX_DEPTH_SPEED:Float = 380.0;
	private static inline final VELOCITY_DAMPING:Float = 0.972;
	private static inline final DEPTH_VELOCITY_DAMPING:Float = 0.9;
	private static inline final TRACK_STALL_FALLBACK_DELAY:Float = 1.25;
	private static inline final TRACK_ANALYSIS_BUILD_BUDGET_MS:Float = 1.8;
	private static inline final TRACK_ANALYSIS_BUILD_FOCUS_BUDGET_MS:Float = 4.5;
	private static inline final TRACK_ANALYSIS_BUILD_MIN_UNITS:Int = 1;
	private static inline final TRACK_ANALYSIS_BUILD_FOCUS_MIN_UNITS:Int = 6;
	private static inline final AA_MODE_FXAA:Int = 0;
	private static inline final AA_MODE_SMAA:Int = 1;
	private static inline final AA_MODE_MSAA:Int = 2;
	private static inline final MEDIA_MODE_VIDEO:Int = 0;
	private static inline final MEDIA_MODE_AUDIO:Int = 1;
	private static inline final FACE_ROLE_FRONT:Int = 0;
	private static inline final FACE_ROLE_HISTORY:Int = 1;
	private static inline final FACE_ROLE_PULSE:Int = 2;
	private static inline final FACE_ROLE_SUPPORT:Int = 3;
	private static inline final FACE_STYLE_PILLARS:Int = 0;
	private static inline final FACE_STYLE_SPECTROGRAM:Int = 1;
	private static inline final FACE_STYLE_RADIAL_BURST:Int = 2;
	private static inline final FACE_STYLE_PULSE_GRID:Int = 3;
	private static inline final FACE_STYLE_WAVE_RIBBON:Int = 4;
	private static inline final FACE_STYLE_ELECTRIC_PLASMA:Int = 5;
	private static inline final FACE_STYLE_RADIAL_TILES:Int = 6;
	private static inline final FACE_STYLE_RADIAL_TILE_GRID:Int = 7;
	private static inline final FACE_STYLE_LED_PANEL:Int = 8;
	private static inline final CUBE_MOTION_MODE_QUIET:Int = 0;
	private static inline final CUBE_MOTION_MODE_SWING:Int = 1;
	private static inline final COLOR_VOID:Int = 0x05070B;
	private static inline final COLOR_GLASS_OUTER:Int = 0x09111A;
	private static inline final COLOR_GLASS_INNER:Int = 0x102030;
	private static inline final COLOR_INDIGO:Int = 0x18253B;
	private static inline final COLOR_CYAN:Int = 0x59E6FF;
	private static inline final COLOR_BLUE:Int = 0x72A7FF;
	private static inline final COLOR_VIOLET:Int = 0x8E6FFF;
	private static inline final COLOR_WHITE:Int = 0xF4FBFF;
	private static inline final COLOR_GOLD:Int = 0xFFC86B;
	private static final NEON_PALETTE:Array<Int> = [
		COLOR_CYAN,
		COLOR_BLUE,
		COLOR_VIOLET,
		0xB7A9FF,
		COLOR_WHITE,
	];
	private static final BACKGROUND_PALETTE:Array<Int> = [
		0x30E1FF,
		0x36F0D0,
		0x5EA9FF,
		0x7B83FF,
		0xA06FFF,
		0xFF74D1,
		0xFF9E79,
		0xFFD56D,
	];
	private static final CUBE_MOTION_LABELS:Array<String> = ["Quiet Orbit", "Music Swings"];
	private static final FXAA_STOPS:Array<FXAAQuality> = [
		FXAAQuality.LOW,
		FXAAQuality.MEDIUM,
		FXAAQuality.HIGH,
		FXAAQuality.ULTRA,
	];
	private static final SMAA_STOPS:Array<SMAAQuality> = [
		SMAAQuality.LOW,
		SMAAQuality.MEDIUM,
		SMAAQuality.HIGH,
		SMAAQuality.ULTRA,
	];
	private static final MSAA_STOPS:Array<Int> = [2, 4, 8, 16];
	private static final MEDIA_MODES:Array<String> = ["Video Cube", "Audio Visualizer"];
	private static final VIDEO_RENDER_PATHS:Array<String> = ["Auto", "Direct YUV", "GPU Composite", "CPU Upload", "Native RGBA"];

	private var aaField:TextField;
	private var aaModeGroup:ComponentGroup<RadioButton>;
	private var aaFxaaRadio:RadioButton;
	private var aaSmaaRadio:RadioButton;
	private var aaMsaaRadio:RadioButton;
	private var aaSlider:Slider;
	private var analysisModeLabel:String = "fallback";
	private var analysisProgressBar:ProgressBar;
	private var analysisProgressField:TextField;
	private var audioCube:Sprite;
	private var audioFallbackTried:Bool = false;
	private var audioHealthSeconds:Float = 0.0;
	private var audioLastObservedPosition:Float = 0.0;
	private var audioReady:Bool = false;
	private var audioTracksPrepared:Bool = false;
	private var audioStatusMessage:String = "";
	private var ready:Bool = false;
	private var statusField:TextField;
	private var instructionField:TextField;
	private var cubeRig:Sprite;
	private var cubeInputPlate:Image;
	private var cubeAura:Image;
	private var cubeFloorGlow:Image;
	private var backgroundHalo:Image;
	private var backgroundWaveLayer:Sprite;
	private var backgroundWaveBackImage:Image;
	private var backgroundWaveFrontImage:Image;
	private var backgroundWaveBackMaterial:ShaderMaterial;
	private var backgroundWaveFrontMaterial:ShaderMaterial;
	private var beatRings:Array<Image> = [];
	private var beatRingLives:Array<Float> = [];
	private var videoCube:Sprite;
	private var videoCaptureTexture:RenderTexture;
	private var videoCaptureTransform:Matrix;
	private var audioFrontFace:Sprite;
	private var audioBackFace:Sprite;
	private var audioRightFace:Sprite;
	private var audioLeftFace:Sprite;
	private var audioTopFace:Sprite;
	private var audioBottomFace:Sprite;
	private var playPauseButton:Button;
	private var audioButton:Button;
	private var motionButton:Button;
	private var modeDropDown:DropDown<String>;
	private var videoRenderPathDropDown:DropDown<String>;
	private var videos:Array<Video> = [];
	private var leadVideo:Video;
	private var videoReady:Bool = false;
	private var videoStatusMessage:String = "";
	private var time:Float = 0.0;
	private var syncAccumulator:Float = 0.0;
	private var stageListenersAttached:Bool = false;
	private var windowRecoveryListenersAttached:Bool = false;
	private var dragging:Bool = false;
	private var activeTouchID:Int = -1;
	private var lastPointerX:Float = 0.0;
	private var lastPointerY:Float = 0.0;
	private var keyStates:Map<Int, Bool> = new Map();
	private var rotationXValue:Float = IDLE_ROTATION_X;
	private var rotationYValue:Float = IDLE_ROTATION_Y;
	private var depthValue:Float = IDLE_DEPTH;
	private var rotationXVelocity:Float = 0.0;
	private var rotationYVelocity:Float = 0.0;
	private var depthVelocity:Float = 0.0;
	private var audioEnabled:Bool = true;
	private var muted:Bool = false;
	private var inputCooldown:Float = 0.0;
	private var currentModeIndex:Int = MEDIA_MODE_VIDEO;
	private var cubeMotionMode:Int = CUBE_MOTION_MODE_QUIET;
	private var statusMessage:String = "";
	private var fxaaSliderIndex:Int = 0;
	private var smaaSliderIndex:Int = 0;
	private var msaaSliderIndex:Int = 0;
	private var audioPerfSampleElapsed:Float = 0.0;
	private var audioPerfSampleFrames:Int = 0;
	private var audioPerfAverageFps:Float = 0.0;
	private var audioPerfAverageTotalMs:Float = 0.0;
	private var audioPerfAverageVisualStateMs:Float = 0.0;
	private var audioPerfAverageHistoryMs:Float = 0.0;
	private var audioPerfAverageFacesMs:Float = 0.0;
	private var audioPerfAverageHeroMs:Float = 0.0;
	private var audioPerfAverageHealthMs:Float = 0.0;
	private var audioPerfAveragePresentationMs:Float = 0.0;
	private var audioPerfAverageAtmosphereMs:Float = 0.0;
	private var audioPerfAccumulatedTotal:Float = 0.0;
	private var audioPerfAccumulatedVisualState:Float = 0.0;
	private var audioPerfAccumulatedHistory:Float = 0.0;
	private var audioPerfAccumulatedFaces:Float = 0.0;
	private var audioPerfAccumulatedHero:Float = 0.0;
	private var audioPerfAccumulatedHealth:Float = 0.0;
	private var audioPerfAccumulatedPresentation:Float = 0.0;
	private var audioPerfAccumulatedAtmosphere:Float = 0.0;
	private var syncingAAControls:Bool = false;
	private var syncingModeDropDown:Bool = false;
	private var syncingVideoRenderPathDropDown:Bool = false;
	private var observedAntialiasMode:AntialiasMode = null;
	private var musicVoice:AudioVoice;
	private var primaryTrackSound:Sound;
	private var fallbackTrackSound:Sound;
	private var trackSound:Sound;
	private var trackAnalysis:ShowcaseAudioTrackAnalysis;
	private var trackAnalysisBuildJob:ShowcaseAudioTrackAnalysisBuildJob;
	private var trackDuration:Float = 0.0;
	private var trackSourceLabel:String = "";
	private var pendingAudioPlaybackAfterBuild:Bool = false;
	private var pendingAudioPlaybackReset:Bool = false;
	private var faceBars:Array<Array<Image>> = [];
	private var faceCaps:Array<Array<Image>> = [];
	private var faceGlowBars:Array<Array<Image>> = [];
	private var faceTrailBars:Array<Array<Image>> = [];
	private var faceReflections:Array<Array<Image>> = [];
	private var facePeakFlares:Array<Array<Image>> = [];
	private var faceMidBeams:Array<Image> = [];
	private var faceSweepBeams:Array<Image> = [];
	private var faceFrameGlows:Array<Image> = [];
	private var faceShellGlows:Array<Image> = [];
	private var faceBorderLights:Array<Array<Image>> = [];
	private var faceInnerBorderLights:Array<Array<Image>> = [];
	private var faceOrbitHalos:Array<Image> = [];
	private var faceCoreNodes:Array<Image> = [];
	private var faceScanColumns:Array<Image> = [];
	private var faceDiagonalBeamsA:Array<Image> = [];
	private var faceDiagonalBeamsB:Array<Image> = [];
	private var faceMotionScales:Array<Float> = [];
	private var faceOverlayScales:Array<Float> = [];
	private var faceOverlays:Array<Image> = [];
	private var facePulseStrips:Array<Image> = [];
	private var faceBandOffsets:Array<Int> = [];
	private var faceRoles:Array<Int> = [];
	private var faceStyles:Array<Int> = [];
	private var faceAccentColors:Array<Int> = [];
	private var faceTintColors:Array<Int> = [];
	private var faceHistoryCells:Array<Array<Image>> = [];
	private var faceHistoryWriteIndices:Array<Int> = [];
	private var facePulseCells:Array<Array<Image>> = [];
	private var facePulseGlowCells:Array<Array<Image>> = [];
	private var facePulseTileMaps:Array<TileMap> = [];
	private var facePulseTileLayers:Array<TileMapLayer> = [];
	private var facePulseGlowTileMaps:Array<TileMap> = [];
	private var facePulseGlowLayers:Array<TileMapLayer> = [];
	private var facePulseCoreLayers:Array<TileMapLayer> = [];
	private var topGridOffTexture:Texture;
	private var topGridPanelTexture:Texture;
	private var topGridGlowTexture:Texture;
	private var topGridCoreTexture:Texture;
	private var faceWaveFilters:Array<ShowcaseWaveFilter> = [];
	private var faceRibbonSegments:Array<Array<Image>> = [];
	private var faceRibbonDots:Array<Array<Image>> = [];
	private var faceConstellationNodes:Array<Array<Image>> = [];
	private var faceConstellationLinks:Array<Array<Image>> = [];
	private var faceRadialBurstRays:Array<Array<Image>> = [];
	private var faceRadialBurstRings:Array<Image> = [];
	private var faceHeroWaveSegments:Array<Array<Image>> = [];
	private var faceHeroWaveDots:Array<Array<Image>> = [];
	private var faceHeroCoreGlows:Array<Image> = [];
	private var faceHeroCorePulses:Array<Image> = [];
	private var faceHeroHaloOuters:Array<Image> = [];
	private var faceHeroHaloInners:Array<Image> = [];
	private var faceHeroHorizonBeams:Array<Image> = [];
	private var faceHeroCrossBeams:Array<Image> = [];
	private var faceHeroDiagonalAccentsA:Array<Image> = [];
	private var faceHeroDiagonalAccentsB:Array<Image> = [];
	private var faceHeroBeatFlashes:Array<Image> = [];
	private var historyWriteAccumulator:Float = 0.0;
	private var heroWaveSegments:Array<Image> = [];
	private var heroWaveDots:Array<Image> = [];
	private var heroCoreGlow:Image;
	private var heroCorePulse:Image;
	private var heroHaloOuter:Image;
	private var heroHaloInner:Image;
	private var heroHorizonBeam:Image;
	private var heroCrossBeam:Image;
	private var heroDiagonalBeamA:Image;
	private var heroDiagonalBeamB:Image;
	private var heroBeatFlash:Image;
	private var innerCube:Sprite;
	private var innerCubeGlow:Image;
	private var innerCubeCore:Image;
	private var cubeImpactEcho:Sprite;
	private var cubeImpactEchoLife:Float = 0.0;
	private var cubeImpactEchoStrength:Float = 0.0;
	private var analysisBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var visualBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var visualLagBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var visualPeakBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var historyBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var historyPeakBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var pulseBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var pulsePeakBands:Array<Float> = [for (_ in 0...BAR_COUNT) 0.0];
	private var visualLevel:Float = 0.0;
	private var visualPulse:Float = 0.0;
	private var visualBass:Float = 0.0;
	private var visualMid:Float = 0.0;
	private var visualHigh:Float = 0.0;
	private var visualSpark:Float = 0.0;
	private var visualTransient:Float = 0.0;
	private var visualKick:Float = 0.0;
	private var visualOnset:Float = 0.0;
	private var visualActivity:Float = 0.0;
	private var backgroundRhythmPulse:Float = 0.0;
	private var previousRhythmDrive:Float = 0.0;
	private var previousPulseKick:Float = 0.0;
	private var ringCooldown:Float = 0.0;

	public function new(runtime:GraphaxeRuntime)
	{
		super(runtime, "media", "Media Deck", Bundles.media);
	}

	public override function getRequiredBundles():Array<AssetBundleRef>
	{
		return [Bundles.fx];
	}

	public override function buildOnce():Void
	{
		resetLayers();
		setSceneBounds(930.0, 690.0);
		videos = [];
		leadVideo = null;
		cubeAura = null;
		cubeFloorGlow = null;
		cubeInputPlate = null;
		backgroundHalo = null;
		backgroundWaveLayer = null;
		backgroundWaveBackImage = null;
		backgroundWaveFrontImage = null;
		backgroundWaveBackMaterial = null;
		backgroundWaveFrontMaterial = null;
		beatRings = [];
		beatRingLives = [];
		videoCube = null;
		videoCaptureTexture = null;
		videoCaptureTransform = null;
		audioCube = null;
		audioFrontFace = null;
		audioBackFace = null;
		audioRightFace = null;
		audioLeftFace = null;
		audioTopFace = null;
		audioBottomFace = null;
		motionButton = null;
		videoRenderPathDropDown = null;
		ready = false;
		videoReady = false;
		audioReady = false;
		audioTracksPrepared = false;
		audioEnabled = true;
		muted = false;
		pendingAudioPlaybackAfterBuild = false;
		pendingAudioPlaybackReset = false;
		currentModeIndex = MEDIA_MODE_VIDEO;
		cubeMotionMode = CUBE_MOTION_MODE_QUIET;
		statusMessage = "";
		videoStatusMessage = "";
		audioStatusMessage = "";
		applyVideoRenderPathPreference(0);
		analysisModeLabel = "fallback";
		primaryTrackSound = null;
		fallbackTrackSound = null;
		trackSound = null;
		trackAnalysis = null;
		trackAnalysisBuildJob = null;
		trackDuration = 0.0;
		trackSourceLabel = "";
		audioFallbackTried = false;
		audioHealthSeconds = 0.0;
		audioLastObservedPosition = 0.0;
		musicVoice = null;
		faceBars = [];
		faceCaps = [];
		faceGlowBars = [];
		faceTrailBars = [];
		faceReflections = [];
		facePeakFlares = [];
		faceMidBeams = [];
		faceSweepBeams = [];
		faceFrameGlows = [];
		faceShellGlows = [];
		faceBorderLights = [];
		faceInnerBorderLights = [];
		faceOrbitHalos = [];
		faceCoreNodes = [];
		faceScanColumns = [];
		faceDiagonalBeamsA = [];
		faceDiagonalBeamsB = [];
		faceMotionScales = [];
		faceOverlayScales = [];
		faceOverlays = [];
		facePulseStrips = [];
		faceBandOffsets = [];
		faceRoles = [];
		faceStyles = [];
		faceAccentColors = [];
		faceTintColors = [];
		faceHistoryCells = [];
		faceHistoryWriteIndices = [];
		facePulseCells = [];
		facePulseGlowCells = [];
		facePulseTileMaps = [];
		facePulseTileLayers = [];
		facePulseGlowTileMaps = [];
		facePulseGlowLayers = [];
		facePulseCoreLayers = [];
		faceWaveFilters = [];
		faceRibbonSegments = [];
		faceRibbonDots = [];
		faceConstellationNodes = [];
		faceConstellationLinks = [];
		faceRadialBurstRays = [];
		faceRadialBurstRings = [];
		faceHeroWaveSegments = [];
		faceHeroWaveDots = [];
		faceHeroCoreGlows = [];
		faceHeroCorePulses = [];
		faceHeroHaloOuters = [];
		faceHeroHaloInners = [];
		faceHeroHorizonBeams = [];
		faceHeroCrossBeams = [];
		faceHeroDiagonalAccentsA = [];
		faceHeroDiagonalAccentsB = [];
		faceHeroBeatFlashes = [];
		historyWriteAccumulator = 0.0;
		heroWaveSegments = [];
		heroWaveDots = [];
		heroCoreGlow = null;
		heroCorePulse = null;
		heroHaloOuter = null;
		heroHaloInner = null;
		heroHorizonBeam = null;
		heroCrossBeam = null;
		heroDiagonalBeamA = null;
		heroDiagonalBeamB = null;
		heroBeatFlash = null;
		innerCube = null;
		innerCubeGlow = null;
		innerCubeCore = null;
		cubeImpactEcho = null;
		cubeImpactEchoLife = 0.0;
		cubeImpactEchoStrength = 0.0;
		analysisBands = [for (_ in 0...BAR_COUNT) 0.0];
		visualBands = [for (_ in 0...BAR_COUNT) 0.0];
		visualLagBands = [for (_ in 0...BAR_COUNT) 0.0];
		visualPeakBands = [for (_ in 0...BAR_COUNT) 0.0];
		historyBands = [for (_ in 0...BAR_COUNT) 0.0];
		historyPeakBands = [for (_ in 0...BAR_COUNT) 0.0];
		pulseBands = [for (_ in 0...BAR_COUNT) 0.0];
		pulsePeakBands = [for (_ in 0...BAR_COUNT) 0.0];
		visualLevel = 0.0;
		visualPulse = 0.0;
		visualBass = 0.0;
		visualMid = 0.0;
		visualHigh = 0.0;
		visualSpark = 0.0;
		visualTransient = 0.0;
		visualKick = 0.0;
		visualOnset = 0.0;
		visualActivity = 0.0;
		backgroundRhythmPulse = 0.0;
		previousRhythmDrive = 0.0;
		previousPulseKick = 0.0;
		ringCooldown = 0.0;
		keyStates = new Map();

		var backing = ShowcaseAssetTools.solid(930.0, 690.0, COLOR_VOID, 1.0, runtime);
		backing.alpha = 0.82;
		sceneRoot.addChild(backing);

		var title = new TextField(0.0, 36.0, "Media Deck", new TextFormat("_sans", 30, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		var subtitle = new TextField(840.0, 46.0,
			"Switch between a live video cube and an audio-reactive visualizer in the same 3D scene.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		subtitle.x = 20.0;
		subtitle.y = 56.0;
		subtitle.wordWrap = true;
		hudRoot.addChild(subtitle);

		var sceneSurface = ShowcaseAssetTools.solid(SCENE_SURFACE_WIDTH, SCENE_SURFACE_HEIGHT, 0x070B12, 1.0, runtime);
		sceneSurface.x = 20.0;
		sceneSurface.y = 124.0;
		sceneSurface.alpha = 0.94;
		sceneRoot.addChild(sceneSurface);

		var footerRule = ShowcaseAssetTools.solid(SCENE_SURFACE_WIDTH, 1.0, 0x304B62, 1.0, runtime);
		footerRule.x = 20.0;
		footerRule.y = 520.0;
		footerRule.alpha = 0.52;
		hudRoot.addChild(footerRule);

		var controlsPanel = new Sprite();
		controlsPanel.x = 636.0;
		controlsPanel.y = 20.0;
		hudRoot.addChild(controlsPanel);

		var controlsBacking = ShowcaseAssetTools.solid(270.0, 420.0, 0x0A1520, 1.0, runtime);
		controlsBacking.alpha = 0.94;
		controlsPanel.addChild(controlsBacking);

		var controlsTopEdge = ShowcaseAssetTools.solid(270.0, 2.0, COLOR_CYAN, 1.0, runtime);
		controlsTopEdge.alpha = 0.55;
		controlsPanel.addChild(controlsTopEdge);

		var controlsAccent = ShowcaseAssetTools.solid(72.0, 2.0, mixColor(COLOR_VIOLET, COLOR_CYAN, 0.32), 1.0, runtime);
		controlsAccent.x = 18.0;
		controlsAccent.y = 28.0;
		controlsAccent.alpha = 0.8;
		controlsPanel.addChild(controlsAccent);

		var controlsTitle = new TextField(0.0, 18.0, "Controls", new TextFormat("_sans", 11, 0xEAF6FF, Align.LEFT, Align.CENTER));
		controlsTitle.autoSize = TextFieldAutoSize.LEFT;
		controlsTitle.x = 18.0;
		controlsTitle.y = 8.0;
		controlsPanel.addChild(controlsTitle);

		instructionField = new TextField(234.0, 72.0, "",
			new TextFormat("_sans", 12, 0xD8EEF9, Align.LEFT, Align.TOP));
		instructionField.x = 18.0;
		instructionField.y = 32.0;
		instructionField.wordWrap = true;
		controlsPanel.addChild(instructionField);

		var modeTitle = new TextField(0.0, 16.0, "Media Mode", new TextFormat("_sans", 11, 0xEAF6FF, Align.LEFT, Align.CENTER));
		modeTitle.autoSize = TextFieldAutoSize.LEFT;
		modeTitle.x = 18.0;
		modeTitle.y = 108.0;
		controlsPanel.addChild(modeTitle);

		modeDropDown = applyShowcaseTheme(new DropDown<String>(new DataProvider(MEDIA_MODES.copy())));
		modeDropDown.setSize(234.0, 38.0);
		modeDropDown.x = 18.0;
		modeDropDown.y = 128.0;
		modeDropDown.selectedIndex = MEDIA_MODE_VIDEO;
		modeDropDown.addEventListener(Event.CHANGE, onModeChanged);
		controlsPanel.addChild(modeDropDown);

		var videoPathTitle = new TextField(0.0, 16.0, "Video Render Path", new TextFormat("_sans", 11, 0xEAF6FF, Align.LEFT, Align.CENTER));
		videoPathTitle.autoSize = TextFieldAutoSize.LEFT;
		videoPathTitle.x = 18.0;
		videoPathTitle.y = 174.0;
		controlsPanel.addChild(videoPathTitle);

		videoRenderPathDropDown = applyShowcaseTheme(new DropDown<String>(new DataProvider(VIDEO_RENDER_PATHS.copy())));
		videoRenderPathDropDown.setSize(234.0, 38.0);
		videoRenderPathDropDown.x = 18.0;
		videoRenderPathDropDown.y = 194.0;
		videoRenderPathDropDown.maxVisibleItems = VIDEO_RENDER_PATHS.length;
		videoRenderPathDropDown.selectedIndex = resolveVideoRenderPathIndex();
		videoRenderPathDropDown.addEventListener(Event.CHANGE, onVideoRenderPathChanged);
		controlsPanel.addChild(videoRenderPathDropDown);

		analysisProgressField = new TextField(234.0, 16.0, "", new TextFormat("_sans", 11, 0xA8C4D8, Align.LEFT, Align.TOP));
		analysisProgressField.x = 18.0;
		analysisProgressField.y = 240.0;
		analysisProgressField.visible = false;
		controlsPanel.addChild(analysisProgressField);

		analysisProgressBar = applyShowcaseTheme(new ProgressBar(gx.ui.Orientation.HORIZONTAL));
		analysisProgressBar.x = 18.0;
		analysisProgressBar.y = 260.0;
		analysisProgressBar.setSize(234.0, 14.0);
		analysisProgressBar.minimum = 0.0;
		analysisProgressBar.maximum = 100.0;
		analysisProgressBar.value = 0.0;
		analysisProgressBar.visible = false;
		controlsPanel.addChild(analysisProgressBar);

		var aaTitle = new TextField(0.0, 16.0, "Antialiasing", new TextFormat("_sans", 11, 0xEAF6FF, Align.LEFT, Align.CENTER));
		aaTitle.autoSize = TextFieldAutoSize.LEFT;
		aaTitle.x = 18.0;
		aaTitle.y = 286.0;
		controlsPanel.addChild(aaTitle);

		aaModeGroup = new ComponentGroup<RadioButton>();
		aaModeGroup.allowDeselect = false;
		aaModeGroup.requireSelection = true;
		aaModeGroup.addEventListener(Event.CHANGE, onAaModeChanged);

		aaFxaaRadio = createAARadio("FXAA", 18.0, 306.0);
		aaFxaaRadio.group = aaModeGroup;
		controlsPanel.addChild(aaFxaaRadio);

		aaSmaaRadio = createAARadio("SMAA", 96.0, 306.0);
		aaSmaaRadio.group = aaModeGroup;
		controlsPanel.addChild(aaSmaaRadio);

		aaMsaaRadio = createAARadio("MSAA", 174.0, 306.0);
		aaMsaaRadio.group = aaModeGroup;
		controlsPanel.addChild(aaMsaaRadio);

		aaSlider = applyShowcaseTheme(new Slider(gx.ui.Orientation.HORIZONTAL));
		aaSlider.x = 18.0;
		aaSlider.y = 340.0;
		aaSlider.setSize(234.0, 24.0);
		aaSlider.addEventListener(Event.CHANGE, onAaSliderChanged);
		controlsPanel.addChild(aaSlider);

		aaField = new TextField(234.0, 48.0, "", new TextFormat("_sans", 11, 0xA8C4D8, Align.LEFT, Align.TOP));
		aaField.x = 18.0;
		aaField.y = 366.0;
		aaField.wordWrap = true;
		controlsPanel.addChild(aaField);

		updateAACopy();
		updateInstructionCopy();
		updateAnalysisProgressUI();

		buildAudioAtmosphere();

		cubeAura = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		cubeAura.x = 154.0;
		cubeAura.y = 116.0;
		cubeAura.width = 600.0;
		cubeAura.height = 404.0;
		cubeAura.alpha = 0.24;
		cubeAura.blendMode = BlendMode.ADD;
		cubeAura.interactive = false;
		sceneRoot.addChild(cubeAura);

		cubeFloorGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		cubeFloorGlow.x = 226.0;
		cubeFloorGlow.y = 434.0;
		cubeFloorGlow.width = 456.0;
		cubeFloorGlow.height = 92.0;
		cubeFloorGlow.alpha = 0.10;
		cubeFloorGlow.blendMode = BlendMode.ADD;
		cubeFloorGlow.interactive = false;
		sceneRoot.addChild(cubeFloorGlow);

		cubeImpactEcho = createGhostCube(FACE_SIZE + 34.0, mixColor(COLOR_CYAN, COLOR_VIOLET, 0.42), 0.16);
		cubeImpactEcho.x = 454.0;
		cubeImpactEcho.y = 318.0;
		cubeImpactEcho.z = depthValue - 40.0;
		cubeImpactEcho.focalLength = 1250.0;
		cubeImpactEcho.alpha = 0.0;
		cubeImpactEcho.visible = false;
		sceneRoot.addChild(cubeImpactEcho);

		cubeInputPlate = ShowcaseAssetTools.solid(380.0, 380.0, COLOR_VOID, 1.0, runtime);
		cubeInputPlate.x = 454.0 - 190.0;
		cubeInputPlate.y = 318.0 - 190.0;
		cubeInputPlate.alpha = 0.001;
		cubeInputPlate.interactive = true;
		cubeInputPlate.cursor = CursorStyle.MOVE;

		cubeRig = new Sprite();
		cubeRig.x = 454.0;
		cubeRig.y = 318.0;
		cubeRig.focalLength = 1250.0;
		cubeRig.cursor = CursorStyle.MOVE;
		cubeRig.rotationX = rotationXValue;
		cubeRig.rotationY = rotationYValue;
		cubeRig.z = depthValue;
		cubeRig.scaleZ = 1.0;
		sceneRoot.addChild(cubeRig);
		sceneRoot.addChild(cubeInputPlate);

		videoCube = new Sprite();
		cubeRig.addChild(videoCube);

		audioCube = new Sprite();
		cubeRig.addChild(audioCube);

		buildVideoCube();
		buildAudioCube();
		cubeInputPlate.addEventListener(MouseEvent.MOUSE_DOWN, onSurfaceMouseDown);
		cubeInputPlate.addEventListener(MouseEvent.MOUSE_WHEEL, onSurfaceMouseWheel);
		cubeInputPlate.addEventListener(TouchEvent.TOUCH, onSurfaceTouch);
		cubeRig.addEventListener(MouseEvent.MOUSE_DOWN, onSurfaceMouseDown);
		cubeRig.addEventListener(MouseEvent.MOUSE_WHEEL, onSurfaceMouseWheel);
		cubeRig.addEventListener(TouchEvent.TOUCH, onSurfaceTouch);

		playPauseButton = applyShowcaseTheme(new Button("Pause"));
		playPauseButton.setSize(110.0, 38.0);
		playPauseButton.x = 148.0;
		playPauseButton.y = 530.0;
		playPauseButton.addEventListener(Event.TRIGGERED, onPlayPauseTriggered);
		hudRoot.addChild(playPauseButton);

		var restartButton = applyShowcaseTheme(new Button("Restart"));
		restartButton.setSize(110.0, 38.0);
		restartButton.x = 274.0;
		restartButton.y = 530.0;
		restartButton.addEventListener(Event.TRIGGERED, onRestartTriggered);
		hudRoot.addChild(restartButton);

		audioButton = applyShowcaseTheme(new Button("Audio Off"));
		audioButton.setSize(110.0, 38.0);
		audioButton.x = 400.0;
		audioButton.y = 530.0;
		audioButton.addEventListener(Event.TRIGGERED, onAudioTriggered);
		hudRoot.addChild(audioButton);

		var frontButton = applyShowcaseTheme(new Button("Front"));
		frontButton.setSize(110.0, 38.0);
		frontButton.x = 526.0;
		frontButton.y = 530.0;
		frontButton.addEventListener(Event.TRIGGERED, function(_)
		{
			snapTo(0.0, 0.0, 10.0);
		});
		hudRoot.addChild(frontButton);

		var isoButton = applyShowcaseTheme(new Button("Iso"));
		isoButton.setSize(110.0, 38.0);
		isoButton.x = 652.0;
		isoButton.y = 530.0;
		isoButton.addEventListener(Event.TRIGGERED, function(_)
		{
			snapTo(IDLE_ROTATION_X, IDLE_ROTATION_Y, IDLE_DEPTH);
		});
		hudRoot.addChild(isoButton);

		motionButton = applyShowcaseTheme(new Button(""));
		motionButton.setSize(110.0, 38.0);
		motionButton.x = 778.0;
		motionButton.y = 530.0;
		motionButton.addEventListener(Event.TRIGGERED, onMotionModeTriggered);
		hudRoot.addChild(motionButton);
		updateMotionButtonLabel();
		motionButton.visible = false;
		motionButton.enabled = false;

		statusField = new TextField(890.0, 78.0, "", new TextFormat("_sans", 13, 0xEAF6FF, Align.LEFT, Align.TOP));
		statusField.x = 20.0;
		statusField.y = 606.0;
		statusField.wordWrap = true;
		hudRoot.addChild(statusField);

		root.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		root.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);

		try
		{
			for (video in videos)
			{
				video.load(VIDEO_PATH);
			}
			videoReady = videos.length > 0;
			ready = videoReady;
			updateVideoAudioState();
		}
		catch (error:Dynamic)
		{
			ready = false;
			videoReady = false;
			videoStatusMessage = "Video unavailable: " + Std.string(error);
		}

		ready = videoReady || audioReady;
		setMediaMode(MEDIA_MODE_VIDEO);
		updateTransportLabels();
	}

	public override function activate():Void
	{
		super.activate();
		attachStageListeners();
		attachWindowRecoveryListeners();
		if (root.stage != null && playPauseButton != null)
		{
			root.stage.focus = playPauseButton;
		}
		syncActiveModePlayback(false);
	}

	public override function deactivate():Void
	{
		detachWindowRecoveryListeners();
		detachStageListeners();
		endDrag();
		pauseVideoPlayback();
		pauseAudioPlayback();
		updateTransportLabels();
		super.deactivate();
	}

	public override function dispose():Void
	{
		detachWindowRecoveryListeners();
		detachStageListeners();
		endDrag();
		root.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		root.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
		if (aaModeGroup != null)
		{
			aaModeGroup.removeEventListener(Event.CHANGE, onAaModeChanged);
		}
		if (modeDropDown != null)
		{
			modeDropDown.removeEventListener(Event.CHANGE, onModeChanged);
		}
		if (videoRenderPathDropDown != null)
		{
			videoRenderPathDropDown.removeEventListener(Event.CHANGE, onVideoRenderPathChanged);
		}
		if (cubeRig != null)
		{
			cubeRig.removeEventListener(MouseEvent.MOUSE_DOWN, onSurfaceMouseDown);
			cubeRig.removeEventListener(MouseEvent.MOUSE_WHEEL, onSurfaceMouseWheel);
			cubeRig.removeEventListener(TouchEvent.TOUCH, onSurfaceTouch);
		}
		if (cubeInputPlate != null)
		{
			cubeInputPlate.removeEventListener(MouseEvent.MOUSE_DOWN, onSurfaceMouseDown);
			cubeInputPlate.removeEventListener(MouseEvent.MOUSE_WHEEL, onSurfaceMouseWheel);
			cubeInputPlate.removeEventListener(TouchEvent.TOUCH, onSurfaceTouch);
		}
		for (video in videos)
		{
			video.close();
		}
		if (videoCaptureTexture != null)
		{
			videoCaptureTexture.dispose();
			videoCaptureTexture = null;
		}
		if (musicVoice != null)
		{
			musicVoice.stop();
			musicVoice = null;
		}
		if (topGridPanelTexture != null)
		{
			topGridPanelTexture.dispose();
			topGridPanelTexture = null;
		}
		if (topGridOffTexture != null)
		{
			topGridOffTexture.dispose();
			topGridOffTexture = null;
		}
		if (topGridGlowTexture != null)
		{
			topGridGlowTexture.dispose();
			topGridGlowTexture = null;
		}
		if (topGridCoreTexture != null)
		{
			topGridCoreTexture.dispose();
			topGridCoreTexture = null;
		}
		super.dispose();
	}

	public override function update(dt:Float):Void
	{
		time += dt;
		syncAccumulator += dt;
		if (inputCooldown > 0.0) inputCooldown -= dt;
		pumpTrackAnalysisBuild();

		updateKeyboardMotion(dt);
		updateCubeMotion(dt);
		if (isAudioMode())
		{
			var perfTotalStart = 0.0;
			var perfSectionStart = 0.0;
			var perfVisualStateDuration = 0.0;
			var perfHistoryDuration = 0.0;
			var perfFacesDuration = 0.0;
			var perfHeroDuration = 0.0;
			var perfHealthDuration = 0.0;
			var perfPresentationDuration = 0.0;
			var perfAtmosphereDuration = 0.0;
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				perfTotalStart = haxe.Timer.stamp();
				perfSectionStart = perfTotalStart;
			}
			updateVisualState(dt);
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfVisualStateDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateHistoryFaces(dt);
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfHistoryDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateFaceVisuals();
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfFacesDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateHeroVisualizer();
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfHeroDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateAudioHealth(dt);
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfHealthDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateAudioCubePresentation();
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfPresentationDuration = perfNow - perfSectionStart;
				perfSectionStart = perfNow;
			}
			updateAudioAtmosphere(dt);
			if (SHOW_AUDIO_PERF_DIAGNOSTICS)
			{
				var perfNow = haxe.Timer.stamp();
				perfAtmosphereDuration = perfNow - perfSectionStart;
				recordAudioPerfSample(dt, perfNow - perfTotalStart, perfVisualStateDuration, perfHistoryDuration, perfFacesDuration, perfHeroDuration,
					perfHealthDuration, perfPresentationDuration, perfAtmosphereDuration);
			}
		}
		else
		{
			if (videoReady && leadVideo != null && videoCaptureTexture != null)
			{
				updateSharedVideoTexture();
			}
			syncVideoFollowers();
			cubeAura.rotation += dt * 0.03;
			cubeAura.alpha = 0.28 + Math.sin(time * 0.8) * 0.05;
			cubeFloorGlow.alpha = 0.12 + Math.sin(time * 1.3) * 0.03;
			if (backgroundHalo != null)
			{
				backgroundHalo.alpha = 0.10 + Math.sin(time * 0.45) * 0.02;
				backgroundHalo.scaleX = 1.0;
				backgroundHalo.scaleY = 1.0;
			}
			cubeAura.scaleX = 1.0;
			cubeAura.scaleY = 1.0;
			cubeFloorGlow.scaleX = 1.0;
			cubeFloorGlow.scaleY = 1.0;
			cubeRig.x = 454.0;
			cubeRig.y = 318.0;
			cubeRig.scaleX = 1.0;
			cubeRig.scaleY = 1.0;
			cubeRig.scaleZ = 1.0;
			cubeRig.rotationZ = 0.0;
			cubeRig.z = depthValue;
			if (innerCube != null)
			{
				innerCube.rotationX = 0.0;
				innerCube.rotationY = 0.0;
				innerCube.rotationZ = 0.0;
				innerCube.scaleX = 0.58;
				innerCube.scaleY = 0.58;
				innerCube.scaleZ = 0.58;
			}
			if (cubeImpactEcho != null)
			{
				cubeImpactEcho.alpha = 0.0;
				cubeImpactEcho.visible = false;
				cubeImpactEchoLife = 0.0;
			}
			updateBackgroundWave(false);
			resetAudioFaceTransforms();
		}

		var antialiasMode = sceneAntialiasMode;
		if (!AntialiasModeTools.equals(observedAntialiasMode, antialiasMode))
		{
			updateAACopy();
		}

		updateStatusText(antialiasMode);
		updateTelemetry(antialiasMode);
	}

	private function buildVideoCube():Void
	{
		buildSharedVideoSurface();

		var front = createVideoFace(0x70F0E1, 0x70F0E1, 0.10, 0.0);
		front.z = HALF_FACE;
		videoCube.addChild(front);

		var back = createVideoFace(0x9CD7FF, 0x24435A, 0.14, 0.18);
		back.z = -HALF_FACE;
		back.rotationY = Math.PI;
		videoCube.addChild(back);

		var right = createVideoFace(0xFFB55D, 0xFFB55D, 0.16, 0.14);
		right.x = HALF_FACE;
		right.rotationY = Math.PI * 0.5;
		videoCube.addChild(right);

		var left = createVideoFace(0x6FB8E8, 0x22405A, 0.12, 0.26);
		left.x = -HALF_FACE;
		left.rotationY = -Math.PI * 0.5;
		videoCube.addChild(left);

		var top = createVideoFace(0x8BC1FF, 0x8BC1FF, 0.12, 0.24);
		top.y = -HALF_FACE;
		top.rotationX = Math.PI * 0.5;
		videoCube.addChild(top);

		var bottom = createVideoFace(0xFF9067, 0x6B2B14, 0.16, 0.32);
		bottom.y = HALF_FACE;
		bottom.rotationX = -Math.PI * 0.5;
		videoCube.addChild(bottom);
	}

	private function buildSharedVideoSurface():Void
	{
		if (leadVideo != null && videoCaptureTexture != null) return;

		var sharedVideo = new Video(VIDEO_VIEW_WIDTH, VIDEO_VIEW_HEIGHT);
		sharedVideo.x = -1200.0;
		sharedVideo.y = -1200.0;
		sharedVideo.loop = true;
		sharedVideo.muted = !audioEnabled;
		sharedVideo.volume = audioEnabled ? 0.68 : 0.0;
		sharedVideo.smoothing = true;
		sharedVideo.interactive = false;
		sceneRoot.addChild(sharedVideo);

		leadVideo = sharedVideo;
		videos.push(sharedVideo);
		videoCaptureTexture = runtime.createRenderTexture(VIDEO_VIEW_WIDTH, VIDEO_VIEW_HEIGHT, true, false, 1.0);
		videoCaptureTransform = new Matrix();
	}

	private function buildAudioAtmosphere():Void
	{
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);

		backgroundHalo = new Image(glowTexture);
		backgroundHalo.x = 34.0;
		backgroundHalo.y = 34.0;
		backgroundHalo.width = 852.0;
		backgroundHalo.height = 540.0;
		backgroundHalo.alpha = 0.10;
		backgroundHalo.blendMode = BlendMode.ADD;
		backgroundHalo.interactive = false;
		sceneRoot.addChild(backgroundHalo);

		backgroundWaveLayer = new Sprite();
		backgroundWaveLayer.interactive = false;
		backgroundWaveLayer.alpha = 0.0;
		backgroundWaveLayer.visible = false;
		sceneRoot.addChild(backgroundWaveLayer);

		backgroundWaveBackImage = createAtmosphereLayer(0.0);
		backgroundWaveFrontImage = createAtmosphereLayer(1.0);
		backgroundWaveLayer.addChild(backgroundWaveBackImage);
		backgroundWaveLayer.addChild(backgroundWaveFrontImage);
		backgroundWaveBackMaterial = backgroundWaveBackImage.useShaderEffect(new ShowcaseAtmosphereEffect("showcase.media.atmosphere"));
		backgroundWaveFrontMaterial = backgroundWaveFrontImage.useShaderEffect(new ShowcaseAtmosphereEffect("showcase.media.atmosphere"));

		for (_ in 0...BACKGROUND_RING_COUNT)
		{
			var ring = new Image(glowTexture);
			ring.width = 260.0;
			ring.height = 260.0;
			ring.x = 454.0 - ring.width * 0.5;
			ring.y = 306.0 - ring.height * 0.5;
			ring.alpha = 0.0;
			ring.blendMode = BlendMode.ADD;
			ring.interactive = false;
			ring.visible = false;
			sceneRoot.addChild(ring);
			beatRings.push(ring);
			beatRingLives.push(0.0);
		}
	}

	private function buildInnerCube():Void
	{
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);
		innerCube = new Sprite();
		innerCube.scaleX = 0.58;
		innerCube.scaleY = 0.58;
		innerCube.scaleZ = 0.58;
		audioCube.addChild(innerCube);

		var front = createInnerFace(0x6DF4FF, 0x09141F, 0.18);
		front.z = HALF_FACE;
		innerCube.addChild(front);

		var right = createInnerFace(0x8B73FF, 0x09111C, 0.12);
		right.x = HALF_FACE;
		right.rotationY = Math.PI * 0.5;
		innerCube.addChild(right);

		var top = createInnerFace(0xF4FBFF, 0x0B1520, 0.10);
		top.y = -HALF_FACE;
		top.rotationX = Math.PI * 0.5;
		innerCube.addChild(top);

		var coreGlow = new Image(glowTexture);
		coreGlow.width = 140.0;
		coreGlow.height = 140.0;
		coreGlow.x = -70.0;
		coreGlow.y = -70.0;
		coreGlow.alpha = 0.16;
		coreGlow.blendMode = BlendMode.ADD;
		coreGlow.interactive = false;
		innerCube.addChild(coreGlow);
		innerCubeGlow = coreGlow;

		var core = new Image(glowTexture);
		core.width = 54.0;
		core.height = 54.0;
		core.x = -27.0;
		core.y = -27.0;
		core.alpha = 0.22;
		core.blendMode = BlendMode.ADD;
		core.interactive = false;
		innerCube.addChild(core);
		innerCubeCore = core;
	}

	private function createAtmosphereLayer(variant:Float):Image
	{
		var layer = new Image(Texture.sharedWhitePixel());
		layer.width = BACKGROUND_WAVE_WIDTH;
		layer.height = BACKGROUND_WAVE_HEIGHT;
		layer.pivotX = BACKGROUND_WAVE_WIDTH * 0.5;
		layer.pivotY = BACKGROUND_WAVE_HEIGHT * 0.5;
		layer.x = BACKGROUND_WAVE_X + BACKGROUND_WAVE_WIDTH * 0.5;
		layer.y = BACKGROUND_WAVE_Y + BACKGROUND_WAVE_HEIGHT * 0.5;
		layer.alpha = 0.0;
		layer.visible = false;
		layer.blendMode = BlendMode.ADD;
		layer.interactive = false;
		layer.color = COLOR_WHITE;
		layer.textureSmoothing = gx.textures.TextureSmoothing.BILINEAR;
		layer.scaleX = variant <= 0.0 ? 1.02 : 1.0;
		layer.scaleY = variant <= 0.0 ? 1.04 : 1.0;
		return layer;
	}

	private function updateAtmosphereLayer(image:Image, material:ShaderMaterial, variant:Float, alpha:Float, scaleX:Float, scaleY:Float, yOffset:Float,
		level:Float, bass:Float, kick:Float, onset:Float, high:Float, rhythm:Float, colorA:Int, colorB:Int, colorC:Int):Void
	{
		if (image == null || material == null) return;

		image.visible = alpha > 0.002;
		image.alpha = alpha;
		image.scaleX = scaleX;
		image.scaleY = scaleY;
		image.x = BACKGROUND_WAVE_X + BACKGROUND_WAVE_WIDTH * 0.5;
		image.y = BACKGROUND_WAVE_Y + BACKGROUND_WAVE_HEIGHT * 0.5 + yOffset;

		material.setUniform1("u_time", time);
		material.setUniform1("u_level", level);
		material.setUniform1("u_bass", bass);
		material.setUniform1("u_kick", kick);
		material.setUniform1("u_onset", onset);
		material.setUniform1("u_high", high);
		material.setUniform1("u_rhythm", rhythm);
		material.setUniform1("u_variant", variant);
		material.setUniform1("u_aspect", BACKGROUND_WAVE_WIDTH / BACKGROUND_WAVE_HEIGHT);
		setShaderColorUniform(material, "u_colorA", colorA);
		setShaderColorUniform(material, "u_colorB", colorB);
		setShaderColorUniform(material, "u_colorC", colorC);
	}

	private function createVideoFace(accent:Int, tint:Int, tintAlpha:Float, grayscale:Float):Sprite
	{
		var face = createBaseFace(accent, 0x08131D, 0x102334);

		var video = new Image(videoCaptureTexture);
		video.width = VIDEO_VIEW_WIDTH;
		video.height = VIDEO_VIEW_HEIGHT;
		video.x = -VIDEO_VIEW_WIDTH * 0.5;
		video.y = -VIDEO_VIEW_HEIGHT * 0.5 - 8.0;
		if (grayscale > 0.0)
		{
			video.filter = ColorMatrixFilter.grayscale(grayscale);
		}
		face.addChild(video);

		var glass = ShowcaseAssetTools.solid(VIDEO_VIEW_WIDTH, VIDEO_VIEW_HEIGHT, tint, 1.0, runtime);
		glass.x = video.x;
		glass.y = video.y;
		glass.alpha = tintAlpha;
		face.addChild(glass);

		var statusBar = ShowcaseAssetTools.solid(88.0, 10.0, accent, 1.0, runtime);
		statusBar.x = -44.0;
		statusBar.y = 66.0;
		statusBar.alpha = 0.22;
		face.addChild(statusBar);
		return face;
	}

	private function updateSharedVideoTexture():Void
	{
		if (leadVideo == null || videoCaptureTexture == null) return;
		if (videoCaptureTransform == null) videoCaptureTransform = new Matrix();
		videoCaptureTransform.identity();
		videoCaptureTransform.tx = -leadVideo.x;
		videoCaptureTransform.ty = -leadVideo.y;
		videoCaptureTexture.draw(leadVideo, videoCaptureTransform, 1.0, true, 0x000000, 0.0);
	}

	private function buildAudioCube():Void
	{
		audioFrontFace = createVisualizerFace(COLOR_CYAN, mixColor(COLOR_CYAN, COLOR_BLUE, 0.22), 0.18, 0, 1.26, 1.28, 0.00, FACE_ROLE_FRONT, FACE_STYLE_LED_PANEL, false);
		audioFrontFace.z = HALF_FACE;
		audioCube.addChild(audioFrontFace);

		audioRightFace = createVisualizerFace(COLOR_CYAN, mixColor(COLOR_CYAN, COLOR_BLUE, 0.22), 0.18, 0, 1.26, 1.28, 0.00, FACE_ROLE_FRONT, FACE_STYLE_LED_PANEL, false);
		audioRightFace.x = HALF_FACE;
		audioRightFace.rotationY = Math.PI * 0.5;
		audioCube.addChild(audioRightFace);

		audioBackFace = createVisualizerFace(COLOR_CYAN, mixColor(COLOR_CYAN, COLOR_BLUE, 0.22), 0.18, 0, 1.26, 1.28, 0.00, FACE_ROLE_FRONT, FACE_STYLE_LED_PANEL, false);
		audioBackFace.z = -HALF_FACE;
		audioBackFace.rotationY = Math.PI;
		audioCube.addChild(audioBackFace);

		audioLeftFace = createVisualizerFace(COLOR_CYAN, mixColor(COLOR_CYAN, COLOR_BLUE, 0.22), 0.18, 0, 1.26, 1.28, 0.00, FACE_ROLE_FRONT, FACE_STYLE_LED_PANEL, false);
		audioLeftFace.x = -HALF_FACE;
		audioLeftFace.rotationY = -Math.PI * 0.5;
		audioCube.addChild(audioLeftFace);

		audioTopFace = createVisualizerFace(mixColor(COLOR_CYAN, COLOR_WHITE, 0.30), mixColor(COLOR_BLUE, COLOR_WHITE, 0.10), 0.16, 12, 1.04, 1.00, 0.64, FACE_ROLE_PULSE, FACE_STYLE_LED_PANEL, false);
		audioTopFace.y = -HALF_FACE;
		audioTopFace.rotationX = Math.PI * 0.5;
		audioCube.addChild(audioTopFace);

		audioBottomFace = createVisualizerFace(mixColor(COLOR_BLUE, COLOR_VIOLET, 0.44), mixColor(COLOR_VIOLET, COLOR_WHITE, 0.10), 0.16, 12, 1.04, 1.00, 0.80, FACE_ROLE_SUPPORT, FACE_STYLE_LED_PANEL, false);
		audioBottomFace.y = HALF_FACE;
		audioBottomFace.rotationX = -Math.PI * 0.5;
		audioCube.addChild(audioBottomFace);
	}

	private function createVisualizerFace(accent:Int, tint:Int, tintAlpha:Float, bandOffset:Int, motionScale:Float, overlayScale:Float, paletteShift:Float, role:Int, style:Int, hero:Bool):Sprite
	{
		var shellGlowRefs:Array<Image> = [];
		var borderLightsLocal:Array<Image> = [];
		var innerBorderLightsLocal:Array<Image> = [];
		var face = createAudioBaseFace(accent, tint, shellGlowRefs, borderLightsLocal, innerBorderLightsLocal);
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);
		var gridTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay);
		var isLedPanelFace = style == FACE_STYLE_LED_PANEL;
		var isWrappedPillarFace = style == FACE_STYLE_PILLARS && role == FACE_ROLE_FRONT;
		var isMinimalRadialFace = style == FACE_STYLE_RADIAL_BURST || style == FACE_STYLE_RADIAL_TILES || style == FACE_STYLE_RADIAL_TILE_GRID || isLedPanelFace;
		var roleScreenColor = switch (role)
		{
			case FACE_ROLE_HISTORY: 0x02050B;
			case FACE_ROLE_PULSE: 0x03070F;
			case FACE_ROLE_SUPPORT: 0x040811;
			default: 0x03060D;
		};
		var surface = new Sprite();
		surface.clipRect = new Rectangle(PANEL_X, PANEL_Y, PANEL_WIDTH, PANEL_HEIGHT);
		face.addChild(surface);
		var content = new Sprite();
		surface.addChild(content);
		var waveFilter = style == FACE_STYLE_SPECTROGRAM || style == FACE_STYLE_PULSE_GRID ? new ShowcaseWaveFilter() : null;
		if (waveFilter != null)
		{
			// Keep the filter capture size fixed so animated bar/beam sizes don't churn scratch render textures.
			stabilizeFilteredContainer(content, PANEL_X, PANEL_Y, PANEL_WIDTH, PANEL_HEIGHT);
			waveFilter.strength = style == FACE_STYLE_SPECTROGRAM ? 0.18 : 0.12;
			content.filter = style == FACE_STYLE_SPECTROGRAM
				? new FilterChain([waveFilter, new GlowFilter(mixColor(COLOR_VIOLET, COLOR_CYAN, 0.18), 0.42, 5.0, 5.0, 0.9), new BlurFilter(0.25, 0.25)])
				: new FilterChain([waveFilter, new GlowFilter(mixColor(COLOR_BLUE, COLOR_WHITE, 0.18), 0.34, 4.0, 4.0, 0.82)]);
		}

		var screen = ShowcaseAssetTools.solid(PANEL_WIDTH, PANEL_HEIGHT, roleScreenColor, 1.0, runtime);
		screen.x = PANEL_X;
		screen.y = PANEL_Y;
		screen.alpha = isWrappedPillarFace ? 0.70 : hero ? 0.78 : style == FACE_STYLE_SPECTROGRAM ? 0.72 : isMinimalRadialFace ? 0.78 : style == FACE_STYLE_PULSE_GRID ? 0.68 : 0.64;
		content.addChild(screen);

		var glow = new Image(glowTexture);
		glow.x = PANEL_X - 26.0;
		glow.y = PANEL_Y - 20.0;
		glow.width = PANEL_WIDTH + 52.0;
		glow.height = PANEL_HEIGHT + 40.0;
		glow.color = tint;
		glow.alpha = isWrappedPillarFace || isMinimalRadialFace ? 0.0 : tintAlpha * (hero ? 1.5 : 1.28);
		glow.blendMode = BlendMode.ADD;
		glow.interactive = false;
		content.addChild(glow);

		var frameGlow = new Image(glowTexture);
		frameGlow.width = PANEL_WIDTH + (hero ? 44.0 : 30.0);
		frameGlow.height = PANEL_HEIGHT + (hero ? 44.0 : 30.0);
		frameGlow.x = -frameGlow.width * 0.5;
		frameGlow.y = PANEL_Y + PANEL_HEIGHT * 0.5 - frameGlow.height * 0.5;
		frameGlow.color = role == FACE_ROLE_HISTORY
			? mixColor(COLOR_VIOLET, COLOR_CYAN, 0.22)
			: role == FACE_ROLE_PULSE ? mixColor(COLOR_BLUE, COLOR_WHITE, 0.16) : mixColor(accent, tint, hero ? 0.12 : 0.24);
		frameGlow.alpha = isWrappedPillarFace ? 0.03 : isMinimalRadialFace ? 0.05 : hero ? 0.18 : role == FACE_ROLE_HISTORY ? 0.12 : role == FACE_ROLE_PULSE ? 0.14 : 0.09;
		frameGlow.blendMode = BlendMode.ADD;
		frameGlow.interactive = false;
		content.addChild(frameGlow);

		var orbitHalo = new Image(glowTexture);
		orbitHalo.width = hero ? 118.0 : 88.0;
		orbitHalo.height = orbitHalo.width;
		orbitHalo.x = -orbitHalo.width * 0.5;
		orbitHalo.y = PANEL_Y + PANEL_HEIGHT * 0.5 - orbitHalo.height * 0.5;
		orbitHalo.color = role == FACE_ROLE_FRONT
			? mixColor(COLOR_CYAN, COLOR_VIOLET, 0.34)
			: role == FACE_ROLE_HISTORY ? mixColor(COLOR_VIOLET, COLOR_WHITE, 0.10) : mixColor(accent, COLOR_WHITE, 0.10);
		orbitHalo.alpha = isWrappedPillarFace || isMinimalRadialFace ? 0.0 : hero ? 0.14 : role == FACE_ROLE_HISTORY ? 0.08 : role == FACE_ROLE_PULSE ? 0.10 : 0.05;
		orbitHalo.blendMode = BlendMode.ADD;
		orbitHalo.interactive = false;
		content.addChild(orbitHalo);

		var coreNode = new Image(glowTexture);
		coreNode.width = hero ? 24.0 : 18.0;
		coreNode.height = coreNode.width;
		coreNode.x = -coreNode.width * 0.5;
		coreNode.y = PANEL_CENTER_Y - coreNode.height * 0.5;
		coreNode.color = mixColor(COLOR_WHITE, accent, 0.16);
		coreNode.alpha = isWrappedPillarFace || isMinimalRadialFace ? 0.0 : hero ? 0.18 : role == FACE_ROLE_HISTORY ? 0.10 : role == FACE_ROLE_PULSE ? 0.12 : 0.07;
		coreNode.blendMode = BlendMode.ADD;
		coreNode.interactive = false;
		content.addChild(coreNode);

		var grid = new Image(gridTexture);
		grid.x = PANEL_X;
		grid.y = PANEL_Y;
		grid.width = PANEL_WIDTH;
		grid.height = PANEL_HEIGHT;
		grid.color = role == FACE_ROLE_HISTORY
			? mixColor(COLOR_VIOLET, COLOR_BLUE, 0.34)
			: role == FACE_ROLE_PULSE ? mixColor(COLOR_BLUE, COLOR_WHITE, 0.20) : mixColor(accent, COLOR_WHITE, hero ? 0.34 : 0.20);
		grid.alpha = isWrappedPillarFace
			? 0.0
			: isLedPanelFace
				? 0.0
			: style == FACE_STYLE_RADIAL_TILE_GRID
				? 0.18
				: isMinimalRadialFace ? 0.0 : hero ? 0.08 : style == FACE_STYLE_SPECTROGRAM ? 0.10 : style == FACE_STYLE_PULSE_GRID ? 0.12 : style == FACE_STYLE_RADIAL_BURST ? 0.06 : style == FACE_STYLE_WAVE_RIBBON ? 0.04 : 0.03;
		grid.blendMode = BlendMode.ADD;
		grid.interactive = false;
		content.addChild(grid);

		var topRule = ShowcaseAssetTools.solid(PANEL_WIDTH - 16.0, 2.0, accent, 1.0, runtime);
		topRule.x = PANEL_X + 8.0;
		topRule.y = PANEL_Y + 10.0;
		topRule.alpha = isWrappedPillarFace || isLedPanelFace ? 0.0 : role == FACE_ROLE_FRONT ? 0.06 : 0.0;
		topRule.blendMode = BlendMode.ADD;
		content.addChild(topRule);

		var guideTop = ShowcaseAssetTools.solid(PANEL_WIDTH - 24.0, 1.0, accent, 1.0, runtime);
		guideTop.x = PANEL_X + 12.0;
		guideTop.y = PANEL_Y + 34.0;
		guideTop.alpha = 0.0;
		content.addChild(guideTop);

		var guideMid = ShowcaseAssetTools.solid(PANEL_WIDTH - 24.0, 1.0, accent, 1.0, runtime);
		guideMid.x = PANEL_X + 12.0;
		guideMid.y = PANEL_Y + 54.0;
		guideMid.alpha = 0.0;
		content.addChild(guideMid);

		var guideLow = ShowcaseAssetTools.solid(PANEL_WIDTH - 24.0, 1.0, accent, 1.0, runtime);
		guideLow.x = PANEL_X + 12.0;
		guideLow.y = PANEL_Y + 74.0;
		guideLow.alpha = 0.0;
		content.addChild(guideLow);

		var baseline = ShowcaseAssetTools.solid(PANEL_WIDTH - 20.0, 2.0, accent, 1.0, runtime);
		baseline.x = PANEL_X + 10.0;
		baseline.y = BAR_BASELINE + 1.0;
		baseline.alpha = isWrappedPillarFace || isLedPanelFace ? 0.0 : role == FACE_ROLE_FRONT ? 0.22 : 0.0;
		baseline.blendMode = BlendMode.ADD;
		content.addChild(baseline);

		var heroWaveSegmentsLocal:Array<Image> = [];
		var heroWaveDotsLocal:Array<Image> = [];
		var heroCoreGlowLocal:Image = null;
		var heroCorePulseLocal:Image = null;
		var heroHaloOuterLocal:Image = null;
		var heroHaloInnerLocal:Image = null;
		var heroHorizonBeamLocal:Image = null;
		var heroCrossBeamLocal:Image = null;
		var heroDiagonalAccentALocal:Image = null;
		var heroDiagonalAccentBLocal:Image = null;
		var heroBeatFlashLocal:Image = null;

		if (hero && !isWrappedPillarFace)
		{
			var halo = new Image(glowTexture);
			halo.width = 144.0;
			halo.height = 144.0;
			halo.x = -72.0;
			halo.y = PANEL_Y + 6.0;
			halo.color = mixColor(COLOR_CYAN, COLOR_VIOLET, 0.38);
			halo.alpha = 0.14;
			halo.blendMode = BlendMode.ADD;
			halo.interactive = false;
			content.addChild(halo);
			heroHaloOuter = halo;
			heroHaloOuterLocal = halo;

			var innerHalo = new Image(glowTexture);
			innerHalo.width = 84.0;
			innerHalo.height = 84.0;
			innerHalo.x = -42.0;
			innerHalo.y = PANEL_Y + 36.0;
			innerHalo.color = COLOR_WHITE;
			innerHalo.alpha = 0.08;
			innerHalo.blendMode = BlendMode.ADD;
			innerHalo.interactive = false;
			content.addChild(innerHalo);
			heroHaloInner = innerHalo;
			heroHaloInnerLocal = innerHalo;
		}

		var midBeam = ShowcaseAssetTools.solid(72.0, 4.0, 0xF4FBFF, 1.0, runtime);
		midBeam.x = -36.0;
		midBeam.y = PANEL_CENTER_Y - 2.0;
		midBeam.alpha = isWrappedPillarFace ? 0.0 : hero ? 0.18 : 0.12;
		midBeam.blendMode = BlendMode.ADD;
		content.addChild(midBeam);

		var sweepBeam = new Image(glowTexture);
		sweepBeam.width = PANEL_WIDTH - 24.0;
		sweepBeam.height = 12.0;
		sweepBeam.x = PANEL_X + 12.0;
		sweepBeam.y = PANEL_Y + 34.0;
		sweepBeam.color = mixColor(accent, COLOR_WHITE, role == FACE_ROLE_HISTORY ? 0.10 : 0.18);
		sweepBeam.alpha = 0.0;
		sweepBeam.blendMode = BlendMode.ADD;
		sweepBeam.interactive = false;
		content.addChild(sweepBeam);

		var scanColumn = new Image(glowTexture);
		scanColumn.width = hero ? 18.0 : 12.0;
		scanColumn.height = PANEL_HEIGHT - 8.0;
		scanColumn.x = PANEL_X + 18.0;
		scanColumn.y = PANEL_Y + 4.0;
		scanColumn.color = mixColor(accent, COLOR_WHITE, 0.10);
		scanColumn.alpha = 0.0;
		scanColumn.blendMode = BlendMode.ADD;
		scanColumn.interactive = false;
		content.addChild(scanColumn);

		var diagonalBeamA = ShowcaseAssetTools.solid(hero ? 110.0 : 82.0, hero ? 4.0 : 3.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		diagonalBeamA.x = -diagonalBeamA.width * 0.5;
		diagonalBeamA.y = PANEL_CENTER_Y;
		diagonalBeamA.rotation = -0.68;
		diagonalBeamA.alpha = 0.0;
		diagonalBeamA.blendMode = BlendMode.ADD;
		content.addChild(diagonalBeamA);

		var diagonalBeamB = ShowcaseAssetTools.solid(hero ? 110.0 : 82.0, hero ? 4.0 : 3.0, mixColor(tint, COLOR_WHITE, 0.06), 1.0, runtime);
		diagonalBeamB.x = -diagonalBeamB.width * 0.5;
		diagonalBeamB.y = PANEL_CENTER_Y;
		diagonalBeamB.rotation = 0.68;
		diagonalBeamB.alpha = 0.0;
		diagonalBeamB.blendMode = BlendMode.ADD;
		content.addChild(diagonalBeamB);

		var bars:Array<Image> = [];
		var glowBars:Array<Image> = [];
		var trailBars:Array<Image> = [];
		var reflections:Array<Image> = [];
		var caps:Array<Image> = [];
		var peakFlares:Array<Image> = [];
		var wrapInset = isWrappedPillarFace ? WRAP_BAR_INSET : 0.0;
		var columnGap = isWrappedPillarFace ? WRAP_BAR_GAP : BAR_GAP;
		var columnWidth = isWrappedPillarFace
			? (PANEL_WIDTH - wrapInset * 2.0 - columnGap * (BAR_COUNT - 1.0)) / BAR_COUNT
			: BAR_WIDTH;
		var columnSpan = columnWidth * BAR_COUNT + columnGap * (BAR_COUNT - 1.0);
		var columnStartX = PANEL_X + (PANEL_WIDTH - columnSpan) * 0.5;
		for (index in 0...BAR_COUNT)
		{
			var bandT = BAR_COUNT <= 1 ? 0.0 : index / (BAR_COUNT - 1.0);
			var barColor = role == FACE_ROLE_FRONT ? sampleBandColor(bandT) : sampleNeonColor(bandT + paletteShift);
			var barX = columnStartX + index * (columnWidth + columnGap);
			var visualWidth = columnWidth;
			var columnCenterX = barX + visualWidth * 0.5;

			var trail = new Image(glowTexture);
			trail.width = visualWidth + 7.0;
			trail.height = 12.0;
			trail.x = columnCenterX - trail.width * 0.5;
			trail.y = BAR_BASELINE - 12.0;
			trail.color = barColor;
			trail.alpha = 0.0;
			trail.blendMode = BlendMode.ADD;
			trail.interactive = false;
			content.addChild(trail);
			trailBars.push(trail);

			var glowBar = new Image(glowTexture);
			glowBar.width = visualWidth + 14.0;
			glowBar.height = 22.0;
			glowBar.x = columnCenterX - glowBar.width * 0.5;
			glowBar.y = BAR_BASELINE - 18.0;
			glowBar.color = barColor;
			glowBar.alpha = 0.0;
			glowBar.blendMode = BlendMode.ADD;
			glowBar.interactive = false;
			content.addChild(glowBar);
			glowBars.push(glowBar);

			var bar = new Image(glowTexture);
			bar.width = visualWidth + 2.4;
			bar.height = 12.0;
			bar.x = columnCenterX - bar.width * 0.5;
			bar.y = BAR_BASELINE - 10.0;
			bar.color = mixColor(barColor, COLOR_WHITE, 0.14);
			bar.alpha = 0.0;
			bar.blendMode = isWrappedPillarFace ? BlendMode.SCREEN : BlendMode.ADD;
			bar.interactive = false;
			content.addChild(bar);
			bars.push(bar);

			var reflection = new Image(glowTexture);
			reflection.width = visualWidth + 6.0;
			reflection.height = 8.0;
			reflection.x = columnCenterX - reflection.width * 0.5;
			reflection.y = BAR_BASELINE + 2.0;
			reflection.color = barColor;
			reflection.alpha = 0.0;
			reflection.blendMode = isWrappedPillarFace ? BlendMode.SCREEN : BlendMode.ADD;
			reflection.interactive = false;
			content.addChild(reflection);
			reflections.push(reflection);

			var cap = new Image(glowTexture);
			cap.width = Math.max(6.0, visualWidth + 4.0);
			cap.height = 6.0;
			cap.x = columnCenterX - cap.width * 0.5;
			cap.y = bar.y - 4.0;
			cap.color = COLOR_WHITE;
			cap.alpha = 0.0;
			cap.blendMode = isWrappedPillarFace ? BlendMode.SCREEN : BlendMode.ADD;
			cap.interactive = false;
			content.addChild(cap);
			caps.push(cap);

			var peakFlare = new Image(glowTexture);
			peakFlare.width = 20.0;
			peakFlare.height = 14.0;
			peakFlare.x = columnCenterX - peakFlare.width * 0.5;
			peakFlare.y = cap.y - 8.0;
			peakFlare.color = mixColor(barColor, COLOR_WHITE, 0.20);
			peakFlare.alpha = 0.0;
			peakFlare.blendMode = isWrappedPillarFace ? BlendMode.SCREEN : BlendMode.ADD;
			peakFlare.interactive = false;
			content.addChild(peakFlare);
			peakFlares.push(peakFlare);
		}

		if (hero && !isWrappedPillarFace)
		{
			var heroFx = new Sprite();
			stabilizeFilteredContainer(heroFx, PANEL_X, PANEL_Y, PANEL_WIDTH, PANEL_HEIGHT);
			heroFx.filter = new FilterChain([
				new GlowFilter(COLOR_CYAN, 0.84, 7.0, 7.0, 1.08),
				new GlowFilter(COLOR_VIOLET, 0.34, 14.0, 14.0, 0.92),
				new BlurFilter(0.55, 0.55)
			]);
			content.addChild(heroFx);

			var crossBeam = ShowcaseAssetTools.solid(4.0, 92.0, COLOR_WHITE, 1.0, runtime);
			crossBeam.x = -2.0;
			crossBeam.y = PANEL_Y + 18.0;
			crossBeam.alpha = 0.18;
			crossBeam.blendMode = BlendMode.ADD;
			heroFx.addChild(crossBeam);
			heroCrossBeam = crossBeam;
			heroCrossBeamLocal = crossBeam;

			var horizonBeam = ShowcaseAssetTools.solid(124.0, 4.0, COLOR_WHITE, 1.0, runtime);
			horizonBeam.x = -62.0;
			horizonBeam.y = PANEL_CENTER_Y;
			horizonBeam.alpha = 0.16;
			horizonBeam.blendMode = BlendMode.ADD;
			heroFx.addChild(horizonBeam);
			heroHorizonBeam = horizonBeam;
			heroHorizonBeamLocal = horizonBeam;

			var diagonalA = ShowcaseAssetTools.solid(84.0, 3.0, COLOR_CYAN, 1.0, runtime);
			diagonalA.x = -42.0;
			diagonalA.y = PANEL_CENTER_Y - 2.0;
			diagonalA.rotation = -0.64;
			diagonalA.alpha = 0.14;
			diagonalA.blendMode = BlendMode.ADD;
			heroFx.addChild(diagonalA);
			heroDiagonalBeamA = diagonalA;
			heroDiagonalAccentALocal = diagonalA;

			var diagonalB = ShowcaseAssetTools.solid(84.0, 3.0, COLOR_VIOLET, 1.0, runtime);
			diagonalB.x = -42.0;
			diagonalB.y = PANEL_CENTER_Y - 2.0;
			diagonalB.rotation = 0.64;
			diagonalB.alpha = 0.14;
			diagonalB.blendMode = BlendMode.ADD;
			heroFx.addChild(diagonalB);
			heroDiagonalBeamB = diagonalB;
			heroDiagonalAccentBLocal = diagonalB;

			var beatFlash = new Image(glowTexture);
			beatFlash.width = PANEL_WIDTH + 28.0;
			beatFlash.height = 22.0;
			beatFlash.x = PANEL_X - 14.0;
			beatFlash.y = PANEL_CENTER_Y - 12.0;
			beatFlash.color = COLOR_WHITE;
			beatFlash.alpha = 0.0;
			beatFlash.blendMode = BlendMode.ADD;
			beatFlash.interactive = false;
			heroFx.addChild(beatFlash);
			heroBeatFlash = beatFlash;
			heroBeatFlashLocal = beatFlash;

			for (pointIndex in 0...(WAVE_POINT_COUNT - 1))
			{
				var segment = ShowcaseAssetTools.solid(12.0, 3.0, sampleBandColor(pointIndex / (WAVE_POINT_COUNT - 1.0)), 1.0, runtime);
				segment.alpha = 0.0;
				segment.blendMode = BlendMode.ADD;
				heroFx.addChild(segment);
				heroWaveSegments.push(segment);
				heroWaveSegmentsLocal.push(segment);
			}

			for (pointIndex in 0...WAVE_POINT_COUNT)
			{
				var dot = new Image(glowTexture);
				dot.width = 12.0;
				dot.height = 12.0;
				dot.color = sampleBandColor(pointIndex / (WAVE_POINT_COUNT - 1.0));
				dot.alpha = 0.0;
				dot.blendMode = BlendMode.ADD;
				dot.interactive = false;
				heroFx.addChild(dot);
				heroWaveDots.push(dot);
				heroWaveDotsLocal.push(dot);
			}

			var coreGlow = new Image(glowTexture);
			coreGlow.width = 68.0;
			coreGlow.height = 68.0;
			coreGlow.x = -34.0;
			coreGlow.y = PANEL_CENTER_Y - 34.0;
			coreGlow.color = mixColor(COLOR_CYAN, COLOR_WHITE, 0.28);
			coreGlow.alpha = 0.16;
			coreGlow.blendMode = BlendMode.ADD;
			coreGlow.interactive = false;
			heroFx.addChild(coreGlow);
			heroCoreGlow = coreGlow;
			heroCoreGlowLocal = coreGlow;

			var corePulse = new Image(glowTexture);
			corePulse.width = 34.0;
			corePulse.height = 34.0;
			corePulse.x = -17.0;
			corePulse.y = PANEL_CENTER_Y - 17.0;
			corePulse.color = COLOR_WHITE;
			corePulse.alpha = 0.18;
			corePulse.blendMode = BlendMode.ADD;
			corePulse.interactive = false;
			heroFx.addChild(corePulse);
			heroCorePulse = corePulse;
			heroCorePulseLocal = corePulse;
		}

		var pulseStrip = ShowcaseAssetTools.solid(88.0, 10.0, accent, 1.0, runtime);
		pulseStrip.x = -44.0;
		pulseStrip.y = HALF_FACE - 24.0;
		pulseStrip.alpha = 0.0;
		pulseStrip.blendMode = BlendMode.ADD;
		content.addChild(pulseStrip);

		var historyCells:Array<Image> = [];
		var pulseCells:Array<Image> = [];
		var pulseGlowCells:Array<Image> = [];
		var pulseTileMap:TileMap = null;
		var pulseTileLayer:TileMapLayer = null;
		var pulseGlowTileMap:TileMap = null;
		var pulseGlowLayer:TileMapLayer = null;
		var pulseCoreLayer:TileMapLayer = null;
		var ribbonSegments:Array<Image> = [];
		var ribbonDots:Array<Image> = [];
		var constellationNodes:Array<Image> = [];
		var constellationLinks:Array<Image> = [];
		var radialBurstRays:Array<Image> = [];
		var radialBurstRing:Image = null;

		if (style == FACE_STYLE_SPECTROGRAM)
		{
			var historyPadding = 6.0;
			var cellWidth = (PANEL_WIDTH - historyPadding * 2.0) / HISTORY_COLUMNS;
			var cellHeight = (PANEL_HEIGHT - historyPadding * 2.0) / HISTORY_ROWS;
			for (row in 0...HISTORY_ROWS)
			{
				for (column in 0...HISTORY_COLUMNS)
				{
					var cell = ShowcaseAssetTools.solid(cellWidth + 1.0, cellHeight + 1.0, accent, 1.0, runtime);
					cell.x = PANEL_X + historyPadding + column * cellWidth;
					cell.y = PANEL_Y + historyPadding + row * cellHeight;
					cell.alpha = style == FACE_STYLE_RADIAL_TILE_GRID ? 0.18 : 0.0;
					cell.blendMode = BlendMode.NORMAL;
					content.addChild(cell);
					historyCells.push(cell);
				}
			}
		}

		if (style == FACE_STYLE_PULSE_GRID)
		{
			var reactorGlow = new Image(glowTexture);
			reactorGlow.width = 154.0;
			reactorGlow.height = 154.0;
			reactorGlow.x = -77.0;
			reactorGlow.y = PANEL_CENTER_Y - 77.0;
			reactorGlow.color = mixColor(accent, COLOR_WHITE, 0.16);
			reactorGlow.alpha = style == FACE_STYLE_RADIAL_BURST ? 0.28 : 0.22;
			reactorGlow.blendMode = BlendMode.ADD;
			reactorGlow.interactive = false;
			content.addChild(reactorGlow);

			var reactorCore = new Image(glowTexture);
			reactorCore.width = 62.0;
			reactorCore.height = 62.0;
			reactorCore.x = -31.0;
			reactorCore.y = PANEL_CENTER_Y - 31.0;
			reactorCore.color = COLOR_WHITE;
			reactorCore.alpha = style == FACE_STYLE_RADIAL_BURST ? 0.16 : 0.12;
			reactorCore.blendMode = BlendMode.ADD;
			reactorCore.interactive = false;
			content.addChild(reactorCore);
		}

		if (style == FACE_STYLE_PULSE_GRID)
		{
			var gridPadding = 6.0;
			var gap = 2.0;
			var cellWidth = (PANEL_WIDTH - gridPadding * 2.0 - gap * (TOP_GRID_COLUMNS - 1)) / TOP_GRID_COLUMNS;
			var cellHeight = (PANEL_HEIGHT - gridPadding * 2.0 - gap * (TOP_GRID_ROWS - 1)) / TOP_GRID_ROWS;
			for (row in 0...TOP_GRID_ROWS)
			{
				for (column in 0...TOP_GRID_COLUMNS)
				{
					var cell = ShowcaseAssetTools.solid(cellWidth, cellHeight, mixColor(accent, 0xFFFFFF, 0.06), 1.0, runtime);
					cell.x = PANEL_X + gridPadding + column * (cellWidth + gap);
					cell.y = PANEL_Y + gridPadding + row * (cellHeight + gap);
					cell.alpha = 0.0;
					cell.blendMode = BlendMode.NORMAL;
					content.addChild(cell);
					pulseCells.push(cell);
				}
			}
		}
		else if (style == FACE_STYLE_RADIAL_TILE_GRID || style == FACE_STYLE_LED_PANEL)
		{
			var gridPadding = 6.0;
			var boardWidth = PANEL_WIDTH - gridPadding * 2.0;
			var boardHeight = PANEL_HEIGHT - gridPadding * 2.0;
			var boardScaleX = boardWidth / (TOP_GRID_COLUMNS * TOP_GRID_TILE_SIZE);
			var boardScaleY = boardHeight / (TOP_GRID_ROWS * TOP_GRID_TILE_SIZE);
			var offPanelColor = role == FACE_ROLE_FRONT
				? 0x0B1016
				: role == FACE_ROLE_SUPPORT ? 0x100C16 : 0x111726;
			var offTileset = new Tileset();
			offTileset.addTile(0, getTopGridOffTexture());
			var panelTileset = new Tileset();
			panelTileset.addTile(0, getTopGridPanelTexture());
			var glowTileset = new Tileset();
			glowTileset.addTile(0, getTopGridGlowTexture());
			var coreTileset = new Tileset();
			coreTileset.addTile(0, getTopGridCoreTexture());

			pulseTileMap = new TileMap(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, TOP_GRID_COLUMNS, TOP_GRID_ROWS);
			pulseTileMap.renderMode = TileMapRenderMode.SHARED;
			pulseTileMap.x = PANEL_X + gridPadding;
			pulseTileMap.y = PANEL_Y + gridPadding;
			pulseTileMap.scaleX = boardScaleX;
			pulseTileMap.scaleY = boardScaleY;
			pulseTileMap.interactive = false;
			var pulseOffLayer = pulseTileMap.addLayer("panel-off", offTileset);
			pulseOffLayer.fillRect(0, 0, TOP_GRID_COLUMNS, TOP_GRID_ROWS, 0, 0, offPanelColor, role == FACE_ROLE_FRONT ? 0.96 : 0.92);
			pulseTileLayer = pulseTileMap.addLayer("panel-lit", panelTileset);
			pulseTileLayer.fillRect(0, 0, TOP_GRID_COLUMNS, TOP_GRID_ROWS, 0, 0, COLOR_WHITE, 0.0);
			content.addChild(pulseTileMap);

			pulseGlowTileMap = new TileMap(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, TOP_GRID_COLUMNS, TOP_GRID_ROWS);
			pulseGlowTileMap.renderMode = TileMapRenderMode.SHARED;
			pulseGlowTileMap.x = PANEL_X + gridPadding;
			pulseGlowTileMap.y = PANEL_Y + gridPadding;
			pulseGlowTileMap.scaleX = boardScaleX;
			pulseGlowTileMap.scaleY = boardScaleY;
			pulseGlowTileMap.blendMode = BlendMode.ADD;
			pulseGlowTileMap.interactive = false;
			if (role == FACE_ROLE_FRONT && !WRAPPED_LED_TILE_GLOW_ENABLED)
			{
				pulseGlowTileMap.visible = false;
			}
			pulseGlowLayer = pulseGlowTileMap.addLayer("panel-glow", glowTileset);
			pulseGlowLayer.fillRect(0, 0, TOP_GRID_COLUMNS, TOP_GRID_ROWS, 0, 0, accent, 0.0);
			pulseCoreLayer = pulseGlowTileMap.addLayer("panel-core", coreTileset);
			pulseCoreLayer.fillRect(0, 0, TOP_GRID_COLUMNS, TOP_GRID_ROWS, 0, 0, COLOR_WHITE, 0.0);
			content.addChild(pulseGlowTileMap);
		}
		else if (style == FACE_STYLE_RADIAL_BURST || style == FACE_STYLE_RADIAL_TILES)
		{
			radialBurstRing = new Image(glowTexture);
			radialBurstRing.width = style == FACE_STYLE_RADIAL_TILES ? 116.0 : 132.0;
			radialBurstRing.height = radialBurstRing.width;
			radialBurstRing.alignPivot(Align.CENTER, Align.CENTER);
			radialBurstRing.x = 0.0;
			radialBurstRing.y = PANEL_CENTER_Y;
			radialBurstRing.color = mixColor(accent, COLOR_WHITE, style == FACE_STYLE_RADIAL_TILES ? 0.22 : 0.18);
			radialBurstRing.alpha = 0.0;
			radialBurstRing.blendMode = BlendMode.ADD;
			radialBurstRing.interactive = false;
			content.addChild(radialBurstRing);

			var radialCount = style == FACE_STYLE_RADIAL_TILES ? RADIAL_TILE_COUNT : RADIAL_BAR_COUNT;
			for (rayIndex in 0...radialCount)
			{
				var ray = style == FACE_STYLE_RADIAL_TILES
					? ShowcaseAssetTools.solid(10.0, 10.0, mixColor(accent, COLOR_WHITE, 0.18), 1.0, runtime)
					: new Image(glowTexture);
				ray.width = style == FACE_STYLE_RADIAL_TILES ? 10.0 : 44.0;
				ray.height = style == FACE_STYLE_RADIAL_TILES ? 10.0 : 6.0;
				ray.alignPivot(Align.CENTER, Align.CENTER);
				ray.x = 0.0;
				ray.y = PANEL_CENTER_Y;
				ray.rotation = style == FACE_STYLE_RADIAL_TILES ? 0.0 : (Math.PI * 2.0 * rayIndex) / radialCount;
				ray.color = mixColor(accent, COLOR_WHITE, style == FACE_STYLE_RADIAL_TILES ? 0.16 : 0.12);
				ray.alpha = 0.0;
				ray.blendMode = BlendMode.ADD;
				ray.interactive = false;
				content.addChild(ray);
				radialBurstRays.push(ray);
			}
		}
		else if (style == FACE_STYLE_WAVE_RIBBON)
		{
			for (pointIndex in 0...(WAVE_POINT_COUNT - 1))
			{
				var segment = ShowcaseAssetTools.solid(14.0, 3.0, mixColor(sampleBandColor(pointIndex / (WAVE_POINT_COUNT - 1.0)), accent, 0.24), 1.0, runtime);
				segment.alpha = 0.0;
				segment.blendMode = BlendMode.ADD;
				content.addChild(segment);
				ribbonSegments.push(segment);
			}

			for (pointIndex in 0...WAVE_POINT_COUNT)
			{
				var dot = new Image(glowTexture);
				dot.width = 10.0;
				dot.height = 10.0;
				dot.color = mixColor(sampleBandColor(pointIndex / (WAVE_POINT_COUNT - 1.0)), COLOR_WHITE, 0.08);
				dot.alpha = 0.0;
				dot.blendMode = BlendMode.ADD;
				dot.interactive = false;
				content.addChild(dot);
				ribbonDots.push(dot);
			}
		}
		else if (style == FACE_STYLE_ELECTRIC_PLASMA)
		{
			var plasmaLayerCount = 3;
			for (layerIndex in 0...plasmaLayerCount)
			{
				for (pointIndex in 0...(WAVE_POINT_COUNT - 1))
				{
					var segment = ShowcaseAssetTools.solid(16.0, 3.6 - layerIndex * 0.6, mixColor(sampleBandColor(pointIndex / (WAVE_POINT_COUNT - 1.0)), accent, 0.22 + layerIndex * 0.10), 1.0, runtime);
					segment.alpha = 0.0;
					segment.blendMode = BlendMode.ADD;
					content.addChild(segment);
					ribbonSegments.push(segment);
				}
			}
		}

		faceBars.push(bars);
		faceCaps.push(caps);
		faceGlowBars.push(glowBars);
		faceTrailBars.push(trailBars);
		faceReflections.push(reflections);
		facePeakFlares.push(peakFlares);
		faceMidBeams.push(midBeam);
		faceSweepBeams.push(sweepBeam);
		faceFrameGlows.push(frameGlow);
		faceShellGlows.push(shellGlowRefs.length > 0 ? shellGlowRefs[0] : null);
		faceBorderLights.push(borderLightsLocal);
		faceInnerBorderLights.push(innerBorderLightsLocal);
		faceOrbitHalos.push(orbitHalo);
		faceCoreNodes.push(coreNode);
		faceScanColumns.push(scanColumn);
		faceDiagonalBeamsA.push(diagonalBeamA);
		faceDiagonalBeamsB.push(diagonalBeamB);
		faceMotionScales.push(motionScale);
		faceOverlayScales.push(overlayScale);
		faceOverlays.push(glow);
		facePulseStrips.push(pulseStrip);
		faceBandOffsets.push(bandOffset % BAR_COUNT);
		faceRoles.push(role);
		faceStyles.push(style);
		faceAccentColors.push(accent);
		faceTintColors.push(tint);
		faceHistoryCells.push(historyCells);
		faceHistoryWriteIndices.push(0);
		facePulseCells.push(pulseCells);
		facePulseGlowCells.push(pulseGlowCells);
		facePulseTileMaps.push(pulseTileMap);
		facePulseTileLayers.push(pulseTileLayer);
		facePulseGlowTileMaps.push(pulseGlowTileMap);
		facePulseGlowLayers.push(pulseGlowLayer);
		facePulseCoreLayers.push(pulseCoreLayer);
		faceWaveFilters.push(waveFilter);
		faceRibbonSegments.push(ribbonSegments);
		faceRibbonDots.push(ribbonDots);
		faceConstellationNodes.push(constellationNodes);
		faceConstellationLinks.push(constellationLinks);
		faceRadialBurstRays.push(radialBurstRays);
		faceRadialBurstRings.push(radialBurstRing);
		faceHeroWaveSegments.push(heroWaveSegmentsLocal);
		faceHeroWaveDots.push(heroWaveDotsLocal);
		faceHeroCoreGlows.push(heroCoreGlowLocal);
		faceHeroCorePulses.push(heroCorePulseLocal);
		faceHeroHaloOuters.push(heroHaloOuterLocal);
		faceHeroHaloInners.push(heroHaloInnerLocal);
		faceHeroHorizonBeams.push(heroHorizonBeamLocal);
		faceHeroCrossBeams.push(heroCrossBeamLocal);
		faceHeroDiagonalAccentsA.push(heroDiagonalAccentALocal);
		faceHeroDiagonalAccentsB.push(heroDiagonalAccentBLocal);
		faceHeroBeatFlashes.push(heroBeatFlashLocal);

		return face;
	}

	private function addSceneGuideLine(x1:Float, y1:Float, x2:Float, y2:Float, color:Int, alpha:Float):Void
	{
		var dx = x2 - x1;
		var dy = y2 - y1;
		var length = Math.sqrt(dx * dx + dy * dy);
		var line = ShowcaseAssetTools.solid(length, 1.0, color, 1.0, runtime);
		line.x = x1;
		line.y = y1;
		line.rotation = Math.atan2(dy, dx);
		line.alpha = alpha;
		sceneRoot.addChild(line);
	}

	private function stabilizeFilteredContainer(container:Sprite, x:Float, y:Float, width:Float, height:Float):Void
	{
		if (container == null) return;
		container.clipRect = new Rectangle(x, y, width, height);
		var anchor = ShowcaseAssetTools.solid(width, height, COLOR_VOID, 1.0, runtime);
		anchor.x = x;
		anchor.y = y;
		anchor.alpha = 0.0;
		anchor.interactive = false;
		container.addChildAt(anchor, 0);
	}

	private function createAudioBaseFace(accent:Int, tint:Int, shellGlowRefs:Array<Image>, borderLights:Array<Image>, innerBorderLights:Array<Image>):Sprite
	{
		var face = new Sprite();
		face.cullMode = TriangleCulling.BACK;
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);

		var shell = ShowcaseAssetTools.solid(FACE_SIZE, FACE_SIZE, COLOR_GLASS_OUTER, 1.0, runtime);
		shell.x = -HALF_FACE;
		shell.y = -HALF_FACE;
		shell.alpha = 0.14;
		face.addChild(shell);

		var coreGlass = ShowcaseAssetTools.solid(FACE_SIZE - 10.0, FACE_SIZE - 10.0, mixColor(COLOR_GLASS_INNER, tint, 0.08), 1.0, runtime);
		coreGlass.x = -HALF_FACE + 5.0;
		coreGlass.y = -HALF_FACE + 5.0;
		coreGlass.alpha = 0.18;
		face.addChild(coreGlass);

		var shellGlow = new Image(glowTexture);
		shellGlow.width = FACE_SIZE + 32.0;
		shellGlow.height = FACE_SIZE + 32.0;
		shellGlow.x = -shellGlow.width * 0.5;
		shellGlow.y = -shellGlow.height * 0.5;
		shellGlow.color = mixColor(accent, tint, 0.18);
		shellGlow.alpha = 0.10;
		shellGlow.blendMode = BlendMode.SCREEN;
		shellGlow.interactive = false;
		face.addChild(shellGlow);
		shellGlowRefs.push(shellGlow);

		var railTop = ShowcaseAssetTools.solid(FACE_SIZE - 8.0, 3.0, accent, 1.0, runtime);
		railTop.x = -HALF_FACE + 4.0;
		railTop.y = -HALF_FACE + 4.0;
		railTop.alpha = 0.62;
		railTop.blendMode = BlendMode.SCREEN;
		face.addChild(railTop);
		borderLights.push(railTop);

		var railBottom = ShowcaseAssetTools.solid(FACE_SIZE - 8.0, 3.0, accent, 1.0, runtime);
		railBottom.x = railTop.x;
		railBottom.y = HALF_FACE - 7.0;
		railBottom.alpha = 0.58;
		railBottom.blendMode = BlendMode.SCREEN;
		face.addChild(railBottom);
		borderLights.push(railBottom);

		var railLeft = ShowcaseAssetTools.solid(3.0, FACE_SIZE - 8.0, accent, 1.0, runtime);
		railLeft.x = -HALF_FACE + 4.0;
		railLeft.y = -HALF_FACE + 4.0;
		railLeft.alpha = 0.60;
		railLeft.blendMode = BlendMode.SCREEN;
		face.addChild(railLeft);
		borderLights.push(railLeft);

		var railRight = ShowcaseAssetTools.solid(3.0, FACE_SIZE - 8.0, accent, 1.0, runtime);
		railRight.x = HALF_FACE - 7.0;
		railRight.y = railLeft.y;
		railRight.alpha = 0.58;
		railRight.blendMode = BlendMode.SCREEN;
		face.addChild(railRight);
		borderLights.push(railRight);

		var innerRailTop = ShowcaseAssetTools.solid(FACE_SIZE - 28.0, 1.0, mixColor(accent, COLOR_WHITE, 0.18), 1.0, runtime);
		innerRailTop.x = -HALF_FACE + 14.0;
		innerRailTop.y = -HALF_FACE + 14.0;
		innerRailTop.alpha = 0.12;
		innerRailTop.blendMode = BlendMode.LIGHTEN;
		face.addChild(innerRailTop);
		innerBorderLights.push(innerRailTop);

		var innerRailLeft = ShowcaseAssetTools.solid(1.0, FACE_SIZE - 28.0, mixColor(accent, COLOR_WHITE, 0.12), 1.0, runtime);
		innerRailLeft.x = -HALF_FACE + 14.0;
		innerRailLeft.y = -HALF_FACE + 14.0;
		innerRailLeft.alpha = 0.10;
		innerRailLeft.blendMode = BlendMode.LIGHTEN;
		face.addChild(innerRailLeft);
		innerBorderLights.push(innerRailLeft);

		return face;
	}

	private function createBaseFace(accent:Int, outerFill:Int, innerFill:Int):Sprite
	{
		var face = new Sprite();
		// In Graphaxe local 3D, the outward-facing side of these quads is the front side.
		// Back-face culling keeps the cube solid instead of showing the inner panel through.
		face.cullMode = TriangleCulling.BACK;
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);

		var outer = ShowcaseAssetTools.solid(FACE_SIZE, FACE_SIZE, outerFill, 1.0, runtime);
		outer.x = -HALF_FACE;
		outer.y = -HALF_FACE;
		outer.alpha = 0.28;
		face.addChild(outer);

		var inner = ShowcaseAssetTools.solid(FACE_SIZE - 18.0, FACE_SIZE - 18.0, innerFill, 1.0, runtime);
		inner.x = -HALF_FACE + 9.0;
		inner.y = -HALF_FACE + 9.0;
		inner.alpha = 0.24;
		face.addChild(inner);

		var shellGlow = new Image(glowTexture);
		shellGlow.width = FACE_SIZE + 24.0;
		shellGlow.height = FACE_SIZE + 24.0;
		shellGlow.x = -shellGlow.width * 0.5;
		shellGlow.y = -shellGlow.height * 0.5;
		shellGlow.color = mixColor(accent, COLOR_WHITE, 0.12);
		shellGlow.alpha = 0.06;
		shellGlow.blendMode = BlendMode.ADD;
		shellGlow.interactive = false;
		face.addChild(shellGlow);

		var rimTop = ShowcaseAssetTools.solid(FACE_SIZE - 18.0, 2.0, accent, 1.0, runtime);
		rimTop.x = -HALF_FACE + 9.0;
		rimTop.y = -HALF_FACE + 9.0;
		rimTop.alpha = 0.42;
		rimTop.blendMode = BlendMode.ADD;
		face.addChild(rimTop);

		var rimBottom = ShowcaseAssetTools.solid(FACE_SIZE - 18.0, 2.0, accent, 1.0, runtime);
		rimBottom.x = -HALF_FACE + 9.0;
		rimBottom.y = HALF_FACE - 11.0;
		rimBottom.alpha = 0.42;
		rimBottom.blendMode = BlendMode.ADD;
		face.addChild(rimBottom);

		var rimLeft = ShowcaseAssetTools.solid(2.0, FACE_SIZE - 18.0, accent, 1.0, runtime);
		rimLeft.x = -HALF_FACE + 9.0;
		rimLeft.y = -HALF_FACE + 9.0;
		rimLeft.alpha = 0.42;
		rimLeft.blendMode = BlendMode.ADD;
		face.addChild(rimLeft);

		var rimRight = ShowcaseAssetTools.solid(2.0, FACE_SIZE - 18.0, accent, 1.0, runtime);
		rimRight.x = HALF_FACE - 11.0;
		rimRight.y = -HALF_FACE + 9.0;
		rimRight.alpha = 0.42;
		rimRight.blendMode = BlendMode.ADD;
		face.addChild(rimRight);

		var innerTop = ShowcaseAssetTools.solid(FACE_SIZE - 34.0, 1.0, mixColor(accent, COLOR_WHITE, 0.14), 1.0, runtime);
		innerTop.x = -HALF_FACE + 17.0;
		innerTop.y = -HALF_FACE + 17.0;
		innerTop.alpha = 0.18;
		innerTop.blendMode = BlendMode.ADD;
		face.addChild(innerTop);

		var innerLeft = ShowcaseAssetTools.solid(1.0, FACE_SIZE - 34.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		innerLeft.x = -HALF_FACE + 17.0;
		innerLeft.y = -HALF_FACE + 17.0;
		innerLeft.alpha = 0.16;
		innerLeft.blendMode = BlendMode.ADD;
		face.addChild(innerLeft);

		addCornerMarker(face, accent, -HALF_FACE + 26.0, -HALF_FACE + 26.0, 1.0, 1.0);
		addCornerMarker(face, accent, HALF_FACE - 26.0, -HALF_FACE + 26.0, -1.0, 1.0);
		addCornerMarker(face, accent, -HALF_FACE + 26.0, HALF_FACE - 26.0, 1.0, -1.0);
		addCornerMarker(face, accent, HALF_FACE - 26.0, HALF_FACE - 26.0, -1.0, -1.0);

		var strip = ShowcaseAssetTools.solid(96.0, 8.0, accent, 1.0, runtime);
		strip.x = -48.0;
		strip.y = HALF_FACE - 24.0;
		strip.alpha = 0.10;
		strip.blendMode = BlendMode.ADD;
		face.addChild(strip);

		return face;
	}

	private function createGhostCube(size:Float, accent:Int, alpha:Float):Sprite
	{
		var ghost = new Sprite();

		var front = createGhostFace(size, accent, alpha);
		front.z = size * 0.5;
		ghost.addChild(front);

		var right = createGhostFace(size, mixColor(accent, 0xFFFFFF, 0.10), alpha * 0.92);
		right.x = size * 0.5;
		right.rotationY = Math.PI * 0.5;
		ghost.addChild(right);

		var top = createGhostFace(size, mixColor(accent, 0xFFFFFF, 0.18), alpha * 0.86);
		top.y = -size * 0.5;
		top.rotationX = Math.PI * 0.5;
		ghost.addChild(top);

		return ghost;
	}

	private function createGhostFace(size:Float, accent:Int, alpha:Float):Sprite
	{
		var face = new Sprite();
		face.cullMode = TriangleCulling.BACK;

		var border = 10.0;
		var top = ShowcaseAssetTools.solid(size - border * 2.0, 2.0, accent, 1.0, runtime);
		top.x = -size * 0.5 + border;
		top.y = -size * 0.5 + border;
		top.alpha = alpha;
		top.blendMode = BlendMode.ADD;
		face.addChild(top);

		var bottom = ShowcaseAssetTools.solid(size - border * 2.0, 2.0, accent, 1.0, runtime);
		bottom.x = top.x;
		bottom.y = size * 0.5 - border - 2.0;
		bottom.alpha = alpha;
		bottom.blendMode = BlendMode.ADD;
		face.addChild(bottom);

		var left = ShowcaseAssetTools.solid(2.0, size - border * 2.0, accent, 1.0, runtime);
		left.x = -size * 0.5 + border;
		left.y = -size * 0.5 + border;
		left.alpha = alpha;
		left.blendMode = BlendMode.ADD;
		face.addChild(left);

		var right = ShowcaseAssetTools.solid(2.0, size - border * 2.0, accent, 1.0, runtime);
		right.x = size * 0.5 - border - 2.0;
		right.y = left.y;
		right.alpha = alpha;
		right.blendMode = BlendMode.ADD;
		face.addChild(right);

		return face;
	}

	private function createInnerFace(accent:Int, fill:Int, alpha:Float):Sprite
	{
		var face = new Sprite();
		face.cullMode = TriangleCulling.BACK;
		var glowTexture = ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow);

		var outer = ShowcaseAssetTools.solid(FACE_SIZE, FACE_SIZE, fill, 1.0, runtime);
		outer.x = -HALF_FACE;
		outer.y = -HALF_FACE;
		outer.alpha = 0.18;
		face.addChild(outer);

		var glow = ShowcaseAssetTools.solid(FACE_SIZE - 22.0, FACE_SIZE - 22.0, accent, 1.0, runtime);
		glow.x = -HALF_FACE + 11.0;
		glow.y = -HALF_FACE + 11.0;
		glow.alpha = alpha * 0.74;
		glow.blendMode = BlendMode.ADD;
		face.addChild(glow);

		var shellGlow = new Image(glowTexture);
		shellGlow.width = FACE_SIZE - 14.0;
		shellGlow.height = FACE_SIZE - 14.0;
		shellGlow.x = -shellGlow.width * 0.5;
		shellGlow.y = -shellGlow.height * 0.5;
		shellGlow.color = mixColor(accent, COLOR_WHITE, 0.16);
		shellGlow.alpha = alpha * 0.36;
		shellGlow.blendMode = BlendMode.ADD;
		shellGlow.interactive = false;
		face.addChild(shellGlow);

		var topRule = ShowcaseAssetTools.solid(FACE_SIZE - 34.0, 1.0, mixColor(accent, COLOR_WHITE, 0.18), 1.0, runtime);
		topRule.x = -HALF_FACE + 17.0;
		topRule.y = -HALF_FACE + 18.0;
		topRule.alpha = alpha * 1.2;
		topRule.blendMode = BlendMode.ADD;
		face.addChild(topRule);

		var midRule = ShowcaseAssetTools.solid(FACE_SIZE - 34.0, 2.0, mixColor(accent, COLOR_WHITE, 0.22), 1.0, runtime);
		midRule.x = -HALF_FACE + 17.0;
		midRule.y = -2.0;
		midRule.alpha = alpha * 1.4;
		midRule.blendMode = BlendMode.ADD;
		face.addChild(midRule);

		var sideRule = ShowcaseAssetTools.solid(1.0, FACE_SIZE - 34.0, mixColor(accent, COLOR_WHITE, 0.12), 1.0, runtime);
		sideRule.x = -HALF_FACE + 18.0;
		sideRule.y = -HALF_FACE + 17.0;
		sideRule.alpha = alpha * 0.94;
		sideRule.blendMode = BlendMode.ADD;
		face.addChild(sideRule);

		var innerFrameTop = ShowcaseAssetTools.solid(FACE_SIZE - 54.0, 1.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		innerFrameTop.x = -HALF_FACE + 27.0;
		innerFrameTop.y = -HALF_FACE + 36.0;
		innerFrameTop.alpha = alpha * 0.8;
		innerFrameTop.blendMode = BlendMode.ADD;
		face.addChild(innerFrameTop);

		var innerFrameBottom = ShowcaseAssetTools.solid(FACE_SIZE - 54.0, 1.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		innerFrameBottom.x = innerFrameTop.x;
		innerFrameBottom.y = HALF_FACE - 37.0;
		innerFrameBottom.alpha = alpha * 0.7;
		innerFrameBottom.blendMode = BlendMode.ADD;
		face.addChild(innerFrameBottom);

		var verticalCore = ShowcaseAssetTools.solid(2.0, 68.0, mixColor(accent, COLOR_WHITE, 0.18), 1.0, runtime);
		verticalCore.x = -1.0;
		verticalCore.y = -34.0;
		verticalCore.alpha = alpha * 1.18;
		verticalCore.blendMode = BlendMode.ADD;
		face.addChild(verticalCore);

		var horizontalCore = ShowcaseAssetTools.solid(68.0, 2.0, mixColor(accent, COLOR_WHITE, 0.18), 1.0, runtime);
		horizontalCore.x = -34.0;
		horizontalCore.y = -1.0;
		horizontalCore.alpha = alpha * 1.10;
		horizontalCore.blendMode = BlendMode.ADD;
		face.addChild(horizontalCore);

		var diagonalA = ShowcaseAssetTools.solid(78.0, 1.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		diagonalA.x = -39.0;
		diagonalA.y = -1.0;
		diagonalA.rotation = -0.62;
		diagonalA.alpha = alpha * 0.82;
		diagonalA.blendMode = BlendMode.ADD;
		face.addChild(diagonalA);

		var diagonalB = ShowcaseAssetTools.solid(78.0, 1.0, mixColor(accent, COLOR_WHITE, 0.10), 1.0, runtime);
		diagonalB.x = -39.0;
		diagonalB.y = -1.0;
		diagonalB.rotation = 0.62;
		diagonalB.alpha = alpha * 0.82;
		diagonalB.blendMode = BlendMode.ADD;
		face.addChild(diagonalB);

		var coreNode = new Image(glowTexture);
		coreNode.width = 34.0;
		coreNode.height = 34.0;
		coreNode.x = -17.0;
		coreNode.y = -17.0;
		coreNode.color = mixColor(accent, COLOR_WHITE, 0.24);
		coreNode.alpha = alpha * 1.08;
		coreNode.blendMode = BlendMode.ADD;
		coreNode.interactive = false;
		face.addChild(coreNode);

		return face;
	}

	private function attachStageListeners():Void
	{
		if (stageListenersAttached || root.stage == null) return;
		root.stage.addEventListener(MouseEvent.MOUSE_MOVE, onStageMouseMove);
		root.stage.addEventListener(MouseEvent.MOUSE_UP, onStageMouseUp);
		root.stage.addEventListener(TouchEvent.TOUCH, onStageTouch);
		stageListenersAttached = true;
	}

	private function detachStageListeners():Void
	{
		if (!stageListenersAttached || root.stage == null) return;
		root.stage.removeEventListener(MouseEvent.MOUSE_MOVE, onStageMouseMove);
		root.stage.removeEventListener(MouseEvent.MOUSE_UP, onStageMouseUp);
		root.stage.removeEventListener(TouchEvent.TOUCH, onStageTouch);
		stageListenersAttached = false;
	}

	private function attachWindowRecoveryListeners():Void
	{
		if (windowRecoveryListenersAttached || runtime == null || runtime.window == null) return;
		runtime.window.addEventListener(Event.ACTIVATE, onWindowRecoveryActivate);
		runtime.window.addEventListener(Event.FOCUS_IN, onWindowRecoveryActivate);
		windowRecoveryListenersAttached = true;
	}

	private function detachWindowRecoveryListeners():Void
	{
		if (!windowRecoveryListenersAttached || runtime == null || runtime.window == null) return;
		runtime.window.removeEventListener(Event.ACTIVATE, onWindowRecoveryActivate);
		runtime.window.removeEventListener(Event.FOCUS_IN, onWindowRecoveryActivate);
		windowRecoveryListenersAttached = false;
	}

	private function onWindowRecoveryActivate(_):Void
	{
		if (!root.visible || runtime == null || runtime.audio == null) return;
		#if (cpp || hl)
		AudioEngine.requestAutoRecovery(runtime.audio, leadVideo != null ? leadVideo.nativeVideo : null);
		#else
		AudioEngine.requestAutoRecovery(runtime.audio);
		#end
	}

	private function onSurfaceMouseDown(event:Event):Void
	{
		var mouseEvent:MouseEvent = cast event;
		if (mouseEvent.button != 0) return;
		beginDrag(mouseEvent.globalX, mouseEvent.globalY, -1);
		if (root.stage != null && playPauseButton != null)
		{
			root.stage.focus = playPauseButton;
		}
		mouseEvent.stopPropagation();
	}

	private function onSurfaceMouseWheel(event:Event):Void
	{
		var wheelEvent:MouseEvent = cast event;
		depthVelocity = clamp(depthVelocity + -wheelEvent.deltaY * 44.0, -MAX_DEPTH_SPEED, MAX_DEPTH_SPEED);
		inputCooldown = 4.0;
		wheelEvent.stopPropagation();
	}

	private function onSurfaceTouch(event:Event):Void
	{
		var touchEvent:TouchEvent = cast event;
		var began = touchEvent.getTouch(null, TouchPhase.BEGAN);
		if (began != null)
		{
			beginDrag(began.globalX, began.globalY, began.id);
			if (root.stage != null && playPauseButton != null)
			{
				root.stage.focus = playPauseButton;
			}
			touchEvent.stopPropagation();
		}
	}

	private function onStageMouseMove(event:Event):Void
	{
		if (!dragging || activeTouchID >= 0) return;
		var mouseEvent:MouseEvent = cast event;
		applyDrag(mouseEvent.globalX, mouseEvent.globalY);
	}

	private function onStageMouseUp(event:Event):Void
	{
		if (!dragging || activeTouchID >= 0) return;
		var mouseEvent:MouseEvent = cast event;
		if (mouseEvent.button == 0)
		{
			endDrag();
		}
	}

	private function onStageTouch(event:Event):Void
	{
		if (activeTouchID < 0) return;
		var touchEvent:TouchEvent = cast event;
		var moved = touchEvent.getTouch(null, TouchPhase.MOVED, activeTouchID);
		if (moved != null)
		{
			applyDrag(moved.globalX, moved.globalY);
		}

		var stationary = touchEvent.getTouch(null, TouchPhase.STATIONARY, activeTouchID);
		if (stationary != null)
		{
			lastPointerX = stationary.globalX;
			lastPointerY = stationary.globalY;
		}

		var ended = touchEvent.getTouch(null, TouchPhase.ENDED, activeTouchID);
		if (ended == null) ended = touchEvent.getTouch(null, TouchPhase.CANCELLED, activeTouchID);
		if (ended != null)
		{
			endDrag();
		}
	}

	private function beginDrag(globalX:Float, globalY:Float, touchID:Int):Void
	{
		dragging = true;
		activeTouchID = touchID;
		lastPointerX = globalX;
		lastPointerY = globalY;
		inputCooldown = 4.0;
	}

	private function applyDrag(globalX:Float, globalY:Float):Void
	{
		var dx = globalX - lastPointerX;
		var dy = globalY - lastPointerY;
		lastPointerX = globalX;
		lastPointerY = globalY;
		rotationYValue = normalizeAngle(rotationYValue + dx * DRAG_ROTATION_SCALE);
		rotationXValue = clamp(rotationXValue - dy * DRAG_ROTATION_SCALE, -1.15, 1.15);
		rotationYVelocity = clamp(dx * DRAG_ROTATION_SCALE * 36.0, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
		rotationXVelocity = clamp(-dy * DRAG_ROTATION_SCALE * 36.0, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
		inputCooldown = 4.0;
	}

	private function endDrag():Void
	{
		dragging = false;
		activeTouchID = -1;
	}

	private function onPlayPauseTriggered(_):Void
	{
		if (isVideoMode())
		{
			if (!videoReady || leadVideo == null) return;
			if (leadVideo.isPlaying) pauseVideoPlayback();
			else resumeVideoPlayback(false);
		}
		else
		{
			ensureAudioTrackPrepared();
			if (trackSound == null) return;
			if (musicVoice == null) startPlayback(false);
			else if (musicVoice.isPlaying) musicVoice.pause();
			else startPlayback(false);
		}
		updateTransportLabels();
	}

	private function onRestartTriggered(_):Void
	{
		if (isVideoMode())
		{
			if (!videoReady) return;
			resumeVideoPlayback(true);
		}
		else
		{
			ensureAudioTrackPrepared();
			if (trackSound == null) return;
			startPlayback(true);
		}
		updateTransportLabels();
	}

	private function onAudioTriggered(_):Void
	{
		if (isVideoMode())
		{
			if (!videoReady || leadVideo == null) return;
			audioEnabled = !audioEnabled;
			updateVideoAudioState();
			if (!leadVideo.isPlaying)
			{
				resumeVideoPlayback(false);
			}
		}
		else
		{
			ensureAudioTrackPrepared();
			if (trackSound == null && !isTrackAnalysisPreparing()) return;
			muted = !muted;
			applyVoiceState();
		}
		updateTransportLabels();
	}

	private function onMotionModeTriggered(_):Void
	{
		cubeMotionMode = CUBE_MOTION_MODE_QUIET;
		updateMotionButtonLabel();
		updateInstructionCopy();
	}

	private function onModeChanged(_):Void
	{
		if (syncingModeDropDown || modeDropDown == null) return;
		setMediaMode(modeDropDown.selectedIndex);
	}

	private function onVideoRenderPathChanged(_):Void
	{
		if (syncingVideoRenderPathDropDown || videoRenderPathDropDown == null) return;
		applyVideoRenderPathPreference(videoRenderPathDropDown.selectedIndex);
		updateInstructionCopy();
		updateStatusText(sceneAntialiasMode);
		updateTelemetry(sceneAntialiasMode);
	}

	private function onAaSliderChanged(_):Void
	{
		if (aaSlider == null || syncingAAControls) return;
		applyAntialiasSliderValue(Std.int(Math.round(aaSlider.value)));
		updateAACopy(false);
	}

	private function onAaModeChanged(_):Void
	{
		if (syncingAAControls || aaModeGroup == null) return;
		refreshAASliderForSelectedMode();
		sceneAntialiasMode = getSelectedAntialiasMode();
		updateAACopy(false);
	}

	private function onKeyDown(event:Event):Void
	{
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.set(keyboardEvent.keyCode, true);

		switch (keyboardEvent.keyCode)
		{
			case KeyCode.SPACE:
				onPlayPauseTriggered(null);
				keyboardEvent.stopPropagation();
			case KeyCode.R:
				onRestartTriggered(null);
				keyboardEvent.stopPropagation();
			case KeyCode.M:
				if (isAudioMode())
				{
					onAudioTriggered(null);
					keyboardEvent.stopPropagation();
				}
			case KeyCode.F:
				snapTo(0.0, 0.0, 10.0);
				keyboardEvent.stopPropagation();
			case KeyCode.I:
				snapTo(IDLE_ROTATION_X, IDLE_ROTATION_Y, IDLE_DEPTH);
				keyboardEvent.stopPropagation();
			default:
				if (isMotionKey(keyboardEvent.keyCode))
				{
					inputCooldown = 4.0;
					keyboardEvent.stopPropagation();
				}
		}
	}

	private function onKeyUp(event:Event):Void
	{
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.remove(keyboardEvent.keyCode);
		if (isMotionKey(keyboardEvent.keyCode))
		{
			keyboardEvent.stopPropagation();
		}
	}

	private function updateKeyboardMotion(dt:Float):Void
	{
		var pitchInput = 0.0;
		var yawInput = 0.0;
		var depthInput = 0.0;

		if (isKeyDown(KeyCode.UP) || isKeyDown(KeyCode.W)) pitchInput -= 1.0;
		if (isKeyDown(KeyCode.DOWN) || isKeyDown(KeyCode.S)) pitchInput += 1.0;
		if (isKeyDown(KeyCode.LEFT) || isKeyDown(KeyCode.A)) yawInput -= 1.0;
		if (isKeyDown(KeyCode.RIGHT) || isKeyDown(KeyCode.D)) yawInput += 1.0;
		if (isKeyDown(KeyCode.Q)) depthInput -= 1.0;
		if (isKeyDown(KeyCode.E)) depthInput += 1.0;

		if (pitchInput != 0.0 || yawInput != 0.0 || depthInput != 0.0)
		{
			rotationXVelocity = clamp(rotationXVelocity + pitchInput * KEY_ROTATION_ACCEL * dt, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
			rotationYVelocity = clamp(rotationYVelocity + yawInput * KEY_ROTATION_ACCEL * dt, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
			depthVelocity = clamp(depthVelocity + depthInput * KEY_DEPTH_ACCEL * dt, -MAX_DEPTH_SPEED, MAX_DEPTH_SPEED);
			inputCooldown = 4.0;
		}
	}

	private function updateCubeMotion(dt:Float):Void
	{
		if (!dragging && inputCooldown <= 0.0 && !isAudioMode())
		{
			var driftX = AMBIENT_DRIFT_X + Math.sin(time * 0.47) * 0.05;
			var driftY = AMBIENT_DRIFT_Y + Math.cos(time * 0.33) * 0.06;
			var driftScale = 1.0;
			var driftAccel = DRIFT_ACCEL;
			rotationXVelocity += (driftX * driftScale - rotationXVelocity) * driftAccel * dt;
			rotationYVelocity += (driftY * driftScale - rotationYVelocity) * driftAccel * dt;
		}

		rotationXVelocity = clamp(rotationXVelocity, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
		rotationYVelocity = clamp(rotationYVelocity, -MAX_ROTATION_SPEED, MAX_ROTATION_SPEED);
		depthVelocity = clamp(depthVelocity, -MAX_DEPTH_SPEED, MAX_DEPTH_SPEED);

		var damping = Math.pow(VELOCITY_DAMPING, dt * 60.0);
		rotationXVelocity *= damping;
		rotationYVelocity *= damping;
		depthVelocity *= Math.pow(DEPTH_VELOCITY_DAMPING, dt * 60.0);

		rotationXValue = clamp(rotationXValue + rotationXVelocity * dt, -1.15, 1.15);
		rotationYValue = normalizeAngle(rotationYValue + rotationYVelocity * dt);
		depthValue = clamp(depthValue + depthVelocity * dt, MIN_DEPTH, MAX_DEPTH);

		cubeRig.rotationX = rotationXValue;
		cubeRig.rotationY = rotationYValue;
		cubeRig.z = depthValue;
	}

	private function syncVideoFollowers():Void
	{
		if (!isVideoMode() || !videoReady || leadVideo == null || videos.length <= 1 || syncAccumulator < 0.45) return;
		syncAccumulator = 0.0;

		var leaderTime = leadVideo.currentTime;
		for (video in videos)
		{
			if (video == leadVideo) continue;
			if (Math.abs(video.currentTime - leaderTime) > 0.18)
			{
				video.currentTime = leaderTime;
			}
			if (leadVideo.isPlaying && !video.isPlaying)
			{
				safePlay(video);
			}
		}
	}

	private function updateVisualState(dt:Float):Void
	{
		if (!audioReady)
		{
			for (index in 0...analysisBands.length) analysisBands[index] = 0.0;
			for (index in 0...visualBands.length) visualBands[index] = 0.0;
			for (index in 0...visualLagBands.length) visualLagBands[index] = 0.0;
			for (index in 0...visualPeakBands.length) visualPeakBands[index] = 0.0;
			for (index in 0...historyBands.length) historyBands[index] = 0.0;
			for (index in 0...historyPeakBands.length) historyPeakBands[index] = 0.0;
			for (index in 0...pulseBands.length) pulseBands[index] = 0.0;
			for (index in 0...pulsePeakBands.length) pulsePeakBands[index] = 0.0;
			visualLevel = 0.0;
			visualPulse = 0.0;
			visualBass = 0.0;
			visualMid = 0.0;
			visualHigh = 0.0;
			visualSpark = 0.0;
			visualTransient = 0.0;
			visualKick = 0.0;
			visualOnset = 0.0;
			visualActivity = 0.0;
			backgroundRhythmPulse = 0.0;
			previousRhythmDrive = 0.0;
			return;
		}

		var audioPlaybackActive = musicVoice != null && musicVoice.isPlaying;
		if (!audioPlaybackActive)
		{
			decayVisualStateToFlatline(dt);
			updateVisualGroups(dt);
			return;
		}

		var playbackTime = getPlaybackTime();
		if (trackAnalysis != null && trackAnalysis.usesDecodedPcm)
		{
			trackAnalysis.sampleBands(playbackTime, analysisBands);
			var bassDrive = 0.0;
			var bassCount = Std.int(Math.min(4, analysisBands.length));
			for (index in 0...bassCount)
			{
				bassDrive += analysisBands[index];
			}
			bassDrive = bassCount > 0 ? bassDrive / bassCount : 0.0;
			var targetLevel = clamp(trackAnalysis.sampleLevel(playbackTime), 0.0, 1.0);
			var targetPulse = clamp(trackAnalysis.samplePulse(playbackTime), 0.0, 1.0);
			var activitySource = Math.max(targetLevel, Math.max(bassDrive * 1.08 + targetPulse * 0.10, targetPulse * 0.88));
			var activityGate = smoothVisualGate(activitySource, 0.018, 0.072);
			var activityPass = activitySource <= 0.0015 ? 0.0 : (0.18 + activityGate * 0.82);
			targetLevel *= activityPass;
			targetPulse *= activityPass;
			var quietBlend = 1.0 - activityGate;
			var frontRise = 1.0 - Math.pow(0.48, dt * 60.0);
			var frontFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.18, dt * 60.0)
				: 1.0 - Math.pow(0.76 - quietBlend * 0.42, dt * 60.0);
			var frontLagRise = 1.0 - Math.pow(0.70, dt * 60.0);
			var frontLagFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.16, dt * 60.0)
				: 1.0 - Math.pow(0.82 - quietBlend * 0.52, dt * 60.0);
			var historyRise = 1.0 - Math.pow(0.56, dt * 60.0);
			var historyFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.18, dt * 60.0)
				: 1.0 - Math.pow(0.82 - quietBlend * 0.40, dt * 60.0);
			var pulseRise = 1.0 - Math.pow(0.34, dt * 60.0);
			var pulseFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.16, dt * 60.0)
				: 1.0 - Math.pow(0.70 - quietBlend * 0.46, dt * 60.0);
			var frontPeakFall = dt * (0.68 + quietBlend * 2.30);
			var historyPeakFall = dt * (0.28 + quietBlend * 1.10);
			var pulsePeakFall = dt * (1.10 + quietBlend * 1.80);
			for (index in 0...visualBands.length)
			{
				var left = analysisBands[(index + analysisBands.length - 1) % analysisBands.length];
				var center = analysisBands[index];
				var right = analysisBands[(index + 1) % analysisBands.length];
				var targetBand = clamp(left * 0.12 + center * 0.76 + right * 0.12, 0.0, 1.0) * activityPass;
				if (targetBand < 0.006 + quietBlend * 0.020) targetBand = 0.0;
				var currentBand = visualBands[index];
				var nextBand = targetBand > currentBand
					? currentBand + (targetBand - currentBand) * frontRise
					: currentBand + (targetBand - currentBand) * frontFall;
				visualBands[index] = nextBand;
				var currentLag = visualLagBands[index];
				visualLagBands[index] = nextBand > currentLag
					? currentLag + (nextBand - currentLag) * frontLagRise
					: currentLag + (nextBand - currentLag) * frontLagFall;
				visualPeakBands[index] = targetBand >= visualPeakBands[index]
					? targetBand
					: Math.max(visualLagBands[index], visualPeakBands[index] - frontPeakFall);

				var historyCurrent = historyBands[index];
				historyBands[index] = targetBand > historyCurrent
					? historyCurrent + (targetBand - historyCurrent) * historyRise
					: historyCurrent + (targetBand - historyCurrent) * historyFall;
				historyPeakBands[index] = targetBand >= historyPeakBands[index]
					? targetBand
					: Math.max(historyBands[index], historyPeakBands[index] - historyPeakFall);

				var pulseTarget = clamp(targetBand * 0.72 + visualPeakBands[index] * 0.28, 0.0, 1.0);
				var pulseCurrent = pulseBands[index];
				pulseBands[index] = pulseTarget > pulseCurrent
					? pulseCurrent + (pulseTarget - pulseCurrent) * pulseRise
					: pulseCurrent + (pulseTarget - pulseCurrent) * pulseFall;
				pulsePeakBands[index] = pulseTarget >= pulsePeakBands[index]
					? pulseTarget
					: Math.max(pulseBands[index], pulsePeakBands[index] - pulsePeakFall);
			}
			var levelRise = 1.0 - Math.pow(0.52, dt * 60.0);
			var levelFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.20, dt * 60.0)
				: 1.0 - Math.pow(0.82 - quietBlend * 0.54, dt * 60.0);
			visualLevel = targetLevel > visualLevel
				? visualLevel + (targetLevel - visualLevel) * levelRise
				: visualLevel + (targetLevel - visualLevel) * levelFall;
			var pulseLevelRise = 1.0 - Math.pow(0.56, dt * 60.0);
			var pulseLevelFall = activityGate <= 0.0
				? 1.0 - Math.pow(0.18, dt * 60.0)
				: 1.0 - Math.pow(0.78 - quietBlend * 0.54, dt * 60.0);
			visualPulse = targetPulse > visualPulse
				? visualPulse + (targetPulse - visualPulse) * pulseLevelRise
				: visualPulse + (targetPulse - visualPulse) * pulseLevelFall;
			if (visualLevel < 0.006 + quietBlend * 0.010) visualLevel = 0.0;
			if (visualPulse < 0.008 + quietBlend * 0.012) visualPulse = 0.0;
			updateVisualGroups(dt);
			return;
		}

		for (index in 0...analysisBands.length) analysisBands[index] = 0.0;
		var fallbackLevel = 0.0;
		var fallbackPulse = 0.0;
		for (index in 0...visualBands.length)
		{
			visualBands[index] = analysisBands[index];
			visualLagBands[index] = analysisBands[index];
			visualPeakBands[index] = analysisBands[index];
			historyBands[index] = analysisBands[index];
			historyPeakBands[index] = analysisBands[index];
			pulseBands[index] = analysisBands[index];
			pulsePeakBands[index] = analysisBands[index];
		}
		visualLevel = fallbackLevel;
		visualPulse = fallbackPulse;
		visualKick = clamp(fallbackPulse * 0.72 + fallbackLevel * 0.30, 0.0, 1.0);
		visualOnset = clamp(fallbackPulse * 0.86 + averageBands(visualPeakBands, Std.int(Math.floor(visualPeakBands.length * 0.28)), Std.int(Math.max(6.0, Math.ceil(visualPeakBands.length * 0.52)))) * 0.18, 0.0, 1.0);
		visualActivity = clamp(fallbackLevel * 0.92 + fallbackPulse * 0.20, 0.0, 1.0);
		updateVisualGroups(dt);
	}

	private function decayVisualStateToFlatline(dt:Float):Void
	{
		var envelopeRetention = Math.pow(0.028, dt);
		var trailRetention = Math.pow(0.020, dt);
		var peakRetention = Math.pow(0.010, dt);
		for (index in 0...analysisBands.length)
		{
			analysisBands[index] = 0.0;
		}
		for (index in 0...visualBands.length)
		{
			visualBands[index] *= envelopeRetention;
			visualLagBands[index] *= trailRetention;
			visualPeakBands[index] *= peakRetention;
			historyBands[index] *= trailRetention;
			historyPeakBands[index] *= peakRetention;
			pulseBands[index] *= envelopeRetention;
			pulsePeakBands[index] *= peakRetention;
			if (visualBands[index] < 0.0012) visualBands[index] = 0.0;
			if (visualLagBands[index] < 0.0012) visualLagBands[index] = 0.0;
			if (visualPeakBands[index] < 0.0012) visualPeakBands[index] = 0.0;
			if (historyBands[index] < 0.0012) historyBands[index] = 0.0;
			if (historyPeakBands[index] < 0.0012) historyPeakBands[index] = 0.0;
			if (pulseBands[index] < 0.0012) pulseBands[index] = 0.0;
			if (pulsePeakBands[index] < 0.0012) pulsePeakBands[index] = 0.0;
		}
		visualLevel *= envelopeRetention;
		visualPulse *= envelopeRetention;
		if (visualLevel < 0.0012) visualLevel = 0.0;
		if (visualPulse < 0.0012) visualPulse = 0.0;
		backgroundRhythmPulse *= trailRetention;
		previousRhythmDrive *= trailRetention;
		if (backgroundRhythmPulse < 0.0012) backgroundRhythmPulse = 0.0;
		if (previousRhythmDrive < 0.0012) previousRhythmDrive = 0.0;
	}

	private function updateHistoryFaces(dt:Float):Void
	{
		var activity = visualActivity;
		for (faceIndex in 0...faceRoles.length)
		{
			if (faceStyles[faceIndex] != FACE_STYLE_SPECTROGRAM) continue;
			var cells = faceHistoryCells[faceIndex];
			if (cells == null || cells.length == 0) continue;
			var cellWidth = (PANEL_WIDTH - 12.0) / HISTORY_COLUMNS;
			var cellHeight = (PANEL_HEIGHT - 12.0) / HISTORY_ROWS;
			for (row in 0...HISTORY_ROWS)
			{
				for (column in 0...HISTORY_COLUMNS)
				{
					var cell = cells[row * HISTORY_COLUMNS + column];
					var xT = HISTORY_COLUMNS <= 1 ? 0.0 : column / (HISTORY_COLUMNS - 1.0);
					var yT = HISTORY_ROWS <= 1 ? 0.0 : row / (HISTORY_ROWS - 1.0);
					var bandPosition = xT * (historyBands.length - 1.0);
					var bandIndex = Std.int(Math.floor(bandPosition));
					var bandMix = bandPosition - bandIndex;
					var nextIndex = bandIndex + 1 < historyBands.length ? bandIndex + 1 : bandIndex;
					var current = historyBands[bandIndex] * (1.0 - bandMix) + historyBands[nextIndex] * bandMix;
					var peak = historyPeakBands[bandIndex] * (1.0 - bandMix) + historyPeakBands[nextIndex] * bandMix;
					var flowHead = (time * (0.12 + activity * 0.22 + visualLevel * 0.14) + xT * (0.34 + activity * 0.38) + faceIndex * 0.11) % 1.0;
					var streak = Math.max(0.0, 1.0 - Math.abs(yT - flowHead) / (0.04 + current * 0.10 + peak * 0.05 + activity * 0.03));
					var fill = clamp((current * 0.92 + peak * 0.16) - yT * 0.88, 0.0, 1.0);
					var diagonal = Math.max(0.0, 1.0 - Math.abs((yT + xT * 0.28 + time * (0.04 + activity * 0.06)) % 1.0 - 0.52) / 0.30) * visualTransient * (0.10 + activity * 0.22);
					var energy = Math.pow(clamp(fill * (0.44 + activity * 0.22) + streak * (0.16 + activity * 0.28) + peak * 0.18 + diagonal, 0.0, 1.0), 0.88);
					var color = xT < 0.28
						? mixColor(0x0A1220, COLOR_CYAN, energy)
						: xT < 0.72 ? mixColor(0x090C18, mixColor(COLOR_CYAN, COLOR_VIOLET, xT), energy) : mixColor(0x070913, COLOR_WHITE, energy * 0.88);

					cell.x = PANEL_X + 6.0 + column * cellWidth;
					cell.y = PANEL_Y + 6.0 + row * cellHeight;
					cell.width = cellWidth + 0.8;
					cell.height = cellHeight + 0.8;
					cell.color = color;
					cell.alpha = (0.04 + energy * 0.92) * (0.42 + activity * 0.58);
				}
			}
		}
	}

	private function updateFaceVisuals():Void
	{
		var quietGate = smoothVisualGate(visualActivity, 0.018, 0.072);
		var wrappedSideCount = 4;
		var totalWrappedBars = BAR_COUNT * wrappedSideCount;
		var totalWrapColumns = TOP_GRID_COLUMNS * wrappedSideCount;
		for (faceIndex in 0...faceBars.length)
		{
			var bars = faceBars[faceIndex];
			var caps = faceCaps[faceIndex];
			var glowBars = faceGlowBars[faceIndex];
			var trailBars = faceTrailBars[faceIndex];
			var reflections = faceReflections[faceIndex];
			var peakFlares = facePeakFlares[faceIndex];
			var style = faceStyles[faceIndex];
			var role = faceRoles[faceIndex];
			var isWrappedHeroSide = style == FACE_STYLE_PILLARS && faceIndex < wrappedSideCount;
			var isLedPanelWrap = style == FACE_STYLE_LED_PANEL && role == FACE_ROLE_FRONT;
			var isLedPanelPulse = style == FACE_STYLE_LED_PANEL && (role == FACE_ROLE_PULSE || role == FACE_ROLE_SUPPORT);
			var isRadial = style == FACE_STYLE_RADIAL_BURST || style == FACE_STYLE_RADIAL_TILES || style == FACE_STYLE_RADIAL_TILE_GRID;
			var faceEnergy = 0.0;
			var facePeak = 0.0;

			for (barIndex in 0...bars.length)
			{
				var bar = bars[barIndex];
				var trail = trailBars[barIndex];
				var glowBar = glowBars[barIndex];
				var cap = caps[barIndex];
				var peakFlare = peakFlares[barIndex];
				var reflection = reflections[barIndex];

				if (isWrappedHeroSide)
				{
					var wrapIndex = faceIndex * bars.length + barIndex;
					var bandT = totalWrappedBars <= 1 ? 0.0 : wrapIndex / (totalWrappedBars - 1.0);
					var bandPosition = bandT * (visualBands.length - 1.0);
					var strength = sampleInterpolatedValue(visualBands, bandPosition) * quietGate;
					var lagStrength = sampleInterpolatedValue(visualLagBands, bandPosition) * quietGate;
					var peakStrength = sampleInterpolatedValue(visualPeakBands, bandPosition) * quietGate;
					var shaped = Math.pow(clamp((strength - 0.012) / 0.988, 0.0, 1.0), 0.82);
					var lagShaped = Math.pow(clamp((lagStrength - 0.010) / 0.990, 0.0, 1.0), 0.80);
					var peakShaped = Math.pow(clamp((peakStrength - 0.008) / 0.992, 0.0, 1.0), 0.66);
					var baseColumnWidth = (PANEL_WIDTH - WRAP_BAR_INSET * 2.0 - WRAP_BAR_GAP * (BAR_COUNT - 1.0)) / BAR_COUNT;
					var pillarCenterX = bar.x + bar.width * 0.5;
					var pillarColor = sampleHeroPillarColor(bandT, peakShaped);
					var sparkColor = sampleHeroPillarSparkColor(bandT, peakShaped);
					var height = shaped * (BAR_MAX_HEIGHT + 26.0 + visualPulse * 18.0 + visualKick * 12.0) + peakShaped * 18.0;
					var coreWidth = baseColumnWidth * (0.54 + shaped * 0.08 + peakShaped * 0.04);
					var glowWidth = baseColumnWidth * (1.02 + shaped * 0.12 + lagShaped * 0.10);
					var bloomWidth = baseColumnWidth * (1.62 + lagShaped * 0.28 + peakShaped * 0.10);
					var glowHeight = height + 12.0 + lagShaped * 10.0;
					var bloomHeight = height + 20.0 + lagShaped * 20.0 + peakShaped * 8.0;
					var capWidth = Math.max(4.0, coreWidth * (0.86 + peakShaped * 0.14));
					var capHeight = 3.0 + peakShaped * 3.6 + shaped * 0.8;

					bar.width = coreWidth;
					bar.height = height;
					bar.x = pillarCenterX - bar.width * 0.5;
					bar.y = BAR_BASELINE - height;
					bar.alpha = (0.34 + shaped * 0.94 + peakShaped * 0.14) * (0.56 + quietGate * 0.44);
					bar.color = mixColor(pillarColor, COLOR_WHITE, 0.36 + peakStrength * 0.28);

					glowBar.width = glowWidth;
					glowBar.height = glowHeight;
					glowBar.x = pillarCenterX - glowBar.width * 0.5;
					glowBar.y = BAR_BASELINE - glowHeight + 3.0;
					glowBar.alpha = (0.16 + lagShaped * 0.42 + peakShaped * 0.20) * (0.36 + quietGate * 0.64);
					glowBar.color = mixColor(pillarColor, sparkColor, 0.14 + peakStrength * 0.12);

					trail.width = bloomWidth;
					trail.height = bloomHeight;
					trail.x = pillarCenterX - trail.width * 0.5;
					trail.y = BAR_BASELINE - bloomHeight + 6.0;
					trail.alpha = (0.12 + lagShaped * 0.36 + peakStrength * 0.14) * (0.34 + quietGate * 0.66);
					trail.color = mixColor(pillarColor, sparkColor, 0.08 + peakStrength * 0.10);

					reflection.width = glowWidth * (1.08 + shaped * 0.10);
					reflection.height = Math.max(5.0, height * 0.16 + lagShaped * 6.0);
					reflection.x = pillarCenterX - reflection.width * 0.5;
					reflection.y = BAR_BASELINE + 3.0;
					reflection.alpha = (0.08 + shaped * 0.12 + lagShaped * 0.10 + peakStrength * 0.05) * (0.26 + quietGate * 0.42);
					reflection.color = mixColor(pillarColor, COLOR_WHITE, 0.24 + peakStrength * 0.12);

					cap.width = capWidth;
					cap.height = capHeight;
					cap.x = pillarCenterX - cap.width * 0.5;
					cap.y = BAR_BASELINE - height - capHeight * 0.72;
					cap.alpha = (0.24 + peakShaped * 0.58 + shaped * 0.14) * (0.50 + quietGate * 0.50);
					cap.color = sparkColor;

					peakFlare.width = cap.width * (1.9 + peakShaped * 0.34);
					peakFlare.height = 7.0 + peakShaped * 12.0;
					peakFlare.x = pillarCenterX - peakFlare.width * 0.5;
					peakFlare.y = cap.y - peakFlare.height * 0.58;
					peakFlare.alpha = (0.14 + peakShaped * 0.58 + visualTransient * 0.16) * (0.42 + quietGate * 0.58);
					peakFlare.color = mixColor(sparkColor, COLOR_WHITE, 0.34 + peakStrength * 0.22);

					faceEnergy += strength;
					if (peakStrength > facePeak) facePeak = peakStrength;
				}
				else
				{
					bar.alpha = 0.0;
					trail.alpha = 0.0;
					glowBar.alpha = 0.0;
					reflection.alpha = 0.0;
					cap.alpha = 0.0;
					peakFlare.alpha = 0.0;
				}
			}

			faceEnergy = bars.length > 0 ? faceEnergy / bars.length : 0.0;
			if (isLedPanelWrap)
			{
				faceEnergy = 0.0;
				facePeak = 0.0;
				for (column in 0...TOP_GRID_COLUMNS)
				{
					var wrapColumn = faceIndex * TOP_GRID_COLUMNS + column;
					var wrapT = totalWrapColumns <= 1 ? 0.0 : wrapColumn / (totalWrapColumns - 1.0);
					var bandPosition = wrapT * (visualBands.length - 1.0);
					var strength = sampleInterpolatedValue(visualBands, bandPosition) * quietGate;
					var peakStrength = sampleInterpolatedValue(visualPeakBands, bandPosition) * quietGate;
					faceEnergy += strength;
					if (peakStrength > facePeak) facePeak = peakStrength;
				}
				faceEnergy = TOP_GRID_COLUMNS > 0 ? faceEnergy / TOP_GRID_COLUMNS : 0.0;
			}
			else if (isRadial || isLedPanelPulse)
			{
				faceEnergy = Math.max(faceEnergy, averageBands(pulseBands, 0, pulseBands.length));
				facePeak = Math.max(facePeak, averageBands(pulsePeakBands, 0, pulsePeakBands.length));
			}

			var shellGlow = faceShellGlows[faceIndex];
			var borderLights = faceBorderLights[faceIndex];
			var innerBorderLights = faceInnerBorderLights[faceIndex];
			var cubeLightPulse = Math.pow(clamp(visualPulse * 0.92 + visualKick * 0.86 + visualBass * 0.42 + visualTransient * 0.10, 0.0, 1.0), 0.76) * quietGate;
			var bulbActivity = clamp(faceEnergy * 0.26 + facePeak * 0.34 + cubeLightPulse * 0.96 + visualTransient * 0.10, 0.0, 1.0);
			var bulbFlash = clamp(cubeLightPulse * 0.92 + facePeak * 0.28 + visualOnset * 0.14, 0.0, 1.0);
			var edgeBias = isWrappedHeroSide || isRadial || isLedPanelWrap || isLedPanelPulse ? 1.0 : 0.92;
			var edgeColor = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.14 + bulbFlash * 0.34 + visualTransient * 0.08);
			if (shellGlow != null)
			{
				shellGlow.color = mixColor(faceTintColors[faceIndex], edgeColor, 0.56 + bulbFlash * 0.18);
				shellGlow.alpha = clamp((0.06 + cubeLightPulse * 0.22 + bulbFlash * 0.14) * edgeBias, 0.0, 1.0);
			}
			if (borderLights != null)
			{
				for (edgeIndex in 0...borderLights.length)
				{
					var edge = borderLights[edgeIndex];
					var isCorner = edgeIndex >= 4;
					var edgeWeight = isCorner ? 1.26 : 1.0;
					var edgeBase = isCorner ? 0.08 : 0.12;
					var edgePulse = isCorner ? 0.82 : 0.64;
					edge.color = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.16 + bulbFlash * 0.42 + (isCorner ? 0.12 : 0.0));
					edge.alpha = clamp(edgeBase + (cubeLightPulse * edgePulse + bulbActivity * 0.16 + bulbFlash * 0.20) * edgeWeight * edgeBias, 0.0, 1.0);
				}
			}
			if (innerBorderLights != null)
			{
				for (innerLight in innerBorderLights)
				{
					innerLight.color = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.18 + bulbFlash * 0.24);
					innerLight.alpha = clamp((0.04 + cubeLightPulse * 0.20 + bulbFlash * 0.10) * edgeBias, 0.0, 1.0);
				}
			}

			var overlay = faceOverlays[faceIndex];
			var frameGlow = faceFrameGlows[faceIndex];
			var orbitHalo = faceOrbitHalos[faceIndex];
			var coreNode = faceCoreNodes[faceIndex];
			var midBeam = faceMidBeams[faceIndex];
			var sweepBeam = faceSweepBeams[faceIndex];
			var scanColumn = faceScanColumns[faceIndex];
			var diagonalBeamA = faceDiagonalBeamsA[faceIndex];
			var diagonalBeamB = faceDiagonalBeamsB[faceIndex];
			var strip = facePulseStrips[faceIndex];

			midBeam.alpha = 0.0;
			sweepBeam.alpha = 0.0;
			scanColumn.alpha = 0.0;
			diagonalBeamA.alpha = 0.0;
			diagonalBeamB.alpha = 0.0;
			strip.alpha = 0.0;

			if (isWrappedHeroSide || isLedPanelWrap)
			{
				var frameSize = 18.0 + faceEnergy * 12.0 + facePeak * 14.0 + visualPulse * 8.0;
				overlay.alpha = 0.0;
				frameGlow.width = PANEL_WIDTH + frameSize;
				frameGlow.height = PANEL_HEIGHT + frameSize;
				frameGlow.x = -frameGlow.width * 0.5;
				frameGlow.y = PANEL_Y + PANEL_HEIGHT * 0.5 - frameGlow.height * 0.5;
				frameGlow.color = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.08 + facePeak * 0.08);
				frameGlow.alpha = (0.08 + faceEnergy * 0.08 + facePeak * 0.08) * (0.48 + quietGate * 0.52);

				orbitHalo.width = 96.0 + faceEnergy * 22.0 + visualPulse * 16.0;
				orbitHalo.height = orbitHalo.width;
				orbitHalo.x = -orbitHalo.width * 0.5;
				orbitHalo.y = PANEL_CENTER_Y - orbitHalo.height * 0.5;
				orbitHalo.alpha = 0.0;
				orbitHalo.color = mixColor(COLOR_CYAN, COLOR_VIOLET, 0.28);

				coreNode.width = 14.0 + facePeak * 12.0 + visualTransient * 8.0;
				coreNode.height = coreNode.width;
				coreNode.x = -coreNode.width * 0.5;
				coreNode.y = PANEL_CENTER_Y - coreNode.height * 0.5;
				coreNode.alpha = 0.0;
				coreNode.color = mixColor(COLOR_WHITE, faceAccentColors[faceIndex], 0.16);

				if (isLedPanelWrap)
				{
					updateWrappedTileGridFace(faceIndex, faceEnergy, facePeak);
				}
			}
			else if (isRadial || isLedPanelPulse)
			{
				var radialFrameSize = 28.0 + faceEnergy * 16.0 + facePeak * 22.0;
				overlay.alpha = 0.0;
				frameGlow.width = PANEL_WIDTH + radialFrameSize;
				frameGlow.height = PANEL_HEIGHT + radialFrameSize;
				frameGlow.x = -frameGlow.width * 0.5;
				frameGlow.y = PANEL_Y + PANEL_HEIGHT * 0.5 - frameGlow.height * 0.5;
				frameGlow.color = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.14 + facePeak * 0.10);
				frameGlow.alpha = (0.10 + faceEnergy * 0.08 + facePeak * 0.10) * (0.52 + quietGate * 0.48);

				orbitHalo.width = 88.0 + facePeak * 26.0 + visualPulse * 16.0;
				orbitHalo.height = orbitHalo.width;
				orbitHalo.x = -orbitHalo.width * 0.5;
				orbitHalo.y = PANEL_CENTER_Y - orbitHalo.height * 0.5;
				orbitHalo.alpha = 0.0;
				orbitHalo.color = mixColor(faceAccentColors[faceIndex], COLOR_WHITE, 0.12);

				coreNode.width = 12.0 + facePeak * 10.0 + visualTransient * 6.0;
				coreNode.height = coreNode.width;
				coreNode.x = -coreNode.width * 0.5;
				coreNode.y = PANEL_CENTER_Y - coreNode.height * 0.5;
				coreNode.alpha = 0.0;
				coreNode.color = mixColor(COLOR_WHITE, faceAccentColors[faceIndex], 0.18);

				if (style == FACE_STYLE_LED_PANEL)
				{
					updateRadialWaveTileGridFace(faceIndex, faceEnergy, facePeak, role == FACE_ROLE_SUPPORT);
				}
				else if (style == FACE_STYLE_RADIAL_TILE_GRID)
				{
					updateRadialWaveTileGridFace(faceIndex, faceEnergy, facePeak);
				}
				else if (style == FACE_STYLE_RADIAL_TILES)
				{
					updateRadialTileFace(faceIndex, faceEnergy, facePeak);
				}
				else
				{
					updateRadialBurstFace(faceIndex, faceEnergy, facePeak);
				}
			}
			else
			{
				overlay.alpha = 0.0;
				frameGlow.alpha = 0.0;
				orbitHalo.alpha = 0.0;
				coreNode.alpha = 0.0;
			}

			if (!isRadial)
			{
				var ring = faceRadialBurstRings[faceIndex];
				if (ring != null) ring.alpha = 0.0;
				var rays = faceRadialBurstRays[faceIndex];
				if (rays != null)
				{
					for (ray in rays) ray.alpha = 0.0;
				}
			}

			var waveFilter = faceWaveFilters[faceIndex];
			if (waveFilter != null)
			{
				waveFilter.time = time;
				waveFilter.strength = 0.0;
			}
		}
	}

	private function updatePulseGridFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var cells = facePulseCells[faceIndex];
		if (cells == null || cells.length == 0) return;

		var activity = 0.28 + visualActivity * 0.72;
		var gridPadding = 6.0;
		var gap = 2.0;
		var baseCellWidth = (PANEL_WIDTH - gridPadding * 2.0 - gap * (TOP_GRID_COLUMNS - 1)) / TOP_GRID_COLUMNS;
		var baseCellHeight = (PANEL_HEIGHT - gridPadding * 2.0 - gap * (TOP_GRID_ROWS - 1)) / TOP_GRID_ROWS;
		var centerColumn = (TOP_GRID_COLUMNS - 1) * 0.5;
		var centerRow = (TOP_GRID_ROWS - 1) * 0.5;
		for (row in 0...TOP_GRID_ROWS)
		{
			for (column in 0...TOP_GRID_COLUMNS)
			{
				var cell = cells[row * TOP_GRID_COLUMNS + column];
				var dx = column - centerColumn;
				var dy = row - centerRow;
				var radius = Math.sqrt(dx * dx + dy * dy);
				var normalizedRadius = radius / Math.max(centerColumn + 0.25, centerRow + 0.25);
				var bandFrom = Std.int(clamp((1.0 - normalizedRadius) * 6.0, 0.0, pulseBands.length - 1.0));
				var bandTo = Std.int(clamp((normalizedRadius * 7.0) + 3.0, bandFrom + 1.0, pulseBands.length));
				var bandValue = averageBands(pulseBands, bandFrom, bandTo - bandFrom);
				var peakValue = averageBands(pulsePeakBands, bandFrom, bandTo - bandFrom);
				var concentricPulse = clamp((1.0 - normalizedRadius * 0.82) * (visualBass * 0.98 + visualPulse * 0.78), 0.0, 1.0);
				var edgeSpark = clamp(normalizedRadius * visualHigh * 0.82 + visualSpark * 0.64 + visualTransient * 0.22, 0.0, 1.0) * activity;
				var waveFrontA = (time * (0.08 + activity * (0.12 + visualPulse * 0.18)) + visualBass * 0.10) % 1.24;
				var waveFrontB = (time * (0.05 + activity * (0.08 + visualBass * 0.14)) + 0.42) % 1.24;
				var ringWidth = 0.06 + visualPulse * 0.05 + facePeak * 0.03;
				var ringHitA = Math.max(0.0, 1.0 - Math.abs(normalizedRadius - waveFrontA) / ringWidth);
				var ringHitB = Math.max(0.0, 1.0 - Math.abs(normalizedRadius - waveFrontB) / (ringWidth * 1.35));
				var radialHit = Math.max(ringHitA, ringHitB * 0.72);
				var energy = Math.pow(clamp(bandValue * 0.18 + peakValue * 0.14 + concentricPulse * 0.16 + radialHit * 0.62 + edgeSpark * 0.12, 0.0, 1.0), 1.02);

				cell.width = baseCellWidth;
				cell.height = baseCellHeight;
				cell.x = PANEL_X + gridPadding + column * (baseCellWidth + gap);
				cell.y = PANEL_Y + gridPadding + row * (baseCellHeight + gap);
				cell.alpha = (0.06 + energy * 0.90) * activity;
				cell.color = energy < 0.08
					? 0x08101A
					: normalizedRadius < 0.24
						? mixColor(0x08101A, mixColor(COLOR_WHITE, COLOR_CYAN, 0.10 + concentricPulse * 0.48), energy)
						: normalizedRadius < 0.68
							? mixColor(0x07101A, mixColor(COLOR_CYAN, COLOR_VIOLET, normalizedRadius * 0.88), energy)
							: mixColor(0x060C16, mixColor(mixColor(COLOR_BLUE, COLOR_VIOLET, normalizedRadius), COLOR_GOLD, edgeSpark * 0.28 + visualTransient * 0.20), energy);
			}
		}
	}

	private function updateRadialBurstFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var rays = faceRadialBurstRays[faceIndex];
		var ring = faceRadialBurstRings[faceIndex];
		if ((rays == null || rays.length == 0) && ring == null) return;

		var accent = faceAccentColors[faceIndex];
		var activity = 0.28 + visualActivity * 0.72;
		if (ring != null)
		{
			ring.width = 78.0 + facePeak * 84.0 + visualPulse * 42.0;
			ring.height = ring.width;
			ring.pivotX = ring.width * 0.5;
			ring.pivotY = ring.height * 0.5;
			ring.x = 0.0;
			ring.y = PANEL_CENTER_Y;
			ring.color = mixColor(accent, COLOR_WHITE, 0.14 + visualTransient * 0.12);
			ring.alpha = (0.12 + faceEnergy * 0.18 + facePeak * 0.28 + visualPulse * 0.22) * activity;
			ring.rotation += (0.002 + visualSpark * 0.004) * activity;
		}

		for (rayIndex in 0...rays.length)
		{
			var ray = rays[rayIndex];
			var t = rays.length <= 1 ? 0.0 : rayIndex / rays.length;
			var bandPosition = t * (pulseBands.length - 1.0);
			var bandIndex = Std.int(Math.floor(bandPosition));
			var bandMix = bandPosition - bandIndex;
			var nextIndex = bandIndex + 1 < pulseBands.length ? bandIndex + 1 : bandIndex;
			var bandValue = pulseBands[bandIndex] * (1.0 - bandMix) + pulseBands[nextIndex] * bandMix;
			var peakValue = pulsePeakBands[bandIndex] * (1.0 - bandMix) + pulsePeakBands[nextIndex] * bandMix;
			var burst = Math.pow(clamp(bandValue * 0.72 + peakValue * 0.28, 0.0, 1.0), 0.74);
			ray.width = 24.0 + burst * 78.0 + facePeak * 12.0;
			ray.height = 2.0 + peakValue * 3.2 + visualTransient * 1.6;
			ray.pivotX = ray.width * 0.5;
			ray.pivotY = ray.height * 0.5;
			ray.x = 0.0;
			ray.y = PANEL_CENTER_Y;
			ray.rotation = (Math.PI * 2.0 * rayIndex) / rays.length + Math.sin(time * 0.42 + rayIndex * 0.31) * 0.05 * activity;
			ray.alpha = (0.10 + burst * 0.64 + facePeak * 0.20) * activity;
			ray.color = mixColor(sampleBandColor(t), COLOR_WHITE, 0.10 + visualTransient * 0.18);
		}
	}

	private function updateRadialTileFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var tiles = faceRadialBurstRays[faceIndex];
		var ring = faceRadialBurstRings[faceIndex];
		if ((tiles == null || tiles.length == 0) && ring == null) return;

		var accent = faceAccentColors[faceIndex];
		var activity = 0.26 + visualActivity * 0.74;
		if (ring != null)
		{
			ring.width = 98.0 + facePeak * 54.0 + visualPulse * 28.0 + visualKick * 14.0;
			ring.height = ring.width;
			ring.pivotX = ring.width * 0.5;
			ring.pivotY = ring.height * 0.5;
			ring.x = 0.0;
			ring.y = PANEL_CENTER_Y;
			ring.color = mixColor(accent, COLOR_WHITE, 0.22 + visualTransient * 0.10);
			ring.alpha = (0.08 + faceEnergy * 0.10 + facePeak * 0.18 + visualPulse * 0.16) * activity;
			ring.rotation += (0.0010 + visualSpark * 0.0012) * activity;
		}

		for (tileIndex in 0...tiles.length)
		{
			var tile = tiles[tileIndex];
			var t = tiles.length <= 1 ? 0.0 : tileIndex / (tiles.length - 1.0);
			var bandPosition = t * (pulseBands.length - 1.0);
			var bandIndex = Std.int(Math.floor(bandPosition));
			var bandMix = bandPosition - bandIndex;
			var nextIndex = bandIndex + 1 < pulseBands.length ? bandIndex + 1 : bandIndex;
			var bandValue = pulseBands[bandIndex] * (1.0 - bandMix) + pulseBands[nextIndex] * bandMix;
			var peakValue = pulsePeakBands[bandIndex] * (1.0 - bandMix) + pulsePeakBands[nextIndex] * bandMix;
			var burst = Math.pow(clamp(bandValue * 0.60 + peakValue * 0.40, 0.0, 1.0), 0.72);
			var angle = (Math.PI * 2.0 * tileIndex) / tiles.length;
			var lane = tileIndex % 2;
			var baseRadius = lane == 0 ? 28.0 : 50.0;
			var radius = baseRadius + burst * 22.0 + facePeak * 10.0 + visualPulse * 10.0 + visualKick * 6.0;
			var tileSize = 8.0 + burst * 10.0 + peakValue * 8.0 + visualTransient * 2.0;

			tile.width = tileSize;
			tile.height = tileSize;
			tile.pivotX = tile.width * 0.5;
			tile.pivotY = tile.height * 0.5;
			tile.x = Math.cos(angle) * radius;
			tile.y = PANEL_CENTER_Y + Math.sin(angle) * radius;
			tile.rotation = angle + Math.PI * 0.25;
			tile.alpha = (0.18 + burst * 0.72 + peakValue * 0.20 + visualTransient * 0.12) * activity;
			tile.color = mixColor(sampleBandColor(t), COLOR_WHITE, 0.10 + peakValue * 0.26 + visualTransient * 0.10);
		}
	}

	private function updateWrappedTileGridFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var panelLayer = facePulseTileLayers[faceIndex];
		var glowLayer = facePulseGlowLayers[faceIndex];
		var coreLayer = facePulseCoreLayers[faceIndex];
		if (panelLayer == null) return;

		var accent = faceAccentColors[faceIndex];
		var wrappedSideCount = 4;
		var totalWrapColumns = TOP_GRID_COLUMNS * wrappedSideCount;
		var signalGate = smoothVisualGate(Math.max(facePeak, Math.max(faceEnergy, visualActivity)), 0.004, 0.034);
		var activity = (0.34 + visualActivity * 0.66) * (0.56 + signalGate * 0.44);
		var basePulse = clamp(visualBass * 0.26 + visualKick * 0.34 + visualPulse * 0.20, 0.0, 1.0);
		var useGlowTiles = WRAPPED_LED_TILE_GLOW_ENABLED && glowLayer != null && coreLayer != null;

		panelLayer.beginEdit();
		if (useGlowTiles)
		{
			glowLayer.beginEdit();
			coreLayer.beginEdit();
		}
		for (row in 0...TOP_GRID_ROWS)
		{
			var rowFromBottom = TOP_GRID_ROWS - 1 - row;
			var rowCenter = rowFromBottom + 0.5;
			for (column in 0...TOP_GRID_COLUMNS)
			{
				var wrapColumn = faceIndex * TOP_GRID_COLUMNS + column;
				var wrapT = totalWrapColumns <= 1 ? 0.0 : wrapColumn / (totalWrapColumns - 1.0);
				var bandPosition = wrapT * (visualBands.length - 1.0);
				var bandValue = sampleInterpolatedValue(visualBands, bandPosition);
				var lagValue = sampleInterpolatedValue(visualLagBands, bandPosition);
				var peakValue = sampleInterpolatedValue(visualPeakBands, bandPosition);
				var leftValue = sampleInterpolatedValue(visualBands, Math.max(0.0, bandPosition - 0.85));
				var rightValue = sampleInterpolatedValue(visualBands, Math.min(visualBands.length - 1.0, bandPosition + 0.85));
				var waveStrength = Math.pow(clamp(bandValue * 0.62 + lagValue * 0.24 + peakValue * 0.14, 0.0, 1.0), 0.78);
				var neighborStrength = Math.pow(clamp((leftValue + rightValue) * 0.42 + peakValue * 0.18, 0.0, 1.0), 0.82);
				var columnHeight = clamp(
					waveStrength * (TOP_GRID_ROWS - 0.8 + visualPulse * 0.7)
					+ peakValue * 1.9
					+ neighborStrength * 0.7,
					0.0,
					TOP_GRID_ROWS + 0.5
				);
				var bodyOn = rowCenter <= columnHeight - 0.14;
				var crestDistance = Math.abs(rowCenter - columnHeight);
				var crestOn = !bodyOn
					&& columnHeight > 0.08
					&& crestDistance <= (0.54 + peakValue * 0.30 + lagValue * 0.12);
				var tileOn = bodyOn || crestOn;
				if (!tileOn)
				{
					panelLayer.clearTile(column, row);
					if (useGlowTiles)
					{
						glowLayer.clearTile(column, row);
						coreLayer.clearTile(column, row);
					}
					continue;
				}

				var bodyDrive = clamp(0.54 + waveStrength * 0.34 + neighborStrength * 0.12 + basePulse * 0.06, 0.0, 1.0);
				var crestDrive = clamp(0.74 + peakValue * 0.18 + lagValue * 0.08 + visualTransient * 0.06, 0.0, 1.0);
				var lightDrive = (bodyOn ? bodyDrive : crestDrive) * activity;
				var haloDrive = clamp((bodyOn ? 0.10 + waveStrength * 0.22 : 0.18 + peakValue * 0.36 + lagValue * 0.16) * activity, 0.0, 1.0);
				var bandColor = sampleBandColor(wrapT);
				var neighborColor = sampleBandColor(clamp(wrapT + (rightValue - leftValue) * 0.16, 0.0, 1.0));
				var lampColor = mixColor(mixColor(accent, bandColor, 0.78 + waveStrength * 0.08), neighborColor, 0.10 + neighborStrength * 0.14);
				var hotColor = mixColor(lampColor, COLOR_WHITE, crestOn ? (0.34 + peakValue * 0.24) : (0.22 + peakValue * 0.12));
				var panelColor = useGlowTiles
					? mixColor(lampColor, hotColor, crestOn ? 0.34 : 0.18)
					: mixColor(lampColor, hotColor, crestOn ? 0.52 : 0.32);
				var panelAlpha = useGlowTiles
					? clamp((bodyOn ? 0.86 : 0.94) + lightDrive * 0.12, 0.0, 1.0)
					: clamp((bodyOn ? 0.94 : 0.98) + lightDrive * 0.18, 0.0, 1.0);
				panelLayer.setTile(column, row, 0, 0, panelColor, panelAlpha);
				if (useGlowTiles)
				{
					var glowColor = mixColor(mixColor(lampColor, neighborColor, 0.18), COLOR_WHITE, crestOn ? 0.18 : 0.10);
					var coreColor = mixColor(hotColor, COLOR_WHITE, crestOn ? 0.56 : 0.34);
					var glowAlpha = clamp((bodyOn ? 0.10 : 0.26) + haloDrive * (bodyOn ? 0.34 : 0.56), 0.0, 1.0);
					var coreAlpha = clamp((bodyOn ? 0.04 : 0.16) + lightDrive * (bodyOn ? 0.18 : 0.34), 0.0, 1.0);
					glowLayer.setTile(column, row, 0, 0, glowColor, glowAlpha);
					coreLayer.setTile(column, row, 0, 0, coreColor, coreAlpha);
				}
			}
		}
		if (useGlowTiles)
		{
			coreLayer.endEdit();
			glowLayer.endEdit();
		}
		panelLayer.endEdit();
	}

	private function updateRadialWaveTileGridFace(faceIndex:Int, faceEnergy:Float, facePeak:Float, reverseAngle:Bool = false):Void
	{
		var panelLayer = facePulseTileLayers[faceIndex];
		var glowLayer = facePulseGlowLayers[faceIndex];
		var coreLayer = facePulseCoreLayers[faceIndex];
		if (panelLayer == null || glowLayer == null || coreLayer == null) return;

		var accent = faceAccentColors[faceIndex];
		var signalSource = Math.max(facePeak * 1.08, Math.max(faceEnergy * 0.96, visualActivity * 0.72));
		var signalGate = smoothVisualGate(signalSource, 0.0025, 0.030);
		var activity = clamp((0.20 + visualActivity * 0.52 + faceEnergy * 0.24 + facePeak * 0.18) * signalGate, 0.0, 1.0);
		var centerX = 0.5;
		var centerY = 0.5;
		var kickCore = clamp(visualKick * 0.70 + visualPulse * 0.24 + visualBass * 0.10, 0.0, 1.0);
		var radialDrive = clamp(faceEnergy * 0.80 + facePeak * 0.54 + visualPulse * 0.22 + visualBass * 0.14, 0.0, 1.0) * signalGate;
		var baseRadius = (0.12 + visualBass * 0.08 + visualPulse * 0.04 + facePeak * 0.02) * radialDrive;

		panelLayer.beginEdit();
		glowLayer.beginEdit();
		coreLayer.beginEdit();
		for (row in 0...TOP_GRID_ROWS)
		{
			for (column in 0...TOP_GRID_COLUMNS)
			{
				var xT = TOP_GRID_COLUMNS <= 1 ? 0.0 : column / (TOP_GRID_COLUMNS - 1.0);
				var yT = TOP_GRID_ROWS <= 1 ? 0.0 : row / (TOP_GRID_ROWS - 1.0);
				var dx = xT - centerX;
				var dy = yT - centerY;
				var radius = Math.sqrt(dx * dx + dy * dy);
				var angle = Math.atan2(dy, dx);
				var angleT = (angle + Math.PI) / (Math.PI * 2.0);
				if (reverseAngle) angleT = 1.0 - angleT;
				var bandPosition = angleT * (pulseBands.length - 1.0);
				var bandValue = sampleInterpolatedValue(pulseBands, bandPosition) * signalGate;
				var peakValue = sampleInterpolatedValue(pulsePeakBands, bandPosition) * signalGate;
				var lagValue = sampleInterpolatedValue(visualLagBands, bandPosition) * signalGate;
				var leftValue = sampleInterpolatedValue(pulseBands, Math.max(0.0, bandPosition - 1.10)) * signalGate;
				var rightValue = sampleInterpolatedValue(pulseBands, Math.min(pulseBands.length - 1.0, bandPosition + 1.10)) * signalGate;
				var peakLeft = sampleInterpolatedValue(pulsePeakBands, Math.max(0.0, bandPosition - 1.10)) * signalGate;
				var peakRight = sampleInterpolatedValue(pulsePeakBands, Math.min(pulseBands.length - 1.0, bandPosition + 1.10)) * signalGate;
				var waveStrength = Math.pow(clamp(bandValue * 0.56 + lagValue * 0.24 + peakValue * 0.20, 0.0, 1.0), 0.82);
				var neighborStrength = Math.pow(clamp((leftValue + rightValue) * 0.34 + (peakLeft + peakRight) * 0.16, 0.0, 1.0), 0.88);
				var crestReach = clamp(
					baseRadius
					+ waveStrength * (0.24 + faceEnergy * 0.10 + visualPulse * 0.08)
					+ peakValue * 0.08
					+ facePeak * 0.06,
					0.0,
					0.56
				);
				var innerRadius = clamp(baseRadius - (0.018 + visualBass * 0.04 + waveStrength * 0.04), 0.0, crestReach);
				var innerMask = clamp((radius - innerRadius) / (0.040 + waveStrength * 0.032), 0.0, 1.0);
				var outerMask = clamp((crestReach - radius) / (0.054 + waveStrength * 0.034 + peakValue * 0.022), 0.0, 1.0);
				var fillMask = innerMask * outerMask;
				var crestDistance = Math.abs(radius - crestReach);
				var crestMask = clamp(1.0 - crestDistance / (0.070 + waveStrength * 0.03 + peakValue * 0.05 + visualTransient * 0.03), 0.0, 1.0)
					* clamp(waveStrength * 0.42 + peakValue * 0.70 + facePeak * 0.18 + visualTransient * 0.10, 0.0, 1.0);
				var haloMask = clamp(1.0 - crestDistance / (0.15 + waveStrength * 0.06 + peakValue * 0.10 + visualPulse * 0.04), 0.0, 1.0)
					* clamp(waveStrength * 0.10 + peakValue * 0.20 + visualTransient * 0.10, 0.0, 1.0);
				var centerPulseMask = clamp(1.0 - radius / (0.14 + visualKick * 0.11 + visualPulse * 0.05), 0.0, 1.0)
					* (kickCore * 0.34 + visualTransient * 0.08);
				var innerGlowMask = clamp((innerRadius - radius) / (0.10 + visualBass * 0.06 + waveStrength * 0.03), 0.0, 1.0)
					* (visualBass * 0.10 + visualPulse * 0.06);
				var light = clamp(
					fillMask * (0.86 + waveStrength * 0.28)
					+ crestMask * (0.48 + peakValue * 0.62 + visualTransient * 0.20)
					+ haloMask * 0.26
					+ centerPulseMask * 1.10
					+ innerGlowMask * 0.42,
					0.0,
					1.0
				) * activity;
				var lampLight = Math.pow(light, 0.52);
				var lightDrive = clamp((lampLight - 0.004) / 0.996, 0.0, 1.0);
				var bandColor = sampleBandColor(angleT);
				var neighborColor = sampleBandColor(clamp(angleT + (rightValue - leftValue) * 0.10, 0.0, 1.0));
				if (lightDrive <= 0.0)
				{
					panelLayer.clearTile(column, row);
					glowLayer.clearTile(column, row);
					coreLayer.clearTile(column, row);
					continue;
				}

				var lampColor = mixColor(mixColor(accent, bandColor, 0.78 + waveStrength * 0.10), neighborColor, 0.12 + neighborStrength * 0.18);
				var hotColor = mixColor(lampColor, COLOR_WHITE, 0.26 + crestMask * 0.30 + centerPulseMask * 0.26 + peakValue * 0.16);
				var panelColor = mixColor(
					mixColor(0x071018, lampColor, 0.78 + fillMask * 0.14 + innerGlowMask * 0.10),
					hotColor,
					0.24 + lightDrive * 0.18 + fillMask * 0.16 + crestMask * 0.14 + centerPulseMask * 0.12
				);
				var glowColor = mixColor(mixColor(lampColor, neighborColor, 0.16 + haloMask * 0.18), COLOR_WHITE, 0.18 + crestMask * 0.12 + centerPulseMask * 0.12);
				var coreColor = mixColor(hotColor, COLOR_WHITE, 0.58 + crestMask * 0.22 + centerPulseMask * 0.22);
				var panelAlpha = clamp((0.82 + lightDrive * 0.14 + crestMask * 0.06 + centerPulseMask * 0.06)
					* (0.74 + signalGate * 0.26), 0.0, 1.0);
				var glowAlpha = clamp((0.10 + fillMask * 0.20 + crestMask * 0.68 + haloMask * 0.42 + innerGlowMask * 0.20 + centerPulseMask * 0.24)
					* (0.74 + activity * 0.72) * lightDrive, 0.0, 1.0);
				var coreAlpha = clamp((0.04 + crestMask * 0.46 + centerPulseMask * 1.02 + peakValue * 0.16 + visualTransient * 0.10)
					* (0.60 + activity * 0.52) * lightDrive, 0.0, 1.0);
				panelLayer.setTile(column, row, 0, 0, panelColor, panelAlpha);
				glowLayer.setTile(column, row, 0, 0, glowColor, glowAlpha);
				coreLayer.setTile(column, row, 0, 0, coreColor, coreAlpha);
			}
		}
		coreLayer.endEdit();
		glowLayer.endEdit();
		panelLayer.endEdit();
	}

	private function getTopGridPanelTexture():Texture
	{
		if (topGridPanelTexture == null)
		{
			topGridPanelTexture = createTopGridPanelTexture();
		}
		return topGridPanelTexture;
	}

	private function getTopGridOffTexture():Texture
	{
		if (topGridOffTexture == null)
		{
			topGridOffTexture = createTopGridOffTexture();
		}
		return topGridOffTexture;
	}

	private function getTopGridGlowTexture():Texture
	{
		if (topGridGlowTexture == null)
		{
			topGridGlowTexture = createTopGridGlowTexture();
		}
		return topGridGlowTexture;
	}

	private function getTopGridCoreTexture():Texture
	{
		if (topGridCoreTexture == null)
		{
			topGridCoreTexture = createTopGridCoreTexture();
		}
		return topGridCoreTexture;
	}

	private function createTopGridPanelTexture():Texture
	{
		var bitmap = new BitmapData(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, true, 0x00000000);
		var center = (TOP_GRID_TILE_SIZE - 1.0) * 0.5;
		var innerHalf = (TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET * 2.0) * 0.5;

		for (y in 0...TOP_GRID_TILE_SIZE)
		{
			for (x in 0...TOP_GRID_TILE_SIZE)
			{
				var px = x + 0.5;
				var py = y + 0.5;
				var edgeDistance = Math.min(
					Math.min(px - TOP_GRID_TILE_INSET, TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET - px),
					Math.min(py - TOP_GRID_TILE_INSET, TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET - py)
				);
				if (edgeDistance <= -0.85) continue;

				var shapeMask = clamp((edgeDistance + 0.85) / 0.85, 0.0, 1.0);
				var nx = innerHalf > 0.0 ? (px - center) / innerHalf : 0.0;
				var ny = innerHalf > 0.0 ? (py - center) / innerHalf : 0.0;
				var radial = clamp(1.0 - Math.sqrt(nx * nx + ny * ny), 0.0, 1.0);
				var highlight = clamp(1.0 - Math.sqrt(nx * nx * 0.72 + (ny + 0.34) * (ny + 0.34) * 1.30), 0.0, 1.0);
				var verticalGlow = clamp(1.0 - Math.abs(ny + 0.12) * 1.08, 0.0, 1.0);
				var edgeSoftness = clamp(edgeDistance / 2.6, 0.0, 1.0);
				var tone = clamp(0.26 + edgeSoftness * 0.18 + radial * 0.22 + highlight * 0.26 + verticalGlow * 0.12, 0.0, 1.0);
				var alpha = clamp(shapeMask * (0.82 + edgeSoftness * 0.10 + radial * 0.06 + highlight * 0.04), 0.0, 1.0);
				var channel = Std.int(tone * 255.0);
				bitmap.setPixel32(x, y, (Std.int(alpha * 255.0) << 24) | (channel << 16) | (channel << 8) | channel);
			}
		}

		return bitmap.toTexture();
	}

	private function createTopGridOffTexture():Texture
	{
		var bitmap = new BitmapData(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, true, 0x00000000);
		var center = (TOP_GRID_TILE_SIZE - 1.0) * 0.5;
		var innerHalf = (TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET * 2.0) * 0.5;

		for (y in 0...TOP_GRID_TILE_SIZE)
		{
			for (x in 0...TOP_GRID_TILE_SIZE)
			{
				var px = x + 0.5;
				var py = y + 0.5;
				var edgeDistance = Math.min(
					Math.min(px - TOP_GRID_TILE_INSET, TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET - px),
					Math.min(py - TOP_GRID_TILE_INSET, TOP_GRID_TILE_SIZE - TOP_GRID_TILE_INSET - py)
				);
				if (edgeDistance <= -0.85) continue;

				var shapeMask = clamp((edgeDistance + 0.85) / 0.85, 0.0, 1.0);
				var nx = innerHalf > 0.0 ? (px - center) / innerHalf : 0.0;
				var ny = innerHalf > 0.0 ? (py - center) / innerHalf : 0.0;
				var radial = clamp(1.0 - Math.sqrt(nx * nx + ny * ny), 0.0, 1.0);
				var edgeSoftness = clamp(edgeDistance / 2.4, 0.0, 1.0);
				var tone = clamp(0.42 + edgeSoftness * 0.12 + radial * 0.08, 0.0, 1.0);
				var alpha = clamp(shapeMask * (0.88 + edgeSoftness * 0.08 + radial * 0.04), 0.0, 1.0);
				var channel = Std.int(tone * 255.0);
				bitmap.setPixel32(x, y, (Std.int(alpha * 255.0) << 24) | (channel << 16) | (channel << 8) | channel);
			}
		}

		return bitmap.toTexture();
	}

	private function createTopGridGlowTexture():Texture
	{
		var bitmap = new BitmapData(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, true, 0x00000000);
		var center = (TOP_GRID_TILE_SIZE - 1.0) * 0.5;
		var radiusScale = TOP_GRID_TILE_SIZE * 0.5;

		for (y in 0...TOP_GRID_TILE_SIZE)
		{
			for (x in 0...TOP_GRID_TILE_SIZE)
			{
				var nx = (x + 0.5 - center) / radiusScale;
				var ny = (y + 0.5 - center) / radiusScale;
				var radius = Math.sqrt(nx * nx + ny * ny);
				var halo = clamp(1.0 - radius / 0.98, 0.0, 1.0);
				var core = clamp(1.0 - radius / 0.62, 0.0, 1.0);
				var beam = clamp(1.0 - Math.abs(ny) * 1.12, 0.0, 1.0) * clamp(1.0 - Math.abs(nx) * 0.84, 0.0, 1.0);
				var alpha = clamp(Math.pow(halo, 2.35) * 0.56 + Math.pow(core, 1.4) * 0.28 + beam * 0.16, 0.0, 1.0);
				if (alpha <= 0.003) continue;

				var channel = Std.int(clamp(0.74 + core * 0.26, 0.0, 1.0) * 255.0);
				bitmap.setPixel32(x, y, (Std.int(alpha * 255.0) << 24) | (channel << 16) | (channel << 8) | channel);
			}
		}

		return bitmap.toTexture();
	}

	private function createTopGridCoreTexture():Texture
	{
		var bitmap = new BitmapData(TOP_GRID_TILE_SIZE, TOP_GRID_TILE_SIZE, true, 0x00000000);
		var center = (TOP_GRID_TILE_SIZE - 1.0) * 0.5;
		var radiusScale = TOP_GRID_TILE_SIZE * 0.5;

		for (y in 0...TOP_GRID_TILE_SIZE)
		{
			for (x in 0...TOP_GRID_TILE_SIZE)
			{
				var nx = (x + 0.5 - center) / radiusScale;
				var ny = (y + 0.5 - center) / radiusScale;
				var radius = Math.sqrt(nx * nx + ny * ny);
				var roundCore = clamp(1.0 - radius / 0.44, 0.0, 1.0);
				var squareCore = clamp(1.0 - Math.max(Math.abs(nx), Math.abs(ny)) / 0.32, 0.0, 1.0);
				var scanLine = clamp(1.0 - Math.abs(ny + 0.06) / 0.28, 0.0, 1.0) * clamp(1.0 - Math.abs(nx) / 0.60, 0.0, 1.0);
				var alpha = clamp(Math.pow(roundCore, 1.45) * 0.54 + Math.pow(squareCore, 2.0) * 0.34 + scanLine * 0.20, 0.0, 1.0);
				if (alpha <= 0.004) continue;

				var channel = Std.int(clamp(0.86 + roundCore * 0.14, 0.0, 1.0) * 255.0);
				bitmap.setPixel32(x, y, (Std.int(alpha * 255.0) << 24) | (channel << 16) | (channel << 8) | channel);
			}
		}

		return bitmap.toTexture();
	}

	private function updateWaveRibbonFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var segments = faceRibbonSegments[faceIndex];
		var dots = faceRibbonDots[faceIndex];
		if ((segments == null || segments.length == 0) && (dots == null || dots.length == 0)) return;

		var accent = faceAccentColors[faceIndex];
		var activity = 0.24 + visualActivity * 0.76;
		var centerY = PANEL_CENTER_Y + 8.0 - faceEnergy * 12.0;
		var waveWidth = PANEL_WIDTH - 24.0;
		var waveStartX = PANEL_X + 12.0;
		var amplitude = 18.0 + faceEnergy * 26.0 + facePeak * 14.0;
		var previousX = 0.0;
		var previousY = 0.0;

		for (pointIndex in 0...dots.length)
		{
			var t = dots.length <= 1 ? 0.0 : pointIndex / (dots.length - 1.0);
			var bandPosition = t * (visualBands.length - 1.0);
			var bandIndex = Std.int(Math.floor(bandPosition));
			var bandMix = bandPosition - bandIndex;
			var nextIndex = bandIndex + 1 < visualBands.length ? bandIndex + 1 : bandIndex;
			var bandValue = visualBands[bandIndex] * (1.0 - bandMix) + visualBands[nextIndex] * bandMix;
			var lagValue = visualLagBands[bandIndex] * (1.0 - bandMix) + visualLagBands[nextIndex] * bandMix;
			var peakValue = visualPeakBands[bandIndex] * (1.0 - bandMix) + visualPeakBands[nextIndex] * bandMix;
			var ribbonStrength = Math.pow(clamp(bandValue * 0.58 + lagValue * 0.26 + peakValue * 0.16, 0.0, 1.0), 0.80);
			var drift = Math.sin(time * 0.84 + t * Math.PI * 2.6 + faceIndex * 0.34) * (10.0 + faceEnergy * 12.0) * 0.36;
			var harmonic = Math.sin(time * 1.42 + t * Math.PI * 5.1 + faceIndex * 0.21) * (3.0 + visualHigh * 6.0) * 0.22;
			var x = waveStartX + t * waveWidth;
			var y = centerY + drift * activity + harmonic - ribbonStrength * amplitude * 0.24;

			var dot = dots[pointIndex];
			dot.width = 6.0 + ribbonStrength * 10.0 + visualTransient * 4.0;
			dot.height = dot.width;
			dot.x = x - dot.width * 0.5;
			dot.y = y - dot.height * 0.5;
			dot.alpha = (0.12 + ribbonStrength * 0.38 + facePeak * 0.14) * activity;
			dot.color = mixColor(sampleBandColor(t), COLOR_WHITE, 0.10 + visualHigh * 0.10);

			if (pointIndex > 0 && pointIndex - 1 < segments.length)
			{
				var segment = segments[pointIndex - 1];
				var dx = x - previousX;
				var dy = y - previousY;
				var length = Math.sqrt(dx * dx + dy * dy);
				segment.width = Math.max(10.0, length);
				segment.height = 2.0 + ribbonStrength * 3.2 + visualTransient * 0.9;
				segment.x = previousX;
				segment.y = previousY;
				segment.rotation = Math.atan2(dy, dx);
				segment.alpha = (0.10 + ribbonStrength * 0.34 + faceEnergy * 0.10) * activity;
				segment.color = mixColor(accent, sampleBandColor(t), 0.16 + visualMid * 0.08);
			}

			previousX = x;
			previousY = y;
		}
	}

	private function updateElectricPlasmaFace(faceIndex:Int, faceEnergy:Float, facePeak:Float):Void
	{
		var segments = faceRibbonSegments[faceIndex];
		if (segments == null || segments.length == 0) return;

		var accent = faceAccentColors[faceIndex];
		var tint = faceTintColors[faceIndex];
		var activity = 0.28 + visualActivity * 0.72;
		var layerCount = 3;
		var segmentsPerLayer = Std.int(segments.length / layerCount);
		if (segmentsPerLayer <= 0) return;

		var waveWidth = PANEL_WIDTH - 18.0;
		var waveStartX = PANEL_X + 9.0;
		var centerY = PANEL_CENTER_Y + 6.0 - visualBass * 4.0 - faceEnergy * 6.0;
		var amplitude = 16.0 + faceEnergy * 18.0 + facePeak * 14.0 + visualTransient * 12.0;

		for (layerIndex in 0...layerCount)
		{
			var previousX = 0.0;
			var previousY = 0.0;
			var layerWeight = 1.0 - layerIndex * 0.22;
			var layerOffset = (layerIndex - (layerCount - 1.0) * 0.5) * (5.0 + facePeak * 8.0);
			var layerJitter = 1.8 + layerIndex * 0.8;
			for (pointIndex in 0...(segmentsPerLayer + 1))
			{
				var t = segmentsPerLayer <= 0 ? 0.0 : pointIndex / segmentsPerLayer;
				var bandPosition = t * (visualBands.length - 1.0);
				var bandIndex = Std.int(Math.floor(bandPosition));
				var bandMix = bandPosition - bandIndex;
				var nextIndex = bandIndex + 1 < visualBands.length ? bandIndex + 1 : bandIndex;
				var bandValue = visualBands[bandIndex] * (1.0 - bandMix) + visualBands[nextIndex] * bandMix;
				var lagValue = visualLagBands[bandIndex] * (1.0 - bandMix) + visualLagBands[nextIndex] * bandMix;
				var peakValue = visualPeakBands[bandIndex] * (1.0 - bandMix) + visualPeakBands[nextIndex] * bandMix;
				var shaped = Math.pow(clamp(bandValue * 0.54 + lagValue * 0.24 + peakValue * 0.22, 0.0, 1.0), 0.78 + layerIndex * 0.08);
				var carrier = Math.sin(time * (0.92 + layerIndex * 0.16) + t * Math.PI * (2.6 + layerIndex * 0.9) + faceIndex * 0.30) * (8.0 + faceEnergy * 10.0);
				var harmonic = Math.sin(time * (2.4 + layerIndex * 0.44) + t * Math.PI * (7.0 + layerIndex * 1.6) + faceIndex * 0.52) * (1.8 + visualHigh * 7.0 + visualTransient * 10.0) * layerJitter;
				var crackle = Math.sin(time * (5.6 + layerIndex * 0.8) + t * Math.PI * 15.0 + faceIndex * 0.66) * (visualSpark * 8.0 + visualTransient * 12.0) * 0.24;
				var x = waveStartX + t * waveWidth;
				var y = centerY + layerOffset + carrier * 0.24 + harmonic * 0.22 + crackle - shaped * amplitude * (0.24 + layerWeight * 0.08);

				if (pointIndex > 0)
				{
					var segmentIndex = layerIndex * segmentsPerLayer + pointIndex - 1;
					var segment = segments[segmentIndex];
					var dx = x - previousX;
					var dy = y - previousY;
					var length = Math.sqrt(dx * dx + dy * dy);
					segment.width = Math.max(10.0, length);
					segment.height = 2.6 + shaped * 3.4 + visualTransient * 1.8 + layerWeight * 1.1;
					segment.x = previousX;
					segment.y = previousY;
					segment.rotation = Math.atan2(dy, dx);
					segment.alpha = (0.18 + shaped * 0.42 + facePeak * 0.16 + visualTransient * 0.18) * activity * layerWeight;
					segment.color = mixColor(mixColor(accent, tint, 0.22 + layerIndex * 0.18), COLOR_WHITE, 0.10 + peakValue * 0.16 + visualTransient * 0.16);
				}

				previousX = x;
				previousY = y;
			}
		}
	}

	private function updateHeroVisualizer():Void
	{
		var activity = 0.18 + visualActivity * 0.82;
		for (faceIndex in 0...faceHeroWaveSegments.length)
		{
			var waveSegments = faceHeroWaveSegments[faceIndex];
			var waveDots = faceHeroWaveDots[faceIndex];
			var haloOuter = faceHeroHaloOuters[faceIndex];
			var haloInner = faceHeroHaloInners[faceIndex];
			var coreGlow = faceHeroCoreGlows[faceIndex];
			var corePulse = faceHeroCorePulses[faceIndex];
			var horizonBeam = faceHeroHorizonBeams[faceIndex];
			var crossBeam = faceHeroCrossBeams[faceIndex];
			var diagonalAccentA = faceHeroDiagonalAccentsA[faceIndex];
			var diagonalAccentB = faceHeroDiagonalAccentsB[faceIndex];
			var beatFlash = faceHeroBeatFlashes[faceIndex];
			if (waveSegments == null || waveSegments.length == 0 || waveDots == null || waveDots.length == 0 || coreGlow == null || corePulse == null || haloOuter == null || haloInner == null || horizonBeam == null || crossBeam == null || diagonalAccentA == null || diagonalAccentB == null || beatFlash == null) continue;

			var centerY = PANEL_Y + PANEL_HEIGHT * 0.34 - visualBass * 6.0 - visualPulse * 3.0;
			var waveWidth = PANEL_WIDTH - 26.0;
			var waveStartX = PANEL_X + 13.0;
			var amplitude = 8.0 + visualBass * 18.0 + visualMid * 14.0 + visualSpark * 10.0;
			var previousX = 0.0;
			var previousY = 0.0;

			for (pointIndex in 0...WAVE_POINT_COUNT)
			{
				var t = WAVE_POINT_COUNT <= 1 ? 0.0 : pointIndex / (WAVE_POINT_COUNT - 1.0);
				var bandPosition = t * (visualBands.length - 1);
				var bandIndex = Std.int(Math.floor(bandPosition));
				var bandMix = bandPosition - bandIndex;
				var nextIndex = bandIndex + 1 < visualBands.length ? bandIndex + 1 : bandIndex;
				var bandValue = visualBands[bandIndex] * (1.0 - bandMix) + visualBands[nextIndex] * bandMix;
				var lagValue = visualLagBands[bandIndex] * (1.0 - bandMix) + visualLagBands[nextIndex] * bandMix;
				var peakValue = visualPeakBands[bandIndex] * (1.0 - bandMix) + visualPeakBands[nextIndex] * bandMix;
				var shaped = Math.pow(clamp(bandValue * 0.66 + lagValue * 0.20 + peakValue * 0.14, 0.0, 1.0), 0.62);
				var ribbon = Math.sin(time * 3.1 + t * Math.PI * 2.6 + faceIndex * 0.18) * (visualHigh * 2.2 + visualSpark * 1.8) * activity;
				var x = waveStartX + t * waveWidth;
				var y = centerY - shaped * amplitude + ribbon;

				var dot = waveDots[pointIndex];
				dot.width = 5.0 + shaped * 9.0 + visualTransient * 6.0;
				dot.height = dot.width;
				dot.x = x - dot.width * 0.5;
				dot.y = y - dot.height * 0.5;
				dot.alpha = 0.04 + shaped * 0.28 + visualTransient * 0.12;
				dot.color = mixColor(sampleBandColor(t), COLOR_WHITE, visualHigh * 0.18);

				if (pointIndex > 0)
				{
					var segment = waveSegments[pointIndex - 1];
					var dx = x - previousX;
					var dy = y - previousY;
					var length = Math.sqrt(dx * dx + dy * dy);
					segment.width = Math.max(10.0, length);
					segment.height = 2.0 + shaped * 2.8 + visualTransient * 1.2;
					segment.x = previousX;
					segment.y = previousY;
					segment.rotation = Math.atan2(dy, dx);
					segment.alpha = 0.06 + shaped * 0.22 + visualTransient * 0.12;
					segment.color = mixColor(sampleBandColor(t), COLOR_CYAN, 0.16);
				}

				previousX = x;
				previousY = y;
			}

			var primaryColor = mixColor(COLOR_CYAN, COLOR_VIOLET, 0.34 + Math.sin(time * 0.32 + faceIndex * 0.24) * 0.08);
			var secondaryColor = mixColor(COLOR_BLUE, COLOR_WHITE, 0.26 + visualHigh * 0.12);

			haloOuter.width = 140.0 + visualBass * 24.0 + visualPulse * 20.0;
			haloOuter.height = haloOuter.width;
			haloOuter.x = -haloOuter.width * 0.5;
			haloOuter.y = PANEL_CENTER_Y - haloOuter.height * 0.5;
			haloOuter.color = mixColor(primaryColor, secondaryColor, 0.32);
			haloOuter.alpha = 0.06 + visualLevel * 0.14 + visualPulse * 0.18;
			haloOuter.rotation += (0.0008 + visualSpark * 0.006) * activity;

			haloInner.width = 72.0 + visualMid * 12.0 + visualPulse * 10.0;
			haloInner.height = haloInner.width;
			haloInner.x = -haloInner.width * 0.5;
			haloInner.y = PANEL_CENTER_Y - haloInner.height * 0.5;
			haloInner.color = mixColor(COLOR_WHITE, primaryColor, 0.28);
			haloInner.alpha = 0.06 + visualMid * 0.12 + visualPulse * 0.14;
			haloInner.rotation -= (0.0010 + visualHigh * 0.008) * activity;

			coreGlow.width = 64.0 + visualBass * 18.0 + visualPulse * 18.0;
			coreGlow.height = coreGlow.width;
			coreGlow.x = -coreGlow.width * 0.5;
			coreGlow.y = PANEL_CENTER_Y - coreGlow.height * 0.5;
			coreGlow.color = mixColor(primaryColor, COLOR_WHITE, 0.24);
			coreGlow.alpha = 0.10 + visualLevel * 0.16 + visualPulse * 0.18;

			corePulse.width = 22.0 + visualPulse * 18.0 + visualTransient * 12.0;
			corePulse.height = corePulse.width;
			corePulse.x = -corePulse.width * 0.5;
			corePulse.y = PANEL_CENTER_Y - corePulse.height * 0.5;
			corePulse.alpha = 0.10 + visualPulse * 0.24 + visualTransient * 0.24;

			horizonBeam.width = 96.0 + visualMid * 28.0 + visualPulse * 18.0;
			horizonBeam.x = -horizonBeam.width * 0.5;
			horizonBeam.y = PANEL_CENTER_Y - visualPulse * 4.0;
			horizonBeam.alpha = 0.08 + visualMid * 0.12 + visualPulse * 0.12;

			crossBeam.height = 72.0 + visualHigh * 12.0 + visualPulse * 10.0;
			crossBeam.y = PANEL_CENTER_Y - crossBeam.height * 0.5;
			crossBeam.alpha = 0.06 + visualHigh * 0.14 + visualPulse * 0.12;

			diagonalAccentA.width = 62.0 + visualSpark * 18.0 + visualPulse * 10.0;
			diagonalAccentA.x = -diagonalAccentA.width * 0.5;
			diagonalAccentA.y = PANEL_CENTER_Y;
			diagonalAccentA.alpha = 0.05 + visualSpark * 0.14 + visualPulse * 0.10;
			diagonalAccentA.rotation = -0.72 - visualPulse * 0.16;

			diagonalAccentB.width = 62.0 + visualSpark * 18.0 + visualPulse * 10.0;
			diagonalAccentB.x = -diagonalAccentB.width * 0.5;
			diagonalAccentB.y = PANEL_CENTER_Y;
			diagonalAccentB.alpha = 0.05 + visualSpark * 0.14 + visualPulse * 0.10;
			diagonalAccentB.rotation = 0.72 + visualPulse * 0.16;

			beatFlash.width = PANEL_WIDTH + 44.0 + visualTransient * 24.0;
			beatFlash.height = 18.0 + visualTransient * 16.0;
			beatFlash.x = -beatFlash.width * 0.5;
			beatFlash.y = PANEL_CENTER_Y - 8.0 - beatFlash.height * 0.5;
			beatFlash.color = mixColor(COLOR_WHITE, COLOR_GOLD, 0.34);
			beatFlash.alpha = 0.02 + visualTransient * 0.28 + visualBass * 0.06;
		}
	}

	private function updateAudioCubePresentation():Void
	{
		var bassKick = Math.pow(clamp(visualBass, 0.0, 1.0), 0.72);
		var kickDrive = Math.pow(clamp(visualKick, 0.0, 1.0), 0.72);
		var midDrive = Math.pow(clamp(visualMid, 0.0, 1.0), 0.76);
		var highShimmer = Math.pow(clamp(visualHigh, 0.0, 1.0), 0.84);
		var pulseKick = Math.pow(clamp(visualPulse, 0.0, 1.0), 0.74);
		var transientKick = Math.pow(clamp(visualTransient, 0.0, 1.0), 0.78);
		var activity = 0.20 + visualActivity * 0.80;
		var quietGate = smoothVisualGate(visualActivity, 0.042, 0.105);
		var bodyPulse = clamp(bassKick * 0.46 + kickDrive * 0.30 + pulseKick * 0.38 + midDrive * 0.14 + transientKick * 0.10, 0.0, 1.0);
		var cubeScale = 0.93 + bodyPulse * 0.30;
		var cubeScaleX = cubeScale * (1.0 + bassKick * 0.050 + pulseKick * 0.016 - transientKick * 0.010);
		var cubeScaleY = cubeScale * (1.0 - bassKick * 0.082 + pulseKick * 0.034 - kickDrive * 0.016);
		var cubeScaleZ = cubeScale * (1.0 + bassKick * 0.064 + pulseKick * 0.026 + kickDrive * 0.012);
		var primaryColor = mixColor(COLOR_CYAN, COLOR_VIOLET, 0.28 + Math.sin(time * 0.24) * 0.06);
		var secondaryColor = mixColor(COLOR_BLUE, COLOR_WHITE, 0.18 + highShimmer * 0.12);

		cubeAura.rotation = 0.0;
		cubeAura.color = mixColor(primaryColor, secondaryColor, 0.22);
		cubeAura.alpha = (0.05 + visualLevel * 0.08 + pulseKick * 0.12 + kickDrive * 0.08) * activity * (0.34 + quietGate * 0.66);
		cubeAura.scaleX = 1.0 + (visualLevel * 0.14 + pulseKick * 0.22 + bassKick * 0.14 + kickDrive * 0.10) * activity;
		cubeAura.scaleY = 1.0 + (visualMid * 0.10 + pulseKick * 0.18 + highShimmer * 0.05 + kickDrive * 0.08) * activity;

		cubeFloorGlow.color = mixColor(primaryColor, COLOR_WHITE, 0.12);
		cubeFloorGlow.alpha = (0.02 + bassKick * 0.10 + pulseKick * 0.08 + kickDrive * 0.06) * activity * (0.34 + quietGate * 0.66);
		cubeFloorGlow.scaleX = 1.0 + (bassKick * 0.28 + pulseKick * 0.16 + kickDrive * 0.08) * activity;
		cubeFloorGlow.scaleY = 1.0 + (midDrive * 0.10 + pulseKick * 0.06 + kickDrive * 0.04) * activity;

		cubeRig.x = 454.0;
		cubeRig.y = 318.0 - bodyPulse * 7.0;
		cubeRig.scaleX = cubeScaleX;
		cubeRig.scaleY = cubeScaleY;
		cubeRig.scaleZ = cubeScaleZ;
		cubeRig.rotationX = rotationXValue;
		cubeRig.rotationY = rotationYValue;
		cubeRig.rotationZ = 0.0;
		cubeRig.z = depthValue;

		if (innerCube != null)
		{
			innerCube.visible = false;
		}
		if (innerCubeGlow != null)
		{
			innerCubeGlow.alpha = 0.0;
		}
		if (innerCubeCore != null)
		{
			innerCubeCore.alpha = 0.0;
		}

		resetAudioFaceTransforms();
		if (audioFrontFace != null) audioFrontFace.alpha = 1.0;
		if (audioBackFace != null) audioBackFace.alpha = 1.0;
		if (audioRightFace != null) audioRightFace.alpha = 1.0;
		if (audioLeftFace != null) audioLeftFace.alpha = 1.0;
		if (audioTopFace != null) audioTopFace.alpha = 1.0;
		if (audioBottomFace != null) audioBottomFace.alpha = 1.0;
	}

	private function updateAudioAtmosphere(dt:Float):Void
	{
		var bassKick = Math.pow(clamp(visualBass, 0.0, 1.0), 0.72);
		var pulseKick = Math.pow(clamp(visualPulse, 0.0, 1.0), 0.74);
		var kickDrive = Math.pow(clamp(visualKick, 0.0, 1.0), 0.72);
		var onsetDrive = Math.pow(clamp(visualOnset, 0.0, 1.0), 0.78);
		var highShimmer = Math.pow(clamp(visualHigh, 0.0, 1.0), 0.84);
		var transientKick = Math.pow(clamp(visualTransient, 0.0, 1.0), 0.78);
		var activity = 0.12 + visualActivity * 0.88;
		var impactDrive = Math.max(pulseKick, transientKick);
		var atmosphereGate = smoothVisualGate(Math.max(visualActivity, Math.max(kickDrive * 0.96, onsetDrive * 0.60)), 0.042, 0.112);
		if (atmosphereGate < 0.06) atmosphereGate = 0.0;
		var rhythmDrive = clamp(kickDrive * 0.92 + bassKick * 0.24 + pulseKick * 0.20, 0.0, 1.0);
		var rhythmImpulse = clamp(
			Math.max(0.0, rhythmDrive - previousRhythmDrive * 0.86) * 2.35
			+ Math.max(0.0, onsetDrive - backgroundRhythmPulse * 0.76) * 0.32,
			0.0,
			1.0
		);
		var rhythmRise = 1.0 - Math.pow(0.12, dt * 60.0);
		var rhythmFall = 1.0 - Math.pow(0.94, dt * 60.0);
		var rhythmSustain = clamp(rhythmDrive * (0.26 + kickDrive * 0.18), 0.0, 1.0);
		var rhythmTarget = Math.max(rhythmSustain, clamp(rhythmDrive * 0.56 + rhythmImpulse * 1.14, 0.0, 1.0));
		var backgroundColorDrift = time * 0.030;
		backgroundRhythmPulse = approachVisualValue(backgroundRhythmPulse, rhythmTarget, rhythmRise, rhythmFall);
		if (rhythmImpulse > 0.10 && rhythmDrive > 0.14)
		{
			backgroundRhythmPulse = Math.max(backgroundRhythmPulse, Math.min(1.0, 0.40 + rhythmDrive * 0.54 + rhythmImpulse * 0.48));
		}
		if (backgroundRhythmPulse < 0.012) backgroundRhythmPulse = 0.0;
		previousRhythmDrive = rhythmDrive;
		if (backgroundHalo != null)
		{
			backgroundHalo.color = samplePlasmaColor(0.52 + visualHigh * 0.06 - bassKick * 0.04, visualLevel, onsetDrive * 0.42, bassKick, onsetDrive, backgroundRhythmPulse, backgroundColorDrift + 0.10);
			backgroundHalo.alpha = (0.10 + visualLevel * 0.18 + pulseKick * 0.12 + bassKick * 0.08 + backgroundRhythmPulse * 0.24) * activity * atmosphereGate;
			backgroundHalo.scaleX = 1.0 + (visualLevel * 0.14 + pulseKick * 0.12 + bassKick * 0.08 + backgroundRhythmPulse * 0.28) * activity * atmosphereGate;
			backgroundHalo.scaleY = 1.0 + (visualLevel * 0.12 + pulseKick * 0.10 + bassKick * 0.06 + backgroundRhythmPulse * 0.22) * activity * atmosphereGate;
			backgroundHalo.visible = backgroundHalo.alpha > 0.002;
		}
		updateBackgroundWave(true);

		ringCooldown -= dt;
		if (ringCooldown <= 0.0 && impactDrive > 0.58 && impactDrive - previousPulseKick > 0.08)
		{
			triggerBeatRing();
			ringCooldown = 0.28;
		}
		if (cubeImpactEchoLife > 0.0)
		{
			cubeImpactEchoLife = Math.max(0.0, cubeImpactEchoLife - dt * 5.4);
			if (cubeImpactEcho != null)
			{
				cubeImpactEcho.visible = false;
				cubeImpactEcho.alpha = 0.0;
			}
		}
		else if (cubeImpactEcho != null)
		{
			cubeImpactEcho.alpha = 0.0;
			cubeImpactEcho.visible = false;
		}
		if (impactDrive > 0.66 && impactDrive - previousPulseKick > 0.12) {}
		previousPulseKick = impactDrive;

		for (index in 0...beatRings.length)
		{
			var ring = beatRings[index];
			var life = beatRingLives[index];
			if (life <= 0.0)
			{
				ring.alpha = 0.0;
				ring.visible = false;
				continue;
			}
			life -= dt * 1.4;
			if (life < 0.0) life = 0.0;
			beatRingLives[index] = life;
			var t = 1.0 - life;
			var size = 220.0 + t * 420.0;
			ring.width = size;
			ring.height = size;
			ring.x = 454.0 - size * 0.5;
			ring.y = 306.0 - size * 0.5;
			ring.color = mixColor(
				sampleBackgroundPaletteColor(backgroundColorDrift + 0.16 + t * 0.22 + transientKick * 0.10),
				COLOR_WHITE,
				0.10 + transientKick * 0.08
			);
			ring.alpha = (0.08 + transientKick * 0.14 + backgroundRhythmPulse * 0.12) * life * life * atmosphereGate;
			ring.visible = ring.alpha > 0.002;
		}
	}

	private function updateBackgroundWave(audioMode:Bool):Void
	{
		if (backgroundWaveLayer == null || backgroundWaveBackMaterial == null || backgroundWaveFrontMaterial == null) return;

		var activity = visualActivity;
		var levelDrive = Math.pow(clamp(visualLevel, 0.0, 1.0), 0.86);
		var bassDrive = Math.pow(clamp(visualBass, 0.0, 1.0), 0.78);
		var kickDrive = Math.pow(clamp(visualKick, 0.0, 1.0), 0.72);
		var onsetDrive = Math.pow(clamp(visualOnset, 0.0, 1.0), 0.78);
		var highDrive = Math.pow(clamp(visualHigh + visualSpark * 0.34, 0.0, 1.0), 0.86);
		var rhythmDrive = Math.pow(clamp(backgroundRhythmPulse, 0.0, 1.0), 0.82);
		var motionSource = Math.max(activity, Math.max(rhythmDrive * 0.96, Math.max(kickDrive * 0.86, onsetDrive * 0.58)));
		var quietGate = smoothVisualGate(motionSource, 0.040, 0.132);
		if (quietGate < 0.05) quietGate = 0.0;

		if (!audioMode || !root.visible || quietGate <= 0.0)
		{
			backgroundWaveLayer.alpha = 0.0;
			backgroundWaveLayer.visible = false;
			if (backgroundWaveBackImage != null)
			{
				backgroundWaveBackImage.alpha = 0.0;
				backgroundWaveBackImage.visible = false;
			}
			if (backgroundWaveFrontImage != null)
			{
				backgroundWaveFrontImage.alpha = 0.0;
				backgroundWaveFrontImage.visible = false;
			}
			return;
		}

		var backgroundColorDrift = time * 0.030;
		var layerAlpha = (0.32 + levelDrive * 0.22 + kickDrive * 0.12 + onsetDrive * 0.10 + rhythmDrive * 0.24) * quietGate;
		var backAlpha = layerAlpha * (0.62 + bassDrive * 0.22 + rhythmDrive * 0.10);
		var frontAlpha = layerAlpha * (0.48 + onsetDrive * 0.18 + highDrive * 0.12 + kickDrive * 0.08);
		var backScale = 1.0 + bassDrive * 0.04 + rhythmDrive * 0.04;
		var frontScale = 1.0 + onsetDrive * 0.03 + highDrive * 0.02 + kickDrive * 0.02;

		var backColorA = sampleBackgroundPaletteColor(backgroundColorDrift + 0.04 + rhythmDrive * 0.08);
		var backColorB = samplePlasmaColor(0.22 + bassDrive * 0.08, levelDrive, onsetDrive * 0.24, kickDrive, onsetDrive, rhythmDrive, backgroundColorDrift + 0.12);
		var backColorC = mixColor(sampleBackgroundPaletteColor(backgroundColorDrift + 0.32 + highDrive * 0.06), COLOR_WHITE, 0.10 + onsetDrive * 0.06);
		var frontColorA = samplePlasmaColor(0.48 + highDrive * 0.10, levelDrive, onsetDrive * 0.42, kickDrive, onsetDrive, rhythmDrive, backgroundColorDrift + 0.06);
		var frontColorB = mixColor(sampleBackgroundPaletteColor(backgroundColorDrift + 0.58 + rhythmDrive * 0.08), COLOR_CYAN, 0.18 + highDrive * 0.10);
		var frontColorC = mixColor(sampleBackgroundPaletteColor(backgroundColorDrift + 0.82 + kickDrive * 0.04), COLOR_WHITE, 0.14 + onsetDrive * 0.10 + kickDrive * 0.08);

		backgroundWaveLayer.visible = true;
		backgroundWaveLayer.alpha = 1.0;

		updateAtmosphereLayer(
			backgroundWaveBackImage,
			backgroundWaveBackMaterial,
			0.0,
			backAlpha,
			backScale,
			backScale * (1.0 + rhythmDrive * 0.02),
			-10.0 - rhythmDrive * 10.0,
			levelDrive,
			bassDrive,
			kickDrive,
			onsetDrive,
			highDrive,
			rhythmDrive,
			backColorA,
			backColorB,
			backColorC
		);
		updateAtmosphereLayer(
			backgroundWaveFrontImage,
			backgroundWaveFrontMaterial,
			1.0,
			frontAlpha,
			frontScale,
			frontScale * (1.0 + onsetDrive * 0.03),
			8.0 - kickDrive * 8.0,
			levelDrive,
			bassDrive,
			kickDrive,
			onsetDrive,
			highDrive,
			rhythmDrive,
			frontColorA,
			frontColorB,
			frontColorC
		);
	}

	private function triggerBeatRing():Void
	{
		for (index in 0...beatRingLives.length)
		{
			if (beatRingLives[index] <= 0.0)
			{
				beatRingLives[index] = 1.0;
				return;
			}
		}
		beatRingLives[0] = 1.0;
	}

	private function triggerCubeImpactEcho(strength:Float):Void
	{
		if (cubeImpactEcho == null) return;
		cubeImpactEchoLife = 1.0;
		cubeImpactEchoStrength = clamp(strength, 0.0, 1.0);
		cubeImpactEcho.visible = true;
		cubeImpactEcho.alpha = 0.0;
		cubeImpactEcho.x = cubeRig.x;
		cubeImpactEcho.y = cubeRig.y;
		cubeImpactEcho.z = cubeRig.z - 52.0;
		cubeImpactEcho.rotationX = cubeRig.rotationX;
		cubeImpactEcho.rotationY = cubeRig.rotationY;
		cubeImpactEcho.rotationZ = cubeRig.rotationZ;
		cubeImpactEcho.scaleX = cubeRig.scaleX * 1.02;
		cubeImpactEcho.scaleY = cubeRig.scaleY * 1.02;
		cubeImpactEcho.scaleZ = cubeRig.scaleZ * 1.02;
	}

	private function resetAudioFaceTransforms():Void
	{
		if (audioFrontFace != null) audioFrontFace.z = HALF_FACE;
		if (audioBackFace != null) audioBackFace.z = -HALF_FACE;
		if (audioRightFace != null) audioRightFace.x = HALF_FACE;
		if (audioLeftFace != null) audioLeftFace.x = -HALF_FACE;
		if (audioTopFace != null) audioTopFace.y = -HALF_FACE;
		if (audioBottomFace != null) audioBottomFace.y = HALF_FACE;
	}

	private function updateVisualGroups(dt:Float):Void
	{
		var bassCount = Std.int(Math.max(4.0, Math.ceil(visualBands.length * 0.12)));
		var midStart = bassCount;
		var midCount = Std.int(Math.max(6.0, Math.ceil(visualBands.length * 0.20)));
		var highStart = Std.int(Math.max(midStart + midCount, Math.floor(visualBands.length * 0.44)));
		var highCount = visualBands.length - highStart;
		var sparkStart = Std.int(Math.max(highStart, Math.floor(visualPeakBands.length * 0.68)));
		var sparkCount = visualPeakBands.length - sparkStart;
		var upperCount = visualBands.length - midStart;
		var bassTarget = averageBands(visualBands, 0, bassCount);
		var midTarget = averageBands(visualBands, midStart, midCount);
		var highTarget = averageBands(visualBands, highStart, highCount);
		var sparkTarget = averageBands(visualPeakBands, sparkStart, sparkCount);
		var transientTarget = clamp(
			visualPulse * 0.32
			+ averageBands(pulsePeakBands, 0, Std.int(Math.max(6.0, Math.ceil(pulsePeakBands.length * 0.14)))) * 0.14
			+ sparkTarget * 0.16
			+ Math.max(0.0, bassTarget - visualBass * 0.94) * 0.10,
			0.0,
			1.0
		);
		// Separate low-end body hits from broader transients so the background can swell on kicks
		// without turning every high-frequency detail into a giant vertical jump.
		var kickTarget = clamp(
			averageBands(pulsePeakBands, 0, Std.int(Math.max(4.0, Math.ceil(pulsePeakBands.length * 0.12)))) * 0.44
			+ Math.max(0.0, bassTarget - visualBass * 0.90) * 0.64
			+ visualPulse * 0.10,
			0.0,
			1.0
		);
		var onsetTarget = clamp(
			visualPulse * 0.40
			+ averageBands(pulsePeakBands, midStart, Std.int(Math.max(6.0, Math.ceil(upperCount * 0.78)))) * 0.26
			+ sparkTarget * 0.18
			+ Math.max(0.0, highTarget - visualHigh * 0.88) * 0.16,
			0.0,
			1.0
		);
		var rise = 1.0 - Math.pow(0.42, dt * 60.0);
		var fall = 1.0 - Math.pow(0.90, dt * 60.0);
		visualBass = approachVisualValue(visualBass, bassTarget, rise, fall);
		visualMid = approachVisualValue(visualMid, midTarget, rise, fall);
		visualHigh = approachVisualValue(visualHigh, highTarget, rise * 0.9, fall);
		visualSpark = approachVisualValue(visualSpark, sparkTarget, rise, fall);
		visualTransient = approachVisualValue(visualTransient, transientTarget, rise, fall * 0.82);
		visualKick = approachVisualValue(visualKick, kickTarget, rise * 1.06, fall * 0.84);
		visualOnset = approachVisualValue(visualOnset, onsetTarget, rise * 1.12, fall * 0.78);
		var activityTarget = clamp(
			Math.max(
				visualLevel,
				Math.max(
					bassTarget * 0.94 + kickTarget * 0.18 + transientTarget * 0.08,
					Math.max(midTarget * 0.74 + onsetTarget * 0.12, highTarget * 0.56 + sparkTarget * 0.10 + onsetTarget * 0.10)
				)
			),
			0.0,
			1.0
		);
		var activityRise = 1.0 - Math.pow(0.36, dt * 60.0);
		var activityFall = 1.0 - Math.pow(0.58, dt * 60.0);
		visualActivity = approachVisualValue(visualActivity, activityTarget, activityRise, activityFall);
		if (visualKick < 0.014) visualKick = 0.0;
		if (visualOnset < 0.012) visualOnset = 0.0;
		if (visualActivity < 0.014) visualActivity = 0.0;
	}

	private static function averageBands(values:Array<Float>, start:Int, count:Int):Float
	{
		if (values == null || values.length == 0 || count <= 0) return 0.0;
		var from = start < 0 ? 0 : start;
		if (from >= values.length) return 0.0;
		var to = from + count;
		if (to > values.length) to = values.length;
		var total = 0.0;
		for (index in from...to)
		{
			total += values[index];
		}
		return to > from ? total / (to - from) : 0.0;
	}

	private static inline function approachVisualValue(current:Float, target:Float, rise:Float, fall:Float):Float
	{
		return target > current
			? current + (target - current) * rise
			: current + (target - current) * fall;
	}

	private static inline function sampleInterpolatedValue(values:Array<Float>, position:Float):Float
	{
		if (values == null || values.length == 0) return 0.0;
		if (position <= 0.0) return values[0];
		var maxIndex = values.length - 1;
		if (position >= maxIndex) return values[maxIndex];
		var from = Std.int(Math.floor(position));
		var to = from + 1;
		var mix = position - from;
		return values[from] * (1.0 - mix) + values[to] * mix;
	}

	private static inline function smoothVisualGate(value:Float, start:Float, end:Float):Float
	{
		if (end <= start) return value > start ? 1.0 : 0.0;
		var t = clamp((value - start) / (end - start), 0.0, 1.0);
		return t * t * (3.0 - 2.0 * t);
	}

	private function loadAudioTracks():Void
	{
		primaryTrackSound = resolveSound(Assets.sound.music.heroImmortal);
		fallbackTrackSound = resolveSound(Assets.sound.music.ambientLoop);
		audioFallbackTried = false;

		if (primaryTrackSound != null)
		{
			applyTrack(primaryTrackSound, "Hero Immortal (CC-BY-SA 3.0)");
			return;
		}

		if (fallbackTrackSound != null)
		{
			applyTrack(fallbackTrackSound, "Ambient Loop");
			audioStatusMessage = "Primary track unavailable. Using ambient fallback.";
			audioFallbackTried = true;
			return;
		}

		audioReady = false;
		trackSound = null;
		trackAnalysis = null;
		trackAnalysisBuildJob = null;
		trackDuration = 0.0;
		trackSourceLabel = "";
		analysisModeLabel = "fallback";
		audioStatusMessage = "Music unavailable.";
		updateAnalysisProgressUI();
	}

	private function ensureAudioTrackPrepared():Bool
	{
		if (!audioTracksPrepared)
		{
			audioTracksPrepared = true;
			loadAudioTracks();
			ready = ready || audioReady || isTrackAnalysisPreparing();
		}
		return audioReady && !isTrackAnalysisPreparing();
	}

	private function isTrackAnalysisPreparing():Bool
	{
		return trackAnalysisBuildJob != null && !trackAnalysisBuildJob.isComplete;
	}

	private function queueAudioPlaybackAfterBuild(reset:Bool):Void
	{
		pendingAudioPlaybackAfterBuild = true;
		if (reset) pendingAudioPlaybackReset = true;
	}

	private function clearQueuedAudioPlayback():Void
	{
		pendingAudioPlaybackAfterBuild = false;
		pendingAudioPlaybackReset = false;
	}

	private function pumpTrackAnalysisBuild():Void
	{
		if (!isTrackAnalysisPreparing())
		{
			updateAnalysisProgressUI();
			return;
		}

		var focused = root.visible && isAudioMode();
		var budgetMs = focused ? TRACK_ANALYSIS_BUILD_FOCUS_BUDGET_MS : TRACK_ANALYSIS_BUILD_BUDGET_MS;
		var minUnits = focused ? TRACK_ANALYSIS_BUILD_FOCUS_MIN_UNITS : TRACK_ANALYSIS_BUILD_MIN_UNITS;
		trackAnalysisBuildJob.update(budgetMs, minUnits);

		if (trackAnalysisBuildJob.isComplete)
		{
			trackAnalysis = trackAnalysisBuildJob.analysis;
			audioReady = trackSound != null && trackAnalysis != null;
			analysisModeLabel = trackAnalysis != null && trackAnalysis.usesDecodedPcm ? "fft spectrum @ 60fps" : "fallback";
			var shouldStart = pendingAudioPlaybackAfterBuild && root.visible && isAudioMode() && audioReady;
			var reset = pendingAudioPlaybackReset;
			clearQueuedAudioPlayback();
			trackAnalysisBuildJob = null;
			updateAnalysisProgressUI();
			if (shouldStart)
			{
				startPlayback(reset);
			}
			else
			{
				updateTransportLabels();
			}
			return;
		}

		updateAnalysisProgressUI();
	}

	private function updateAnalysisProgressUI():Void
	{
		if (analysisProgressBar == null || analysisProgressField == null) return;
		var visible = isAudioMode() && isTrackAnalysisPreparing();
		analysisProgressBar.visible = visible;
		analysisProgressField.visible = visible;
		if (!visible) return;

		var percent = Std.int(Math.round(trackAnalysisBuildJob.progress * 100.0));
		analysisProgressBar.value = percent;
		analysisProgressField.text = "Analyzer prep: " + trackAnalysisBuildJob.stageLabel + " " + percent + "%";
	}

	private function resolveSound(ref):Sound
	{
		try
		{
			return cast ShowcaseAssetTools.requireSound(runtime, ref);
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private function applyTrack(sound:Sound, label:String):Void
	{
		trackSound = sound;
		trackSourceLabel = label;
		trackAnalysis = null;
		trackAnalysisBuildJob = sound != null ? ShowcaseAudioTrackAnalysis.beginBuild(sound, 60.0, BAR_COUNT) : null;
		if (trackAnalysisBuildJob != null && trackAnalysisBuildJob.isComplete)
		{
			trackAnalysis = trackAnalysisBuildJob.analysis;
			trackAnalysisBuildJob = null;
		}
		analysisModeLabel = trackAnalysis != null && trackAnalysis.usesDecodedPcm ? "fft spectrum @ 60fps" : (isTrackAnalysisPreparing() ? "preparing analyzer" : "fallback");
		trackDuration = trackAnalysis != null ? trackAnalysis.duration : (trackAnalysisBuildJob != null ? trackAnalysisBuildJob.duration : 0.0);
		if (trackDuration <= 0.0 && sound != null)
		{
			trackDuration = normalizeSoundLength(sound.length);
		}
		audioReady = sound != null && trackAnalysis != null;
		updateAnalysisProgressUI();
	}

	private function switchToFallbackTrack(reason:String):Bool
	{
		if (fallbackTrackSound == null || trackSound == fallbackTrackSound) return false;
		if (musicVoice != null)
		{
			musicVoice.stop();
			musicVoice = null;
		}
		applyTrack(fallbackTrackSound, "Ambient Loop");
		audioStatusMessage = reason;
		audioFallbackTried = true;
		return true;
	}

	private function setMediaMode(index:Int):Void
	{
		currentModeIndex = clampSliderIndex(index, MEDIA_MODES.length);
		if (currentModeIndex == MEDIA_MODE_AUDIO)
		{
			ensureAudioTrackPrepared();
		}
		if (videoCube != null) videoCube.visible = currentModeIndex == MEDIA_MODE_VIDEO;
		if (audioCube != null) audioCube.visible = currentModeIndex == MEDIA_MODE_AUDIO;
		if (motionButton != null)
		{
			motionButton.visible = false;
			motionButton.enabled = false;
		}
		if (modeDropDown != null && modeDropDown.selectedIndex != currentModeIndex)
		{
			syncingModeDropDown = true;
			modeDropDown.selectedIndex = currentModeIndex;
			syncingModeDropDown = false;
		}
		updateInstructionCopy();
		updateAnalysisProgressUI();
		if (root.visible)
		{
			syncActiveModePlayback(false);
		}
		else
		{
			pauseVideoPlayback();
			pauseAudioPlayback();
			updateTransportLabels();
		}
	}

	private function syncActiveModePlayback(reset:Bool):Void
	{
		if (isVideoMode())
		{
			clearQueuedAudioPlayback();
			pauseAudioPlayback();
			if (videoReady) resumeVideoPlayback(reset);
		}
		else
		{
			pauseVideoPlayback();
			ensureAudioTrackPrepared();
			if (isTrackAnalysisPreparing()) queueAudioPlaybackAfterBuild(reset);
			else if (audioReady) startPlayback(reset);
		}
		updateTransportLabels();
	}

	private function pauseVideoPlayback():Void
	{
		for (video in videos)
		{
			video.pause();
		}
	}

	private function resumeVideoPlayback(reset:Bool):Void
	{
		if (!videoReady) return;
		for (video in videos)
		{
			if (reset) video.stop();
			safePlay(video);
		}
		updateVideoAudioState();
	}

	private function pauseAudioPlayback():Void
	{
		if (musicVoice != null)
		{
			musicVoice.pause();
		}
	}

	private function startPlayback(reset:Bool):Void
	{
		if (trackSound == null) return;
		if (isTrackAnalysisPreparing())
		{
			queueAudioPlaybackAfterBuild(reset);
			updateTransportLabels();
			return;
		}
		if (!audioReady || trackSound == null) return;

		if (musicVoice != null && reset)
		{
			musicVoice.stop();
			musicVoice = null;
		}

		if (musicVoice == null)
		{
			try
			{
				var options = new PlaybackOptions().withLoops(-1).withVolume(muted ? 0.0 : 0.86);
				musicVoice = runtime.audio.playMusic(trackSound, options);
			}
			catch (error:Dynamic)
			{
				if (!audioFallbackTried && trackSound == primaryTrackSound && switchToFallbackTrack("Primary music track failed. Using ambient fallback."))
				{
					startPlayback(true);
					return;
				}
				audioStatusMessage = "Track unavailable: " + Std.string(error);
				audioReady = false;
				updateTransportLabels();
				return;
			}
		}
		else if (reset)
		{
			musicVoice.position = 0.0;
			if (!musicVoice.isPlaying) musicVoice.resume();
		}
		else if (!musicVoice.isPlaying)
		{
			musicVoice.resume();
		}

		resetAudioHealthMonitor();
		applyVoiceState();
		updateTransportLabels();
	}

	private function resetAudioHealthMonitor():Void
	{
		audioHealthSeconds = 0.0;
		audioLastObservedPosition = musicVoice != null ? getPlaybackTime() : 0.0;
	}

	private function updateAudioHealth(dt:Float):Void
	{
		if (!isAudioMode() || !root.visible || musicVoice == null || !musicVoice.isPlaying) return;
		var position = getPlaybackTime();
		if (Math.abs(position - audioLastObservedPosition) > 0.01)
		{
			audioLastObservedPosition = position;
			audioHealthSeconds = 0.0;
			return;
		}

		audioHealthSeconds += dt;
		if (!audioFallbackTried && trackSound == primaryTrackSound && audioHealthSeconds >= TRACK_STALL_FALLBACK_DELAY)
		{
			if (switchToFallbackTrack("Primary music track stalled. Switched to ambient fallback."))
			{
				startPlayback(true);
			}
		}
	}

	private function updateVideoAudioState():Void
	{
		if (leadVideo == null) return;
		leadVideo.muted = !audioEnabled;
		leadVideo.volume = audioEnabled ? 0.68 : 0.0;
	}

	private function applyVoiceState():Void
	{
		if (musicVoice != null)
		{
			musicVoice.volume = muted ? 0.0 : 0.86;
		}
	}

	private function updateTransportLabels():Void
	{
		if (playPauseButton != null)
		{
			playPauseButton.text = isVideoMode()
				? (leadVideo != null && leadVideo.isPlaying ? "Pause" : "Play")
				: (isTrackAnalysisPreparing() ? "Loading" : (musicVoice != null && musicVoice.isPlaying ? "Pause" : "Play"));
		}
		if (audioButton != null)
		{
			audioButton.text = isVideoMode()
				? (audioEnabled ? "Audio On" : "Audio Off")
				: (muted ? "Unmute" : "Mute");
		}
	}

	private function updateMotionButtonLabel():Void
	{
		if (motionButton == null) return;
		motionButton.text = CUBE_MOTION_LABELS[clampSliderIndex(cubeMotionMode, CUBE_MOTION_LABELS.length)];
	}

	private function applyVideoRenderPathPreference(index:Int):Void
	{
		var safeIndex = clampSliderIndex(index, VIDEO_RENDER_PATHS.length);
		#if (cpp || hl)
		NativeVideoRenderSelector.preference = switch (safeIndex)
		{
			case 1: NativeVideoRenderPreference.FORCE_DIRECT_YUV;
			case 2: NativeVideoRenderPreference.FORCE_GPU_COMPOSITE;
			case 3: NativeVideoRenderPreference.FORCE_CPU_UPLOAD;
			case 4: NativeVideoRenderPreference.FORCE_NATIVE_RGBA_TEXTURE;
			default: NativeVideoRenderPreference.AUTO;
		};
		#end

		if (videoRenderPathDropDown != null && videoRenderPathDropDown.selectedIndex != safeIndex)
		{
			syncingVideoRenderPathDropDown = true;
			videoRenderPathDropDown.selectedIndex = safeIndex;
			syncingVideoRenderPathDropDown = false;
		}
		runtime.invalidateRenderStateCache();
	}

	private function resolveVideoRenderPathIndex():Int
	{
		#if (cpp || hl)
		return switch (NativeVideoRenderSelector.preference)
		{
			case NativeVideoRenderPreference.FORCE_DIRECT_YUV, NativeVideoRenderPreference.PREFER_DIRECT_YUV: 1;
			case NativeVideoRenderPreference.FORCE_GPU_COMPOSITE, NativeVideoRenderPreference.PREFER_GPU_COMPOSITE: 2;
			case NativeVideoRenderPreference.FORCE_CPU_UPLOAD: 3;
			case NativeVideoRenderPreference.FORCE_NATIVE_RGBA_TEXTURE: 4;
			default: 0;
		};
		#else
		return 0;
		#end
	}

	private function getVideoRenderPathLabel():String
	{
		var index = videoRenderPathDropDown != null ? videoRenderPathDropDown.selectedIndex : resolveVideoRenderPathIndex();
		index = clampSliderIndex(index, VIDEO_RENDER_PATHS.length);
		#if (cpp || hl)
		return VIDEO_RENDER_PATHS[index];
		#else
		return "Browser";
		#end
	}

	private function updateInstructionCopy():Void
	{
		if (instructionField == null) return;
		instructionField.text = isVideoMode()
			? "Mode: video cube\nVideo path: " + getVideoRenderPathLabel()
				+ "\nOrbit: drag/swipe, arrows/WASD\nDepth: wheel or Q / E\nSpace / R: playback"
			: "Mode: audio visualizer\nDrag or swipe: orbit\nArrow keys or WASD: steer\nWheel or Q / E: depth\nCube: wrapped LED bars + radial waveform caps\nSpace / R: playback, M: mute";
	}

	private function updateStatusText(antialiasMode:AntialiasMode):Void
	{
		if (statusField == null) return;

		if (isVideoMode())
		{
			if (!videoReady || leadVideo == null)
			{
				statusField.text = videoStatusMessage != "" ? videoStatusMessage : "Video unavailable.";
				return;
			}

			var leaderTime = leadVideo.currentTime;
			var leaderDuration = leadVideo.duration;
			var poseX = Std.int(rotationXValue * 57.2958);
			var poseY = Std.int(rotationYValue * 57.2958);
			var playbackLabel = leadVideo.isPlaying ? "playing" : "paused";
			var depthLabel = Std.int(depthValue);
			statusField.text = "Mode: video | playback: " + playbackLabel + " | time " + formatTime(leaderTime) + " / " + formatTime(leaderDuration)
				+ " | audio " + (audioEnabled ? "enabled" : "muted")
				+ " | video path " + getVideoRenderPathLabel()
				+ " | pose " + poseX + " x / " + poseY + " y | depth " + depthLabel
				+ " | edge AA " + AntialiasModeTools.getLabel(antialiasMode)
				+ "\nAll six faces update together, and the cube can switch directly into the audio visualizer.";
			return;
		}

		if (isTrackAnalysisPreparing())
		{
			var poseX = Std.int(rotationXValue * 57.2958);
			var poseY = Std.int(rotationYValue * 57.2958);
			var depthLabel = Std.int(depthValue);
			var percent = Std.int(Math.round(trackAnalysisBuildJob.progress * 100.0));
			statusField.text = "Mode: audio | playback: preparing | analysis " + trackAnalysisBuildJob.stageLabel + " " + percent + "%"
				+ " | track " + (trackSourceLabel != "" ? trackSourceLabel : "unavailable")
				+ " | pose " + poseX + " x / " + poseY + " y | depth " + depthLabel
				+ " | edge AA " + AntialiasModeTools.getLabel(antialiasMode)
				+ "\nAudio mode is preprocessing the analyzer without blocking the render loop. Playback starts when the band cache is ready.";
			return;
		}

		if (!audioReady)
		{
			statusField.text = audioStatusMessage != "" ? audioStatusMessage : "Music unavailable.";
			return;
		}

		var playbackTime = getPlaybackTime();
		var playbackLabel = musicVoice == null ? "stopped" : (musicVoice.isPlaying ? "playing" : "paused");
		var poseX = Std.int(rotationXValue * 57.2958);
		var poseY = Std.int(rotationYValue * 57.2958);
		var depthLabel = Std.int(depthValue);
		statusField.text = "Mode: audio | playback: " + playbackLabel + " | time " + formatTime(playbackTime) + " / " + formatTime(trackDuration)
			+ " | energy " + Std.int(visualLevel * 100.0) + "%"
			+ " | analysis " + analysisModeLabel
			+ " | track " + trackSourceLabel
			+ " | pose " + poseX + " x / " + poseY + " y | depth " + depthLabel
			+ " | edge AA " + AntialiasModeTools.getLabel(antialiasMode)
			+ "\nAudio mode: LED panels cover all six faces, with wrapped bars on the sides and radial waveforms on the top and bottom.";
	}

	private function updateTelemetry(antialiasMode:AntialiasMode):Void
	{
		if (isVideoMode())
		{
			telemetry = new ShowcaseTelemetry(
				"Switchable media cube.",
				videoReady && leadVideo != null ? (leadVideo.isPlaying ? "video playing" : "video paused") : "video unavailable",
				videoReady
					? "Video mode decodes one stream, captures it once, and reuses that live frame across all six faces instead of running six separate players."
					: "Video playback is unavailable on this target.",
				[
					"six live video faces",
					"video render path: " + getVideoRenderPathLabel(),
					"mode switch: video / audio visualizer",
					"local 3D orbit: drag, touch, keys",
					"edge aa: " + AntialiasModeTools.getLabel(antialiasMode),
					"source: Sintel trailer (CC BY 3.0)",
				]
			);
			return;
		}

		var detailLines = [
			"full-cube LED visualizer",
			"music transport + mute",
			isTrackAnalysisPreparing()
				? ("analyzer prep: " + trackAnalysisBuildJob.stageLabel + " " + Std.int(Math.round(trackAnalysisBuildJob.progress * 100.0)) + "%")
				: ((trackAnalysis != null && trackAnalysis.usesDecodedPcm) ? "decoded PCM band analysis" : "fallback band envelopes"),
			"track: " + (trackSourceLabel != "" ? trackSourceLabel : "unavailable"),
			"source: Hero Immortal (CC-BY-SA 3.0)",
		];
		if (SHOW_AUDIO_PERF_DIAGNOSTICS && audioPerfAverageFps > 0.0)
		{
			detailLines.push("perf avg: " + formatOneDecimal(audioPerfAverageFps) + " fps | update " + formatOneDecimal(audioPerfAverageTotalMs)
				+ " ms | faces " + formatOneDecimal(audioPerfAverageFacesMs)
				+ " | atmos " + formatOneDecimal(audioPerfAverageAtmosphereMs));
		}

		telemetry = new ShowcaseTelemetry(
			"Switchable media cube.",
			isTrackAnalysisPreparing()
				? ("preparing audio | " + trackAnalysisBuildJob.stageLabel)
				: (audioReady ? ((musicVoice != null && musicVoice.isPlaying) ? "audio playing | " + analysisModeLabel : "audio paused | " + analysisModeLabel) : "audio unavailable"),
			(audioReady || isTrackAnalysisPreparing())
				? "Graphaxe keeps this scene lean by reusing shared textures, spreading long-running analysis work across frames, batching tile-map updates per layer, and letting a small shader stack carry the background atmosphere."
				: "Audio playback is unavailable on this target.",
			detailLines
		);
	}

	private function recordAudioPerfSample(dt:Float, total:Float, visualState:Float, history:Float, faces:Float, hero:Float, health:Float, presentation:Float,
			atmosphere:Float):Void
	{
		if (!SHOW_AUDIO_PERF_DIAGNOSTICS) return;

		audioPerfSampleElapsed += dt;
		audioPerfSampleFrames++;
		audioPerfAccumulatedTotal += total;
		audioPerfAccumulatedVisualState += visualState;
		audioPerfAccumulatedHistory += history;
		audioPerfAccumulatedFaces += faces;
		audioPerfAccumulatedHero += hero;
		audioPerfAccumulatedHealth += health;
		audioPerfAccumulatedPresentation += presentation;
		audioPerfAccumulatedAtmosphere += atmosphere;

		if (audioPerfSampleElapsed < AUDIO_PERF_SAMPLE_INTERVAL || audioPerfSampleFrames <= 0) return;

		var inverseFrames = 1.0 / audioPerfSampleFrames;
		audioPerfAverageFps = audioPerfSampleElapsed > 0.0 ? audioPerfSampleFrames / audioPerfSampleElapsed : 0.0;
		audioPerfAverageTotalMs = audioPerfAccumulatedTotal * inverseFrames * 1000.0;
		audioPerfAverageVisualStateMs = audioPerfAccumulatedVisualState * inverseFrames * 1000.0;
		audioPerfAverageHistoryMs = audioPerfAccumulatedHistory * inverseFrames * 1000.0;
		audioPerfAverageFacesMs = audioPerfAccumulatedFaces * inverseFrames * 1000.0;
		audioPerfAverageHeroMs = audioPerfAccumulatedHero * inverseFrames * 1000.0;
		audioPerfAverageHealthMs = audioPerfAccumulatedHealth * inverseFrames * 1000.0;
		audioPerfAveragePresentationMs = audioPerfAccumulatedPresentation * inverseFrames * 1000.0;
		audioPerfAverageAtmosphereMs = audioPerfAccumulatedAtmosphere * inverseFrames * 1000.0;

		audioPerfSampleElapsed = 0.0;
		audioPerfSampleFrames = 0;
		audioPerfAccumulatedTotal = 0.0;
		audioPerfAccumulatedVisualState = 0.0;
		audioPerfAccumulatedHistory = 0.0;
		audioPerfAccumulatedFaces = 0.0;
		audioPerfAccumulatedHero = 0.0;
		audioPerfAccumulatedHealth = 0.0;
		audioPerfAccumulatedPresentation = 0.0;
		audioPerfAccumulatedAtmosphere = 0.0;
	}

	private inline function safePlay(video:Video):Void
	{
		try
		{
			video.play();
		}
		catch (_:Dynamic) {}
	}

	private function getPlaybackTime():Float
	{
		if (musicVoice == null) return 0.0;
		var position = musicVoice.position;
		if (trackDuration > 0.0)
		{
			while (position < 0.0) position += trackDuration;
			while (position >= trackDuration) position -= trackDuration;
		}
		return position;
	}

	private function snapTo(nextRotationX:Float, nextRotationY:Float, nextDepth:Float):Void
	{
		rotationXValue = nextRotationX;
		rotationYValue = nextRotationY;
		depthValue = clamp(nextDepth, MIN_DEPTH, MAX_DEPTH);
		rotationXVelocity = 0.0;
		rotationYVelocity = 0.0;
		depthVelocity = 0.0;
		inputCooldown = 4.0;
	}

	private inline function isVideoMode():Bool
	{
		return currentModeIndex == MEDIA_MODE_VIDEO;
	}

	private inline function isAudioMode():Bool
	{
		return currentModeIndex == MEDIA_MODE_AUDIO;
	}

	private inline function isKeyDown(keyCode:Int):Bool
	{
		return keyStates.exists(keyCode);
	}

	private inline function isMotionKey(keyCode:Int):Bool
	{
		return keyCode == KeyCode.UP
			|| keyCode == KeyCode.DOWN
			|| keyCode == KeyCode.LEFT
			|| keyCode == KeyCode.RIGHT
			|| keyCode == KeyCode.W
			|| keyCode == KeyCode.A
			|| keyCode == KeyCode.S
			|| keyCode == KeyCode.D
			|| keyCode == KeyCode.Q
			|| keyCode == KeyCode.E;
	}

	private static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return value < min ? min : (value > max ? max : value);
	}

	private static inline function normalizeAngle(value:Float):Float
	{
		while (value < -Math.PI) value += Math.PI * 2.0;
		while (value > Math.PI) value -= Math.PI * 2.0;
		return value;
	}

	private static function formatOneDecimal(value:Float):String
	{
		var rounded = Math.round(value * 10.0) / 10.0;
		var whole = Std.int(rounded);
		var fraction = Std.int(Math.abs(rounded * 10.0)) % 10;
		return whole + "." + fraction;
	}

	private static function sampleBandColor(t:Float):Int
	{
		var value = clamp(t, 0.0, 1.0);
		if (value < 0.24)
		{
			return mixColor(COLOR_BLUE, COLOR_VIOLET, value / 0.24);
		}
		if (value < 0.68)
		{
			var midMix = (value - 0.24) / 0.44;
			var base = mixColor(COLOR_CYAN, COLOR_BLUE, midMix);
			var bodyLift = Math.max(0.0, 1.0 - Math.abs(value - 0.50) / 0.20);
			return mixColor(base, COLOR_WHITE, bodyLift * 0.18);
		}
		return mixColor(COLOR_CYAN, COLOR_WHITE, (value - 0.68) / 0.32);
	}

	private static function sampleHeroPillarColor(t:Float, peak:Float):Int
	{
		var value = clamp(t, 0.0, 1.0);
		var hotMagenta = 0xFF3BCF;
		var deepViolet = 0x7754FF;
		var electricCyan = 0x53E7FF;
		var signalBlue = 0x5F98FF;
		var softPink = 0xFFB8F2;
		var base = if (value < 0.24)
		{
			mixColor(hotMagenta, deepViolet, value / 0.24);
		}
		else if (value < 0.58)
		{
			mixColor(deepViolet, electricCyan, (value - 0.24) / 0.34);
		}
		else if (value < 0.82)
		{
			mixColor(electricCyan, signalBlue, (value - 0.58) / 0.24);
		}
		else
		{
			var highMix = (value - 0.82) / 0.18;
			var pinkBlend = mixColor(signalBlue, softPink, highMix);
			mixColor(pinkBlend, COLOR_WHITE, highMix * (0.20 + peak * 0.28));
		};
		var upperFlash = Math.max(0.0, (value - 0.74) / 0.26);
		return mixColor(base, COLOR_WHITE, upperFlash * (0.06 + peak * 0.12));
	}

	private static function sampleHeroPillarSparkColor(t:Float, peak:Float):Int
	{
		var value = clamp(t, 0.0, 1.0);
		var softPink = 0xFFD1F6;
		var base = sampleHeroPillarColor(value, peak);
		return value < 0.74
			? mixColor(base, COLOR_WHITE, 0.34 + peak * 0.10)
			: mixColor(softPink, COLOR_WHITE, 0.22 + peak * 0.28);
	}

	private static function sampleHistoryColor(t:Float, energy:Float, transient:Float):Int
	{
		var base = t < 0.20
			? mixColor(COLOR_VIOLET, COLOR_BLUE, t / 0.20)
			: t < 0.68
				? mixColor(COLOR_CYAN, COLOR_BLUE, (t - 0.20) / 0.48)
				: mixColor(COLOR_CYAN, COLOR_WHITE, (t - 0.68) / 0.32);
		base = mixColor(base, COLOR_GOLD, transient * energy * 0.18);
		return mixColor(0x0A1020, base, 0.22 + energy * 0.78);
	}

	private static function samplePlasmaColor(t:Float, body:Float, detail:Float, kick:Float, onset:Float, rhythm:Float, drift:Float):Int
	{
		var shifted = clamp(t + kick * 0.05 - onset * 0.02 + rhythm * 0.03, 0.0, 1.0);
		var energy = clamp(body * 0.76 + detail * 0.24 + rhythm * 0.18, 0.0, 1.0);
		var palettePhase = drift + shifted * (0.72 + detail * 0.12) + body * 0.06 - kick * 0.03;
		var paletteColor = sampleBackgroundPaletteColor(palettePhase);
		var accentColor = sampleBackgroundPaletteColor(palettePhase + 0.22 + detail * 0.06 + rhythm * 0.04);
		var base = sampleBandColor(clamp(shifted * 0.88 + body * 0.08 + rhythm * 0.04, 0.0, 1.0));
		var history = sampleHistoryColor(clamp(shifted * 0.92 + drift * 0.18, 0.0, 1.0), energy, clamp(detail * 0.72 + onset * 0.28, 0.0, 1.0));
		var color = mixColor(paletteColor, accentColor, 0.26 + detail * 0.18 + rhythm * 0.10);
		color = mixColor(color, base, 0.22 + body * 0.24 + kick * 0.08);
		color = mixColor(color, history, 0.18 + energy * 0.24 + detail * 0.12);
		color = mixColor(color, COLOR_WHITE, 0.04 + onset * 0.08 + detail * 0.10 + body * 0.04);
		color = mixColor(color, COLOR_GOLD, detail * onset * 0.12 + rhythm * 0.06);
		return mixColor(0x08101C, color, 0.24 + energy * 0.76);
	}

	private static function sampleBackgroundPaletteColor(t:Float):Int
	{
		return samplePaletteColor(BACKGROUND_PALETTE, t, COLOR_CYAN);
	}

	private static function sampleNeonColor(t:Float):Int
	{
		return samplePaletteColor(NEON_PALETTE, t, 0xFFFFFF);
	}

	private static function samplePaletteColor(palette:Array<Int>, t:Float, fallback:Int):Int
	{
		if (palette.length == 0) return fallback;
		var wrapped = t;
		while (wrapped < 0.0) wrapped += 1.0;
		while (wrapped >= 1.0) wrapped -= 1.0;
		var scaled = wrapped * palette.length;
		var index = Std.int(Math.floor(scaled)) % palette.length;
		var next = (index + 1) % palette.length;
		return mixColor(palette[index], palette[next], scaled - Math.floor(scaled));
	}

	private static function setShaderColorUniform(material:ShaderMaterial, name:String, color:Int, alpha:Float = 1.0):Void
	{
		material.setUniform4(
			name,
			((color >> 16) & 0xFF) / 255.0,
			((color >> 8) & 0xFF) / 255.0,
			(color & 0xFF) / 255.0,
			alpha
		);
	}

	private static function mixColor(a:Int, b:Int, t:Float):Int
	{
		var mix = clamp(t, 0.0, 1.0);
		var ar = (a >> 16) & 0xFF;
		var ag = (a >> 8) & 0xFF;
		var ab = a & 0xFF;
		var br = (b >> 16) & 0xFF;
		var bg = (b >> 8) & 0xFF;
		var bb = b & 0xFF;
		var r = Std.int(ar + (br - ar) * mix);
		var g = Std.int(ag + (bg - ag) * mix);
		var blue = Std.int(ab + (bb - ab) * mix);
		return (r << 16) | (g << 8) | blue;
	}

	private static inline function formatTime(value:Float):String
	{
		var totalSeconds = Std.int(value < 0.0 || value != value ? 0.0 : value);
		var minutes = Std.int(totalSeconds / 60);
		var seconds = totalSeconds % 60;
		return minutes + ":" + (seconds < 10 ? "0" : "") + seconds;
	}

	private static inline function normalizeSoundLength(value:Float):Float
	{
		return value > 600.0 ? value / 1000.0 : value;
	}

	private function updateAACopy(syncControls:Bool = true):Void
	{
		if (aaField == null) return;
		var mode = AntialiasModeTools.sanitize(sceneAntialiasMode);
		observedAntialiasMode = mode;
		if (syncControls)
		{
			syncAAControlsFromMode(mode);
		}
		aaField.text = switch (mode)
		{
			case FXAA(quality):
				"FXAA " + FXAAQualityTools.getLabel(quality)
					+ " smooths edges with a final image pass.\nChoose another preset at any time.";
			case SMAA(quality):
				"SMAA " + SMAAQualityTools.getLabel(quality)
					+ " sharpens edges with a multi-pass cleanup.\nIt usually preserves more texture detail than FXAA.";
			case MSAA(samples):
				"MSAA " + samples + "x renders into a multisampled target.\nHigher sample counts trade performance for cleaner edges.";
			default:
				switch (getSelectedAAModeIndex())
				{
					case AA_MODE_SMAA:
						"SMAA is off.\nRaise the slider for Low, Medium, High, or Ultra.";
					case AA_MODE_MSAA:
						"MSAA is off.\nRaise the slider for 2x, 4x, 8x, or 16x.";
					default:
						"FXAA is off.\nRaise the slider for Low, Medium, High, or Ultra.";
				}
		}
	}

	private function syncAAControlsFromMode(value:AntialiasMode):Void
	{
		var resolved = AntialiasModeTools.sanitize(value);
		switch (resolved)
		{
			case FXAA(quality):
				fxaaSliderIndex = resolveFXAAStopIndex(quality) + 1;
				setSelectedAAMode(AA_MODE_FXAA);
			case SMAA(quality):
				smaaSliderIndex = resolveSMAAStopIndex(quality) + 1;
				setSelectedAAMode(AA_MODE_SMAA);
			case MSAA(samples):
				msaaSliderIndex = resolveMSAAStopIndex(samples) + 1;
				setSelectedAAMode(AA_MODE_MSAA);
			case OFF:
				if (aaModeGroup != null && aaModeGroup.selectedIndex < 0)
				{
					setSelectedAAMode(AA_MODE_FXAA);
				}
		}
		refreshAASliderForSelectedMode();
	}

	private function refreshAASliderForSelectedMode():Void
	{
		if (aaSlider == null || aaModeGroup == null) return;
		syncingAAControls = true;
		aaSlider.enabled = true;
		aaSlider.minimum = 0.0;
		aaSlider.stepSize = 1.0;
		switch (getSelectedAAModeIndex())
		{
			case AA_MODE_FXAA:
				aaSlider.maximum = FXAA_STOPS.length;
				aaSlider.value = fxaaSliderIndex;
			case AA_MODE_SMAA:
				aaSlider.maximum = SMAA_STOPS.length;
				aaSlider.value = smaaSliderIndex;
			case AA_MODE_MSAA:
				aaSlider.maximum = MSAA_STOPS.length;
				aaSlider.value = msaaSliderIndex;
			default:
				aaSlider.maximum = FXAA_STOPS.length;
				aaSlider.value = fxaaSliderIndex;
		}
		syncingAAControls = false;
	}

	private function applyAntialiasSliderValue(value:Int):Void
	{
		switch (getSelectedAAModeIndex())
		{
			case AA_MODE_FXAA:
				fxaaSliderIndex = clampSliderIndex(value, FXAA_STOPS.length + 1);
				sceneAntialiasMode = fxaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.FXAA(FXAA_STOPS[fxaaSliderIndex - 1]);
			case AA_MODE_SMAA:
				smaaSliderIndex = clampSliderIndex(value, SMAA_STOPS.length + 1);
				sceneAntialiasMode = smaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.SMAA(SMAA_STOPS[smaaSliderIndex - 1]);
			case AA_MODE_MSAA:
				msaaSliderIndex = clampSliderIndex(value, MSAA_STOPS.length + 1);
				sceneAntialiasMode = msaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.MSAA(MSAA_STOPS[msaaSliderIndex - 1]);
			default:
				sceneAntialiasMode = AntialiasMode.OFF;
		}
	}

	private function getSelectedAntialiasMode():AntialiasMode
	{
		return switch (getSelectedAAModeIndex())
		{
			case AA_MODE_FXAA:
				fxaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.FXAA(FXAA_STOPS[clampSliderIndex(fxaaSliderIndex - 1, FXAA_STOPS.length)]);
			case AA_MODE_SMAA:
				smaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.SMAA(SMAA_STOPS[clampSliderIndex(smaaSliderIndex - 1, SMAA_STOPS.length)]);
			case AA_MODE_MSAA:
				msaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.MSAA(MSAA_STOPS[clampSliderIndex(msaaSliderIndex - 1, MSAA_STOPS.length)]);
			default:
				fxaaSliderIndex <= 0
					? AntialiasMode.OFF
					: AntialiasMode.FXAA(FXAA_STOPS[clampSliderIndex(fxaaSliderIndex - 1, FXAA_STOPS.length)]);
		};
	}

	private function setSelectedAAMode(index:Int):Void
	{
		if (aaModeGroup == null) return;
		var resolved = clampSliderIndex(index, 3);
		if (aaModeGroup.selectedIndex == resolved) return;
		syncingAAControls = true;
		aaModeGroup.selectedIndex = resolved;
		syncingAAControls = false;
	}

	private function getSelectedAAModeIndex():Int
	{
		return aaModeGroup != null && aaModeGroup.selectedIndex >= 0 ? aaModeGroup.selectedIndex : AA_MODE_FXAA;
	}

	private function createAARadio(label:String, x:Float, y:Float):RadioButton
	{
		var radio = applyShowcaseTheme(new RadioButton(label));
		radio.x = x;
		radio.y = y;
		radio.setSize(70.0, 24.0);
		return radio;
	}

	private static function resolveFXAAStopIndex(value:FXAAQuality):Int
	{
		var resolved = FXAAQualityTools.sanitize(value);
		for (index in 0...FXAA_STOPS.length)
		{
			if (FXAAQualityTools.equals(FXAA_STOPS[index], resolved)) return index;
		}
		return 0;
	}

	private static function resolveMSAAStopIndex(value:Int):Int
	{
		for (index in 0...MSAA_STOPS.length)
		{
			if (MSAA_STOPS[index] == value) return index;
		}
		return value <= 2 ? 0 : (value <= 4 ? 1 : MSAA_STOPS.length - 1);
	}

	private static function resolveSMAAStopIndex(value:SMAAQuality):Int
	{
		var resolved = SMAAQualityTools.sanitize(value);
		for (index in 0...SMAA_STOPS.length)
		{
			if (SMAAQualityTools.equals(SMAA_STOPS[index], resolved)) return index;
		}
		return 0;
	}

	private static function clampSliderIndex(value:Int, length:Int):Int
	{
		if (length <= 0) return 0;
		if (value < 0) return 0;
		if (value >= length) return length - 1;
		return value;
	}

	private function addCornerMarker(face:Sprite, color:Int, x:Float, y:Float, dirX:Float, dirY:Float):Void
	{
		var horizontal = ShowcaseAssetTools.solid(32.0, 2.0, color, 1.0, runtime);
		horizontal.x = dirX > 0.0 ? x : x - 32.0;
		horizontal.y = y;
		horizontal.alpha = 0.36;
		face.addChild(horizontal);

		var vertical = ShowcaseAssetTools.solid(2.0, 32.0, color, 1.0, runtime);
		vertical.x = x;
		vertical.y = dirY > 0.0 ? y : y - 32.0;
		vertical.alpha = 0.36;
		face.addChild(vertical);
	}
}

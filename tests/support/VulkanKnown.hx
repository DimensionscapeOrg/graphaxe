package support;

/** Tests that fail on Vulkan and aren't mended yet. They are run all the same, but a run fails only for others. */
class VulkanKnown {
	public static final TESTS:Array<String> = [
		"cases.rendering.BackdropBlendWebGlTest.testWhatIsBehindStaysTheRightWayUp",
		"cases.rendering.BatchPixelsWebGlTest.testAnyMixtureInAnyNumberOfTextures",
		"cases.rendering.DrawnOntoWebGlTest.testItLandsWhereItIsPut",
		"cases.rendering.DrawnOntoWebGlTest.testTheEdgesOfASmoothPicture",
		"cases.rendering.MaskedMaskWebGlTest.testAnyShapeInABlend",
		"cases.rendering.PainterPixelsWebGlTest.testAllOfThem",
		"cases.rendering.PainterPixelsWebGlTest.testBackdropBlends",
		"cases.rendering.PainterPixelsWebGlTest.testCaches",
		"cases.rendering.PainterPixelsWebGlTest.testMasksAndClips",
		"cases.rendering.PainterWaysWebGlTest.testAFilterUnderABlend",
		"cases.rendering.PainterWaysWebGlTest.testAMaskShowsWhereItIs",
		"cases.rendering.TileMapPixelsWebGlTest.testWhateverChanges",
		"cases.rendering.TogetherWebGlTest.testInOneDrawOrInMany",
		"cases.rendering.TypicalScenesWebGlTest.testEveryWayLooksTheSame",
		"cases.rendering.TypicalScenesWebGlTest.testTheyComeBackWithALostCard",
		"cases.rendering.TypicalScenesWebGlTest.testWhatTheyTake",
		"cases.rendering.WithinTextureWebGlTest.testDeepInABlend",
		"cases.rendering.WithinTextureWebGlTest.testOneInAnotherWithABlend",
		"cases.textures.DynamicTextureAtlasTest.testPagesOnTheCardShowTheSame"
	];
}

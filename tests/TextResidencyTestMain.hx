import utest.Runner;
import utest.ui.Report;
class TextResidencyTestMain {
    static function main():Void {
        var runner=new Runner(); runner.addCase(new cases.text.SharedGlyphTextureTest());
        runner.addCase(new cases.text.GlyphTextureTreeTest());
        runner.addCase(new cases.text.TextRecompositionTest());
        runner.addCase(new cases.text.TextAppearanceTest());
        runner.addCase(new cases.text.TextPresentationTest());
        runner.addCase(new cases.text.TextIncrementalTest());
        runner.addCase(new cases.text.TextQuadEmissionTest());
        runner.addCase(new cases.text.GlyphBackingLifetimeTest());
        runner.addCase(new cases.textures.TextureRegionalUploadTest());
        runner.addCase(new cases.rendering.GeometryStreamTest());
        Report.create(runner); runner.run();
    }
}

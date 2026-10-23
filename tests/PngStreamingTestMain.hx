package;

import utest.Runner;
import utest.ui.Report;

/** Native codec/queue coverage; browser runtime coverage asserts the explicit capability miss. */
class PngStreamingTestMain {
	public static function main():Void {
		var runner = new Runner();
		runner.addCase(new cases.textures.PngRowDecoderTest());
		runner.addCase(new cases.textures.PngTextureRowSourceTest());
		runner.addCase(new cases.textures.BackgroundPngTest());
		runner.addCase(new cases.textures.TextureUploadQueueTest());
		runner.addCase(new cases.textures.TextureRowReloadTest());
		Report.create(runner); runner.run();
	}
}

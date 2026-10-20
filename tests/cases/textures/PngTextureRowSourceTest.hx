package cases.textures;

import gx.assets.IAssetByteSource;
import gx.rendering.TextureUploadSpec;
import gx.textures.PngRowDecoder;
import gx.textures.PngTextureRowSource;
import gx.textures.TextureDecoderBudget;
import gx.textures.ITextureRowReaderMemory;
import haxe.io.Bytes;
import support.PngFixture;
import support.PngFixture.PngSource;
import utest.Assert;
import utest.Test;

@:access(gx.textures.TextureData)
class PngTextureRowSourceTest extends Test {
	public function testBudgetReservationsAreAtomicAndIdempotent():Void {
		var budget = new TextureDecoderBudget(100), first = budget.tryReserve(40), second = budget.tryReserve(60);
		Assert.notNull(first); Assert.notNull(second); Assert.isNull(budget.tryReserve(1));
		Assert.isFalse(first.resize(41)); Assert.equals(40, first.bytes); Assert.equals(100, budget.reservedBytes);
		Assert.isTrue(second.resize(20)); Assert.isTrue(first.resize(80));
		Assert.equals(100, budget.peakReservedBytes); second.release(); second.release();
		Assert.equals(80, budget.reservedBytes); Assert.isFalse(second.resize(10)); first.release();
		Assert.equals(0, budget.reservedBytes); Assert.equals(100, budget.availableBytes);
		Assert.raises(function() budget.tryReserve(-1)); Assert.raises(function() new TextureDecoderBudget(-1));
	}
	public function testIndependentSequentialReadersShareOneAllowance():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(9, 10, 4, 17), probe = new PngRowDecoder(new PngSource(bytes));
		var spec = probe.spec, needed = probe.scratchBytes; probe.close();
		var budget = new TextureDecoderBudget(needed), inputs:Array<PngSource> = [];
		var live = true, recipe = new PngTextureRowSource(spec, needed, budget, function(ready, failed) {
			var input = new PngSource(bytes); inputs.push(input); ready(input);
		}, function() return live);
		var first = recipe.open(), second = recipe.open();
		Assert.equals(0, inputs.length); Assert.isTrue(first.ready); Assert.isFalse(second.ready);
		Assert.isNull(second.error); Assert.equals(1, inputs.length); Assert.equals(needed, budget.reservedBytes);
		Assert.equals(needed, (cast first:ITextureRowReaderMemory).decoderReservedBytes);
		first.readRows(0, 1, Bytes.alloc(36)); first.close(); Assert.equals(1, inputs[0].closed);
		Assert.isTrue(second.ready); Assert.equals(2, inputs.length);
		var actual = Bytes.alloc(36), expected = PngFixture.pixels(9, 10);
		for (y in 0...10) {
			second.readRows(y, 1, actual);
			for (i in 0...36) Assert.equals(expected.get(y * 36 + i), actual.get(i));
		}
		second.close(); Assert.equals(0, budget.reservedBytes); Assert.equals(needed, budget.peakReservedBytes);
		Assert.equals(1, inputs[1].closed);
		var waiting = recipe.open(); live = false;
		Assert.isFalse(waiting.ready); Assert.notNull(waiting.error); Assert.equals(2, inputs.length);
		Assert.raises(function() recipe.open());
	}
	public function testAsyncCancellationFailureAndLateDeliveryReleaseMemory():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(9, 10), probe = new PngRowDecoder(new PngSource(bytes));
		var needed = probe.scratchBytes, spec = probe.spec; probe.close();
		var budget = new TextureDecoderBudget(needed), deliver:IAssetByteSource->Void = null, fail:Dynamic->Void = null;
		var recipe = new PngTextureRowSource(spec, needed, budget, function(ready, failed) { deliver = ready; fail = failed; }, function() return true);
		var reader = recipe.open(); Assert.isFalse(reader.ready); Assert.equals(needed, budget.reservedBytes);
		reader.close(); Assert.equals(0, budget.reservedBytes);
		var late = new PngSource(bytes); deliver(late); Assert.equals(1, late.closed); Assert.equals(0, late.readBytes);
		reader = recipe.open(); Assert.isFalse(reader.ready); fail("open failed");
		Assert.notNull(reader.error); Assert.equals(0, budget.reservedBytes);
		late = new PngSource(bytes); deliver(late); Assert.equals(1, late.closed);
		reader = recipe.open(); Assert.isFalse(reader.ready); var input = new PngSource(bytes); deliver(input);
		var duplicate = new PngSource(bytes); deliver(duplicate); Assert.equals(1, duplicate.closed);
		Assert.isTrue(reader.ready); reader.close(); Assert.equals(1, input.closed); Assert.equals(0, budget.reservedBytes);
	}
	public function testChangedLayoutAndFinalCrcCannotPublishReload():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(9, 10), probe = new PngRowDecoder(new PngSource(bytes));
		var spec = probe.spec, needed = probe.scratchBytes; probe.close();
		var damaged = bytes.sub(0, bytes.length); damaged.set(damaged.length - 1, damaged.get(damaged.length - 1) ^ 1);
		for (changed in [false, true]) {
			var budget = new TextureDecoderBudget(needed), input = new PngSource(changed ? PngFixture.encode(8, 10) : damaged);
			var recipe = new PngTextureRowSource(spec, needed, budget, function(ready, failed) ready(input), function() return true);
			var reader = recipe.open();
			if (changed) Assert.isFalse(reader.ready);
			else { Assert.isTrue(reader.ready); Assert.raises(function() reader.readRows(0, 10, Bytes.alloc(360))); }
			Assert.notNull(reader.error); Assert.equals(0, budget.reservedBytes); Assert.equals(1, input.closed);
		}
	}
	public function testCancellationInsideMetadataReadClosesNewDecoder():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(9, 10), probe = new PngRowDecoder(new PngSource(bytes));
		var spec = probe.spec, needed = probe.scratchBytes; probe.close();
		var budget = new TextureDecoderBudget(needed), input = new PngSource(bytes);
		var recipe = new PngTextureRowSource(spec, needed, budget, function(ready, failed) ready(input), function() return true);
		var reader = recipe.open(); input.onRead = function(offset) { if (offset == 33) reader.close(); };
		Assert.isFalse(reader.ready); Assert.equals(0, budget.reservedBytes); Assert.equals(1, input.closed);
		Assert.isFalse(reader.ready); Assert.equals(0, (cast reader:ITextureRowReaderMemory).decoderReservedBytes);
	}
	public function testDeadlineYieldKeepsOneReservedReaderWithoutSkippingRows():Void {
		if (!PngRowDecoder.supported) { Assert.isFalse(PngRowDecoder.supported); return; }
		var bytes = PngFixture.encode(9, 10), probe = new PngRowDecoder(new PngSource(bytes));
		var spec = probe.spec, needed = probe.scratchBytes; probe.close();
		var budget = new TextureDecoderBudget(needed), source = new PngSource(bytes), opens = 0, deadline = 0.0;
		var recipe = new PngTextureRowSource(spec, needed, budget, function(ready, failed) {
			opens++; while (gx.utils.TimeTools.nowSeconds() <= deadline) {} ready(source);
		}, function() return true);
		var data = new gx.textures.TextureData(9, 10, null, false); data.uploadOnly = true; data.uploadSpec = spec; data.rowSource = recipe;
		var texture = new gx.textures.Texture(data), family = new gx.textures.TextureArrayFamily("png-deadline"); family.addTexture(texture);
		var plan = new gx.textures._internal.TextureArrayPreparation(family), scratch = Bytes.alloc(36);
		Assert.isNull(plan.next(36, scratch, gx.utils.TimeTools.nowSeconds() - 1)); Assert.equals(0, opens);
		deadline = gx.utils.TimeTools.nowSeconds() + .05;
		Assert.isNull(plan.next(36, scratch, deadline)); Assert.equals(1, opens); Assert.equals(needed, plan.decoderReservedBytes);
		var region = plan.next(36, scratch); Assert.notNull(region); Assert.equals(0., region.rect.y); Assert.equals(1, opens);
		var expected = PngFixture.pixels(9, 10);
		for (i in 0...36) Assert.equals(expected.get(i), region.bytes.get(i));
		plan.acknowledge(region); plan.dispose(); Assert.equals(0, budget.reservedBytes); Assert.equals(1, source.closed);
		family.dispose(); texture.dispose();
	}
}

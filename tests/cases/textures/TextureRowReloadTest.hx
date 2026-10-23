package cases.textures;

import gx.assets.IAssetByteSource;
import gx.assets.BytesAssetSource;
import gx.rendering.TextureUploadSpec;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureOptions;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePayloadSnapshot;
import gx.textures.TextureReplica;
import gx.textures.TexturePlacement;
import gx.textures.Ktx2Reader;
import gx.textures.Ktx2TextureRowSource;
import gx.textures._internal.TextureArrayPreparation;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

@:access(gx.textures.TextureData)
class TextureRowReloadTest extends Test {
	public function testGpuCopyRegionsDoNotOpenAndCanFallBackWithoutAdvancing():Void {
		var bytes=Ktx2Fixture.bc7Colors(19,17),description=spec(bytes),opens=0;
		var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed){opens++;ready(new ReloadInput(bytes));},function()return true);
		var texture=gpu(description,recipe),replica=new TextureReplica(texture.data),family=new TextureArrayFamily("copy-plan");family.addTexture(replica.texture);
		Assert.isTrue(replica.texture.data.borrowedPayload==replica.snapshot);
		var plan=new TextureArrayPreparation(family),rowBytes=description.rowBytes,copy=true;
		Assert.isNull(plan.next(rowBytes-1,null,null,function(_,_)return true));Assert.equals(0,opens);
		Assert.isNull(plan.next(rowBytes,null,gx.utils.TimeTools.nowSeconds()-1,function(_,_)return true));
		var region=plan.next(rowBytes,null,null,function(_,_)return copy);
		Assert.isTrue(region.gpuCopy);Assert.isNull(region.bytes);Assert.equals(0,opens);Assert.equals(4.,region.rect.height);
		// A refused native copy is not acknowledged. CPU reload starts at that same row.
		copy=false;var scratch=Bytes.alloc(rowBytes),fallback=plan.next(rowBytes,scratch,null,function(_,_)return copy);
		Assert.equals(0.,fallback.rect.y);Assert.equals(1,opens);Assert.isTrue(fallback.gpuCopy!=true);
		Assert.raises(function()plan.acknowledge(region));plan.acknowledge(fallback);copy=true;
		var total=rowBytes;
		while(!plan.complete) {
			region=plan.next(rowBytes,null,null,function(_,_)return copy);Assert.notNull(region);
			Assert.equals(total,Std.int(region.rect.y/4)*rowBytes);Assert.isNull(region.bytes);
			total+=region.byteLength;plan.acknowledge(region);
		}
		Assert.equals(description.byteLength,total);Assert.equals(1,opens);Assert.equals(17.,region.rect.bottom);
		plan.dispose();family.dispose();replica.dispose();Assert.isFalse(texture.data.disposed);texture.dispose();
	}
	public function testCopiedMipRowsAndSourceRevocationStayValidated():Void {
		var texture=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,5)),replica=new TextureReplica(texture.data),family=new TextureArrayFamily("copy-mips");
		family.addTexture(replica.texture);var plan=new TextureArrayPreparation(family),levels:Array<Int>=[],total=0;
		while(!plan.complete){var region=plan.next(64,null,null,function(_,_)return true);levels.push(region.level);total+=region.byteLength;plan.acknowledge(region);}
		Assert.equals(368,total);Assert.equals(4,levels[levels.length-1]);Assert.isTrue(replica.snapshot.matches());
		plan.dispose();family.dispose();replica.dispose();texture.dispose();
		var bytes=Ktx2Fixture.bc7Colors(16,16),description=spec(bytes),valid=true;
		var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed)throw "must not open",function()return valid);
		texture=gpu(description,recipe);family=new TextureArrayFamily("copy-revoke");family.addTexture(texture);plan=new TextureArrayPreparation(family);
		var region=plan.next(64,null,null,function(_,_)return true);valid=false;
		Assert.raises(function()plan.acknowledge(region));Assert.raises(function()plan.next(64));Assert.isFalse(plan.complete);
		plan.dispose();family.dispose();texture.dispose();
	}
	static function gpu(spec:TextureUploadSpec,recipe:gx.textures.ITextureRowSource):Texture {
		var data=new TextureData(spec.width,spec.height,null,spec.premultipliedAlpha,null,spec.options());
		data.uploadOnly=true;data.uploadSpec=spec;data.rowSource=recipe;return new Texture(data);
	}
	static function spec(bytes:Bytes):TextureUploadSpec {
		var input=new BytesAssetSource(bytes),reader=new Ktx2Reader(input);
		var result=new TextureUploadSpec(reader.width,reader.height,new TextureOptions(1,false,reader.premultipliedAlpha),reader.family,reader.internalFormat);
		input.close();return result;
	}
	public function testReloadedBlocksHaveNoRetainedPayloadAndShareBoundedScratch():Void {
		for(format in [37,145,146].concat([for(i in 157...185)i])) {
			var bytes=Ktx2Fixture.rgba(19,17,1,format),description=spec(bytes),inputs:Array<ReloadInput>=[],valid=true;
			var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed){var input=new ReloadInput(bytes);inputs.push(input);ready(input);},function()return valid);
			var source=gpu(description,recipe),replica=new TextureReplica(source.data),family=new TextureArrayFamily("reload");family.addTexture(replica.texture);
			Assert.equals(format!=37,source.data.isCompressed());Assert.isNull(source.data.compressed);Assert.isNull(replica.texture.data.compressed);
			Assert.isNull(replica.texture.data.pixels);
			Assert.equals(0,replica.snapshot.bytes.length);Assert.equals(description.byteLength,TexturePayloadSnapshot.storageBytes(source.data));
			var plan=new TextureArrayPreparation(family),scratch=Bytes.alloc(description.rowBytes+7),total=0;
			Assert.isNull(plan.next(description.rowBytes-1,scratch));Assert.equals(0,inputs.length);
			while(!plan.complete) {
				var part=plan.next(description.rowBytes+7,scratch);Assert.notNull(part);Assert.isTrue(part.bytes==scratch);Assert.equals(0,part.byteOffset);
				Assert.equals(description.rowBytes,part.byteLength);
				for(i in 0...part.byteLength)Assert.equals((total+i)&255,scratch.get(i));
				total+=part.byteLength;plan.acknowledge(part);
			}
			Assert.equals(description.byteLength,total);Assert.equals(1,inputs.length);Assert.equals(1,inputs[0].closed);
			Assert.isTrue(inputs[0].largestPayloadRead<=scratch.length);Assert.isNull(source.data.pixels);
			var placement=new TexturePlacement(source.data,replica.texture,new gx.math.Rectangle(0,0,19,17));source.data.setPlacement(placement);
			Assert.isTrue(placement.valid);valid=false;Assert.isFalse(placement.valid);Assert.isFalse(plan.matches());
			Assert.raises(function()replica.refresh());plan.dispose();placement.retire();family.dispose();replica.dispose();Assert.isFalse(source.data.disposed);source.dispose();
		}
	}
	public function testLateOpenCancellationClosesWithoutParsingOrPayloadReads():Void {
		var bytes=Ktx2Fixture.bc7Colors(16,16),description=spec(bytes),deliver:IAssetByteSource->Void=null;
		var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed)deliver=ready,function()return true);
		var texture=gpu(description,recipe),family=new TextureArrayFamily("late");family.addTexture(texture);
		var plan=new TextureArrayPreparation(family),scratch=Bytes.alloc(64);
		Assert.isNull(plan.next(64,scratch));Assert.isNull(plan.next(64,scratch));plan.dispose();
		var late=new ReloadInput(bytes);deliver(late);Assert.equals(1,late.closed);Assert.equals(0,late.reads);
		family.dispose();texture.dispose();
	}
	public function testSelectedRgbaLevelReloadsOnlyItsOwnRows():Void {
		var bytes=Ktx2Fixture.rgba(16,8,3),input=new BytesAssetSource(bytes),metadata=new Ktx2Reader(input),level=metadata.level(1);
		var description=new TextureUploadSpec(level.width,level.height,new TextureOptions(1,false,false)),opened:Array<ReloadInput>=[];
		var recipe=new Ktx2TextureRowSource(description,1,function(ready,failed){var source=new ReloadInput(bytes);opened.push(source);ready(source);},function()return true);
		var texture=gpu(description,recipe),replica=new TextureReplica(texture.data),family=new TextureArrayFamily("rgba-selected-level");family.addTexture(replica.texture);
		var plan=new TextureArrayPreparation(family),scratch=Bytes.alloc(description.rowBytes),transferred=0;
		while(!plan.complete){var region=plan.next(scratch.length,scratch);Assert.notNull(region);for(i in 0...region.byteLength)Assert.equals(bytes.get(level.offset+transferred+i),scratch.get(i));transferred+=region.byteLength;plan.acknowledge(region);}
		Assert.equals(level.byteLength,transferred);Assert.equals(1,opened.length);Assert.equals(1,opened[0].closed);
		var retained=Texture.fromColor(level.width,level.height,0,1,new TextureOptions(1,false,false));
		Assert.isNull(replica.texture.data.pixels);Assert.equals(TexturePayloadSnapshot.layoutKey(texture.data),TexturePayloadSnapshot.layoutKey(retained.data));
		plan.dispose();family.dispose();replica.dispose();texture.dispose();retained.dispose();input.close();
	}
	public function testRevocationAndMetadataReadFailuresCannotComplete():Void {
		var bytes=Ktx2Fixture.bc7Colors(16,16),description=spec(bytes),valid=true,input=new ReloadInput(bytes);
		var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed)ready(input),function()return valid);
		var texture=gpu(description,recipe),family=new TextureArrayFamily("revoked");family.addTexture(texture);
		var plan=new TextureArrayPreparation(family),scratch=Bytes.alloc(64),part=plan.next(64,scratch);plan.acknowledge(part);
		Assert.equals(0,input.closed);valid=false;Assert.isFalse(plan.matches());Assert.raises(function()plan.next(64,scratch));plan.dispose();Assert.equals(1,input.closed);
		family.dispose();texture.dispose();
		for(failure in ["layout","io","streaming","open"]) {
			input=new ReloadInput(failure=="layout" ? Ktx2Fixture.bc7Colors(32,16) : bytes);input.fail=failure=="io";
			var reader=new Ktx2TextureRowSource(description,0,function(ready,failed){
				if(failure=="open")failed("unavailable");else if(failure=="streaming")ready(new BytesAssetSource(bytes));else ready(input);
			},function()return true).open();
			Assert.isFalse(reader.ready);Assert.notNull(reader.error);reader.close();reader.close();
			if(failure=="layout" || failure=="io")Assert.equals(1,input.closed);
		}
	}
	public function testReentrantCancellationDuringOpenClosesTheNewReader():Void {
		var bytes=Ktx2Fixture.bc7Colors(16,16),description=spec(bytes),input=new ReloadInput(bytes);
		var plan:TextureArrayPreparation=null;
		var recipe=new Ktx2TextureRowSource(description,0,function(ready,failed){plan.dispose();ready(input);},function()return true);
		var texture=gpu(description,recipe),family=new TextureArrayFamily("reentrant");family.addTexture(texture);plan=new TextureArrayPreparation(family);
		Assert.raises(function()plan.next(64,Bytes.alloc(64)));Assert.equals(1,input.closed);Assert.equals(0,input.reads);
		plan.dispose();Assert.isFalse(texture.data.disposed);family.dispose();texture.dispose();
	}
	public function testDeadlineYieldsBeforeOpenAndBetweenOpenMetadataAndRows():Void {
		for(stage in ["open","ready"]) {
			var description=spec(Ktx2Fixture.bc7Colors(16,16)),recipe=new DeadlineRowSource(description,stage);
			var texture=gpu(description,recipe),family=new TextureArrayFamily("deadline-"+stage);family.addTexture(texture);
			var plan=new TextureArrayPreparation(family),scratch=Bytes.alloc(256);
			Assert.isNull(plan.next(256,scratch,gx.utils.TimeTools.nowSeconds()-1));
			Assert.equals(0,recipe.opens);Assert.equals(0,recipe.reads);
			// The deliberately blocking test source crosses the supplied deadline inside
			// one indivisible operation, deterministically exercising the next yield check.
			recipe.deadline=gx.utils.TimeTools.nowSeconds()+.05;
			Assert.isNull(plan.next(256,scratch,recipe.deadline));
			Assert.equals(1,recipe.opens);Assert.equals(stage=="open" ? 0 : 1,recipe.polls);
			Assert.equals(0,recipe.reads);Assert.isFalse(plan.complete);
			Assert.equals(0,recipe.closes);
			var region=plan.next(256,scratch);Assert.notNull(region);plan.acknowledge(region);
			Assert.isTrue(plan.complete);Assert.equals(1,recipe.opens);Assert.equals(1,recipe.reads);Assert.equals(1,recipe.closes);
			plan.dispose();Assert.equals(1,recipe.closes);family.dispose();texture.dispose();
		}
	}
	public function testDeadlineYieldRetainsCancellationOwnership():Void {
		var description=spec(Ktx2Fixture.bc7Colors(16,16)),recipe=new DeadlineRowSource(description,"open");
		var texture=gpu(description,recipe),family=new TextureArrayFamily("deadline-cancel");family.addTexture(texture);
		var plan=new TextureArrayPreparation(family);recipe.deadline=gx.utils.TimeTools.nowSeconds()+.05;
		Assert.isNull(plan.next(256,Bytes.alloc(256),recipe.deadline));
		plan.dispose();plan.dispose();Assert.equals(1,recipe.closes);Assert.equals(0,recipe.reads);
		Assert.isFalse(texture.data.disposed);family.dispose();texture.dispose();
	}
	public function testRetainedDeadlineDoesNotAdvanceRows():Void {
		var texture=Texture.fromColor(8,8,0x123456),family=new TextureArrayFamily("retained-deadline");family.addTexture(texture);
		var plan=new TextureArrayPreparation(family);
		Assert.isNull(plan.next(256,null,gx.utils.TimeTools.nowSeconds()-1));Assert.equals(0,plan.rows[0]);
		var region=plan.next(256);Assert.notNull(region);plan.acknowledge(region);Assert.isTrue(plan.complete);
		plan.dispose();family.dispose();texture.dispose();
	}
}

private class DeadlineRowSource implements gx.textures.ITextureRowSource implements gx.textures.ITextureRowReader {
	var description:TextureUploadSpec;
	public var spec(get,never):TextureUploadSpec;
	function get_spec():TextureUploadSpec return description;
	public var valid(get,never):Bool;
	function get_valid():Bool return true;
	public var ready(get,never):Bool;
	function get_ready():Bool {polls++;if(stage=="ready")wait();return true;}
	public var error(get,never):Dynamic;
	function get_error():Dynamic return null;
	public var opens=0;
	public var polls=0;
	public var reads=0;
	public var closes=0;
	public var deadline=0.0;
	var stage:String;
	public function new(spec:TextureUploadSpec,stage:String){this.description=spec;this.stage=stage;}
	function wait():Void {while(gx.utils.TimeTools.nowSeconds()<=deadline){};stage="done";}
	public function open():gx.textures.ITextureRowReader {opens++;if(stage=="open")wait();return this;}
	public function readRows(row:Int,count:Int,destination:Bytes):Void {reads++;destination.fill(0,count*spec.rowBytes,0);}
	public function close():Void closes++;
}

private class ReloadInput implements IAssetByteSource {
	var source:BytesAssetSource;
	var payloadOffset:Int;
	public var closed=0;
	public var reads=0;
	public var largestPayloadRead=0;
	public var fail=false;
	public var length(get,never):Int;
	function get_length():Int return source.length;
	public var streaming(get,never):Bool;
	function get_streaming():Bool return true;
	public function new(bytes:Bytes){source=new BytesAssetSource(bytes);payloadOffset=new Ktx2Reader(source).level(0).offset;}
	public function readAt(offset:Int,destination:Bytes,destinationOffset:Int,count:Int):Void {
		reads++;if(fail)throw "read failed";
		if(offset>=payloadOffset)largestPayloadRead=Std.int(Math.max(largestPayloadRead,count));
		source.readAt(offset,destination,destinationOffset,count);
	}
	public function close():Void {if(closed==0){closed++;source.close();}}
}

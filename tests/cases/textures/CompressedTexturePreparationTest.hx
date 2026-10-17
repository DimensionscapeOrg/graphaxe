package cases.textures;

import gx.assets.PackedTextureVariantFamily;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePayloadSnapshot;
import gx.textures.TexturePlacement;
import gx.textures.TextureReplica;
import gx.textures.CompressedTextureData.CompressedTextureLevel;
import gx.textures._internal.TextureArrayPreparation;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

class CompressedTexturePreparationTest extends Test {
	public function testCompleteFormatAndMipLayoutsWithoutPayloadCopies():Void {
		for(format in [145,146].concat([for(i in 157...185)i])) {
			var texture=Texture.fromKtx2Bytes(Ktx2Fixture.rgba(19,17,5,format));
			var snapshot=new TexturePayloadSnapshot(texture.data),replica=new TextureReplica(texture.data);
			Assert.isTrue(snapshot.matches());Assert.equals(5,snapshot.specs.length);
			Assert.isTrue(replica.texture.data.compressed==texture.data.compressed);Assert.isNull(replica.texture.data.pixels);
			var bytes=0;
			for(i in 0...5) {Assert.isTrue(snapshot.bytes[i]==texture.data.compressed.levels[i].bytes);bytes+=snapshot.specs[i].byteLength;}
			Assert.equals(bytes,snapshot.byteLength);
			var family=new TextureArrayFamily("blocks");family.addTexture(replica.texture);
			var plan=new TextureArrayPreparation(family),uploaded=0,lastLevel=-1;
			while(!plan.complete) {
				var part=plan.next(snapshot.specs[0].rowBytes+7);
				Assert.isTrue(part.level>=lastLevel);lastLevel=part.level;
				Assert.isTrue(part.byteLength<=snapshot.specs[0].rowBytes+7);
				Assert.equals(0,part.rect.y%snapshot.specs[part.level].blockHeight);
				Assert.isTrue(part.rect.bottom<=snapshot.specs[part.level].height);
				uploaded+=part.byteLength;plan.acknowledge(part);
			}
			Assert.equals(bytes,uploaded);Assert.equals(4,lastLevel);Assert.isTrue(plan.matches());
			Assert.raises(replica.refresh);family.dispose();replica.dispose();Assert.isFalse(texture.data.disposed);texture.dispose();
		}
	}
	public function testCompressedPlacementRequiresAnIdenticalCompleteBacking():Void {
		var source=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,4)),replica=new TextureReplica(source.data);
		var placement=new TexturePlacement(source.data,replica.texture,new Rectangle(0,0,16,16));
		source.data.setPlacement(placement);Assert.isTrue(placement.valid && placement.identityUV);
		var raw=Texture.fromColor(16,16,0x123456),srgb=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,4,true));
		Assert.raises(function()new TexturePlacement(source.data,raw,new Rectangle(0,0,16,16)));
		Assert.raises(function()new TexturePlacement(source.data,srgb,new Rectangle(0,0,16,16)));
		var level=source.data.compressed.levels[0];
		source.data.compressed.levels[0]=new CompressedTextureLevel(16,16,level.bytes.sub(0,level.bytes.length));
		Assert.isFalse(placement.valid);Assert.isFalse(replica.matchesSource());
		placement.retire();replica.dispose();source.dispose();srgb.dispose();raw.dispose();
	}
	public function testMalformedPayloadAndAcknowledgementAreRejected():Void {
		var texture=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,4)),family=new TextureArrayFamily("guards");family.addTexture(texture);
		var plan=new TextureArrayPreparation(family),part=plan.next(64);part.byteOffset=1;
		Assert.raises(function()plan.acknowledge(part));Assert.equals(0,plan.rows[0]);
		part=plan.next(64);part.rect.height=3;Assert.raises(function()plan.acknowledge(part));
		var level=texture.data.compressed.levels[0];texture.data.compressed.levels[0]=new CompressedTextureLevel(16,16,level.bytes.sub(0,16));
		Assert.isFalse(TexturePayloadSnapshot.canBorrow(texture.data));Assert.isFalse(plan.matches());Assert.raises(function()new TextureReplica(texture.data));
		family.dispose();texture.dispose();
	}
}

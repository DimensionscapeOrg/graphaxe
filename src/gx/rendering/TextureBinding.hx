package gx.rendering;

import gx.textures.Texture;

/** Reusable, draw-local sampling description for external renderers.
 * UV inputs are relative to source TextureData, as in Texture.setupTextureCoordinates.
 * Resolve again before each draw; do not retain native handles across maintenance/reset.
 * No source ownership, pixels, UV buffers or family membership are changed.
 */
class TextureBinding {
	public var source(default,null):Texture;
	public var backing(default,null):Texture;
	public var handle:TextureHandle;
	/** -1 selects 2D; otherwise sample this layer with an array-capable shader. */
	public var arrayLayer(default,null):Int=-1;
	public var offsetU(default,null):Float=0;
	public var offsetV(default,null):Float=0;
	public var scaleU(default,null):Float=1;
	public var scaleV(default,null):Float=1;
	public var minU(default,null):Float=0;
	public var minV(default,null):Float=0;
	public var maxU(default,null):Float=1;
	public var maxV(default,null):Float=1;
	/** Clamp after the root-relative transform to preserve original CLAMP_TO_EDGE filtering. */
	public var clampRegion(default,null):Bool=false;
	public var placed(default,null):Bool=false;
	public function new() {}
	/** Caller declares whether its shader supports arrays and root-region UV remapping.
	 * Repeating samplers deliberately decline borrowed placement. An array-incapable
	 * path uses the original 2D source, not a fabricated layer or partial preparation.
	 */
	public function resolve(texture:Texture,allowArrays:Bool=false,allowRegions:Bool=true,repeat:Bool=false):TextureBinding {
		source=texture;backing=texture;handle=null;arrayLayer=-1;
		offsetU=offsetV=0;scaleU=scaleV=1;minU=minV=0;maxU=maxV=1;clampRegion=placed=false;
		if(texture==null || texture.data==null || texture.data.disposed){source=backing=null;return this;}
		var placement=texture.data.placement;
		if(!repeat && placement!=null && placement.valid && (allowRegions || placement.identityUV)
			&& (allowArrays || placement.backing.data.arrayFamily==null)) {
			backing=placement.backing;placed=true;
			offsetU=placement.offsetU;offsetV=placement.offsetV;scaleU=placement.scaleU;scaleV=placement.scaleV;
			clampRegion=!placement.identityUV;
			if(clampRegion) {
				minU=offsetU+.5/backing.data.width;minV=offsetV+.5/backing.data.height;
				maxU=offsetU+scaleU-.5/backing.data.width;maxV=offsetV+scaleV-.5/backing.data.height;
			}
		}
		if(allowArrays && backing.data.arrayFamily!=null)arrayLayer=backing.data.arrayFamilyLayer;
		return this;
	}
}

package cases.build;

import gx.rendering.macros.VulkanFilterFragment;
import utest.Assert;
import utest.Test;

/** A filter's shader for OpenGL is turned into one for Vulkan. That they compile and look the same is up to `VulkanProgramsTest` and `FilterPixelsWebGlTest`. */
class VulkanFilterFragmentTest extends Test {
	public function testWhatIsDeclared():Void {
		var made = new VulkanFilterFragment("
precision mediump float;
varying highp vec2 v_texCoord; // uniform float no;
uniform sampler2D u_texture;
uniform lowp float u_a;
uniform sampler2D sample;
uniform mat4 u_b;
/* uniform vec2 neither; */
vec4 read(sampler2D sampler, vec2 at) { return texture2D(sampler, at); }
void main() { gl_FragColor = read(u_texture, v_texCoord) + read(sample, gl_FragCoord.xy) * u_a; }");
		Assert.isNull(made.problem);
		Assert.same(["sample"], made.textures);
		Assert.same(["u_a:float", "u_b:mat4", "flip_u_texture:float", "flip_sample:float"], [for (uniform in made.uniforms) uniform.name + ":" + uniform.type]);
		Assert.stringContains("vec4 read(sampler2D gx_sampler, float flip_sampler, vec2 at) { return graphaxeTexture(gx_sampler, flip_sampler, at); }", made.source);
		Assert.stringContains("graphaxeColor = read(u_texture, flip_u_texture, v_texCoord) + read(gx_sample, flip_sample, graphaxeFragCoord.xy) * u_a;", made.source);
		Assert.isFalse(made.source.indexOf("varying") >= 0 || made.source.indexOf("neither") >= 0);
	}

	public function testWhatCannotBe():Void {
		Assert.stringContains("v_mine", new VulkanFilterFragment("varying vec2 v_mine; void main() {}").problem);
		Assert.stringContains("vec3", new VulkanFilterFragment("uniform vec3 u_color; void main() {}").problem);
		Assert.notNull(new VulkanFilterFragment("uniform float u_many[4]; void main() {}").problem);
	}
}

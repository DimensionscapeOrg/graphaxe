package showcase.core;

import gx.rendering.ShaderEffect;

@:graphaxeVulkanFragment("showcase/core/vulkan/shaders/showcase_pulse.frag.spv.b64")
class ShowcasePulseEffect extends ShaderEffect
{
	public function new(key:String)
	{
		super(key);
	}

	public override function getFragmentSource():String
	{
		return "
uniform float u_time;
uniform float u_glow;
uniform float u_surge;

vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	vec2 delta = texCoord - vec2(0.5, 0.5);
	float centerDistance = length(delta);
	vec2 direction = centerDistance > 0.0001 ? delta / centerDistance : vec2(0.0, 0.0);
	float angle = atan(delta.y, delta.x);
	float bodyMask = 1.0 - smoothstep(0.08, 0.74, centerDistance);
	float innerMask = 1.0 - smoothstep(0.0, 0.42, centerDistance);
	float rimMask = smoothstep(0.12, 0.84, 1.0 - centerDistance);
	float swirl = sin(angle * 6.0 + u_time * 3.6 - centerDistance * 18.0) * 0.018 * (0.7 + u_surge);
	float pulse = sin(centerDistance * 22.0 - u_time * 5.4) * 0.014 * u_glow;
	vec2 warpedUv = texCoord + vec2(-direction.y, direction.x) * swirl * bodyMask + direction * pulse * bodyMask;
	float uvMask = step(0.0, warpedUv.x) * step(0.0, warpedUv.y) * step(warpedUv.x, 1.0) * step(warpedUv.y, 1.0);
	vec2 safeUv = clamp(warpedUv, vec2(0.001, 0.001), vec2(0.999, 0.999));
	vec4 color = graphaxeSamplePrimaryTexture(safeUv, textureIndex);
	vec3 straightColor = color.a > 0.0001 ? color.rgb / color.a : vec3(0.0);
	float filament = max(0.0, sin(angle * 8.0 - u_time * 8.0 + centerDistance * 28.0));
	float crackle = max(0.0, sin(angle * 16.0 + u_time * 14.0 - centerDistance * 46.0));
	float containment = 0.38 + bodyMask * 0.62;
	straightColor *= containment;
	straightColor *= 0.86 + filament * 0.18 * bodyMask + innerMask * 0.16 * u_glow;
	straightColor += vec3(0.08, 0.22, 0.34) * innerMask * (0.16 + u_surge * 0.18);
	straightColor += vec3(0.30, 0.12, 0.02) * rimMask * u_glow * 0.72;
	straightColor += vec3(0.10, 0.28, 0.38) * crackle * bodyMask * 0.1 * (1.0 + u_surge);
	float alpha = color.a * sampledColor.a * uvMask * (0.82 + bodyMask * 0.18);
	return vec4(straightColor * alpha, alpha) * vertexColor;
}";
	}
}

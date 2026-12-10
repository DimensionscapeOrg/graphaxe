package gx.rendering.macros;

using StringTools;

/**
 * Turns the fragment shader of a {@link gx.filters.FragmentFilter}, which is written for OpenGL ES 2, into one for Vulkan.
 *
 * The coordinates stay as they are in OpenGL: a `v` read from a render target is turned over as it is read, as Vulkan's
 * lie the other way up, and `gl_FragCoord` counts from the lowest row. So a filter needs nothing said for Vulkan.
 */
@:dox(hide)
class VulkanFilterFragment
{
	/** Before the name of a sampler, that of the uniform that tells whether its `v` is turned over. */
	public static inline var FLIP:String = "flip_";
	public static inline var PRIMARY:String = "u_texture";

	/** Can be names in OpenGL ES 2, but not in what Vulkan is given. */
	private static final TAKEN = ["sample", "sampler", "buffer", "shared", "patch", "precise", "coherent", "readonly", "writeonly", "restrict", "subroutine"];

	/** For Vulkan. */
	public final source:String;
	/** In the order they lie in the uniform block, after the first `vec4`. */
	public final uniforms:Array<{name:String, type:String}> = [];
	/** The samplers but the first, in the order of their bindings. */
	public final textures:Array<String> = [];
	/** Why it can't be turned into one for Vulkan, or `null`. */
	public final problem:Null<String>;

	public function new(fragment:String)
	{
		var text = ~/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g.replace(fragment, "");
		var problem:String = null;
		text = ~/\bvarying\s+(?:(?:lowp|mediump|highp)\s+)?(\w+)\s+(\w+)\s*;/g.map(text, declaration ->
		{
			var name = declaration.matched(2);
			if (name != "v_texCoord" && name != "v_color") problem = "varying `" + name + "`, which only a vertex shader of its own could set";
			return "";
		});
		var samplers = [PRIMARY];
		text = ~/\buniform\s+(?:(?:lowp|mediump|highp)\s+)?(\w+)\s+(\w+)\s*;/g.map(text, declaration ->
		{
			var type = declaration.matched(1), name = declaration.matched(2);
			switch (type)
			{
				case "sampler2D":
					if (name != PRIMARY)
					{
						samplers.push(name);
						textures.push(name);
					}
				case "float", "vec2", "vec4", "mat4":
					uniforms.push({name: name, type: type});
				default:
					problem = "uniform `" + name + "` is a " + type + ", which a filter can't set";
			}
			return "";
		});
		if (~/\buniform\b/.match(text)) problem = "a uniform that is declared in a way that isn't understood";
		this.problem = problem;
		for (name in samplers) uniforms.push({name: FLIP + name, type: "float"});
		// A sampler that is handed to a function has the way up of its texture handed on with it
		~/\bsampler2D\s+(\w+)/g.map(text, parameter ->
		{
			if (samplers.indexOf(parameter.matched(1)) < 0) samplers.push(parameter.matched(1));
			return "";
		});
		text = ~/\bsampler2D\s+(\w+)/g.map(text, parameter -> "sampler2D " + safe(parameter.matched(1)) + ", float " + FLIP + parameter.matched(1));
		text = ~/(sampler2D\s+|float\s+)?\b([A-Za-z_]\w*)/g.map(text, word ->
		{
			var before = word.matched(1) != null ? word.matched(1) : "", name = word.matched(2);
			if (before.startsWith("sampler2D")) return before + name;
			if (samplers.indexOf(name) >= 0) return before + safe(name) + ", " + FLIP + name;
			return before + switch (name)
			{
				case "sampler2D": name;
				case "texture2D": "graphaxeTexture";
				case "gl_FragColor": "graphaxeColor";
				case "gl_FragCoord": "graphaxeFragCoord";
				case "main": "graphaxeMain";
				default: safe(name);
			}
		});
		var lines = [
			"#version 450", "", "layout(location = 0) in vec2 v_texCoord;", "layout(location = 1) in vec4 v_color;",
			"layout(location = 0) out vec4 graphaxeOut;", "", "layout(set = 0, binding = 0) uniform sampler2D u_texture;"
		];
		for (index in 0...textures.length) lines.push("layout(set = 0, binding = " + (2 + index) + ") uniform sampler2D " + safe(textures[index]) + ";");
		lines.push("");
		lines.push("layout(set = 0, binding = 1, std140) uniform FilterUniforms");
		lines.push("{");
		lines.push("\tvec4 u_graphaxeCore; // the target's height is the last");
		for (uniform in uniforms) lines.push("\t" + uniform.type + " " + safe(uniform.name) + ";");
		lines.push("};");
		lines.push("");
		lines.push("vec4 graphaxeColor = vec4(0.0);");
		lines.push("vec4 graphaxeFragCoord;");
		lines.push("");
		lines.push("vec4 graphaxeTexture(sampler2D source, float flip, vec2 uv)");
		lines.push("{");
		lines.push("\treturn texture(source, vec2(uv.x, mix(uv.y, 1.0 - uv.y, flip)));");
		lines.push("}");
		lines.push("");
		lines.push("vec4 graphaxeTexture(sampler2D source, float flip, vec2 uv, float bias)");
		lines.push("{");
		lines.push("\treturn texture(source, vec2(uv.x, mix(uv.y, 1.0 - uv.y, flip)), bias);");
		lines.push("}");
		for (line in text.split("\n")) if (line.trim() != "" || lines[lines.length - 1] != "") lines.push(line.rtrim());
		if (lines[lines.length - 1] != "") lines.push("");
		lines.push("void main()");
		lines.push("{");
		lines.push("\tgraphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);");
		lines.push("\tgraphaxeMain();");
		lines.push("\tgraphaxeOut = graphaxeColor;");
		lines.push("}");
		lines.push("");
		source = lines.join("\n");
	}

	private static function safe(name:String):String
	{
		return TAKEN.indexOf(name) >= 0 ? "gx_" + name : name;
	}
}

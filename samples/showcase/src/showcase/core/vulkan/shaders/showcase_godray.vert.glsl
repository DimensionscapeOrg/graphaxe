#version 450

layout(location = 0) in vec2 a_position;
layout(location = 1) in vec2 a_texCoord;
layout(location = 2) in vec4 a_color;
layout(location = 3) in vec3 a_settings;

layout(location = 0) out vec2 v_texCoord;
layout(location = 1) out vec4 v_color;
layout(location = 2) out vec3 v_settings;

void main()
{
	gl_Position = vec4(a_position, 0.0, 1.0);
	v_texCoord = a_texCoord;
	v_color = a_color;
	v_settings = a_settings;
}

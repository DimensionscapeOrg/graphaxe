#include <hxcpp.h>
#include <windows.h>
#include <GL/gl.h>
#include <SDL_opengl.h>
#include <SDL_opengl_glext.h>
#include "NanoVGBridge.h"

static void* hx_nvg_get_proc(const char* name)
{
	void* proc = (void*)wglGetProcAddress(name);
	if (proc == 0 || proc == (void*)0x1 || proc == (void*)0x2 || proc == (void*)0x3 || proc == (void*)-1)
	{
		proc = 0;
	}

	return proc;
}

static bool hx_nvg_gl_ready = false;

static PFNGLACTIVETEXTUREPROC hx_glActiveTexture = 0;
static PFNGLATTACHSHADERPROC hx_glAttachShader = 0;
static PFNGLBINDATTRIBLOCATIONPROC hx_glBindAttribLocation = 0;
static PFNGLBINDBUFFERPROC hx_glBindBuffer = 0;
static PFNGLBINDBUFFERRANGEPROC hx_glBindBufferRange = 0;
static PFNGLBINDVERTEXARRAYPROC hx_glBindVertexArray = 0;
static PFNGLBLENDFUNCSEPARATEPROC hx_glBlendFuncSeparate = 0;
static PFNGLBUFFERDATAPROC hx_glBufferData = 0;
static PFNGLCOMPILESHADERPROC hx_glCompileShader = 0;
static PFNGLCREATEPROGRAMPROC hx_glCreateProgram = 0;
static PFNGLCREATESHADERPROC hx_glCreateShader = 0;
static PFNGLDELETEBUFFERSPROC hx_glDeleteBuffers = 0;
static PFNGLDELETEPROGRAMPROC hx_glDeleteProgram = 0;
static PFNGLDELETESHADERPROC hx_glDeleteShader = 0;
static PFNGLDELETEVERTEXARRAYSPROC hx_glDeleteVertexArrays = 0;
static PFNGLDISABLEVERTEXATTRIBARRAYPROC hx_glDisableVertexAttribArray = 0;
static PFNGLENABLEVERTEXATTRIBARRAYPROC hx_glEnableVertexAttribArray = 0;
static PFNGLGENBUFFERSPROC hx_glGenBuffers = 0;
static PFNGLGENERATEMIPMAPPROC hx_glGenerateMipmap = 0;
static PFNGLGENVERTEXARRAYSPROC hx_glGenVertexArrays = 0;
static PFNGLGETATTRIBLOCATIONPROC hx_glGetAttribLocation = 0;
static PFNGLGETPROGRAMINFOLOGPROC hx_glGetProgramInfoLog = 0;
static PFNGLGETPROGRAMIVPROC hx_glGetProgramiv = 0;
static PFNGLGETSHADERINFOLOGPROC hx_glGetShaderInfoLog = 0;
static PFNGLGETSHADERIVPROC hx_glGetShaderiv = 0;
static PFNGLGETUNIFORMBLOCKINDEXPROC hx_glGetUniformBlockIndex = 0;
static PFNGLGETUNIFORMLOCATIONPROC hx_glGetUniformLocation = 0;
static PFNGLLINKPROGRAMPROC hx_glLinkProgram = 0;
static PFNGLSHADERSOURCEPROC hx_glShaderSource = 0;
static PFNGLSTENCILOPSEPARATEPROC hx_glStencilOpSeparate = 0;
static PFNGLUNIFORM1FPROC hx_glUniform1f = 0;
static PFNGLUNIFORM1IPROC hx_glUniform1i = 0;
static PFNGLUNIFORM2FVPROC hx_glUniform2fv = 0;
static PFNGLUNIFORM4FVPROC hx_glUniform4fv = 0;
static PFNGLUNIFORMBLOCKBINDINGPROC hx_glUniformBlockBinding = 0;
static PFNGLUSEPROGRAMPROC hx_glUseProgram = 0;
static PFNGLVERTEXATTRIBPOINTERPROC hx_glVertexAttribPointer = 0;

static bool hx_nvg_init_gl()
{
	if (hx_nvg_gl_ready) return true;

	#define LOAD_GL(proc, type) hx_##proc = (type)hx_nvg_get_proc(#proc)

	LOAD_GL(glActiveTexture, PFNGLACTIVETEXTUREPROC);
	LOAD_GL(glAttachShader, PFNGLATTACHSHADERPROC);
	LOAD_GL(glBindAttribLocation, PFNGLBINDATTRIBLOCATIONPROC);
	LOAD_GL(glBindBuffer, PFNGLBINDBUFFERPROC);
	LOAD_GL(glBindBufferRange, PFNGLBINDBUFFERRANGEPROC);
	LOAD_GL(glBindVertexArray, PFNGLBINDVERTEXARRAYPROC);
	LOAD_GL(glBlendFuncSeparate, PFNGLBLENDFUNCSEPARATEPROC);
	LOAD_GL(glBufferData, PFNGLBUFFERDATAPROC);
	LOAD_GL(glCompileShader, PFNGLCOMPILESHADERPROC);
	LOAD_GL(glCreateProgram, PFNGLCREATEPROGRAMPROC);
	LOAD_GL(glCreateShader, PFNGLCREATESHADERPROC);
	LOAD_GL(glDeleteBuffers, PFNGLDELETEBUFFERSPROC);
	LOAD_GL(glDeleteProgram, PFNGLDELETEPROGRAMPROC);
	LOAD_GL(glDeleteShader, PFNGLDELETESHADERPROC);
	LOAD_GL(glDeleteVertexArrays, PFNGLDELETEVERTEXARRAYSPROC);
	LOAD_GL(glDisableVertexAttribArray, PFNGLDISABLEVERTEXATTRIBARRAYPROC);
	LOAD_GL(glEnableVertexAttribArray, PFNGLENABLEVERTEXATTRIBARRAYPROC);
	LOAD_GL(glGenBuffers, PFNGLGENBUFFERSPROC);
	LOAD_GL(glGenerateMipmap, PFNGLGENERATEMIPMAPPROC);
	LOAD_GL(glGenVertexArrays, PFNGLGENVERTEXARRAYSPROC);
	LOAD_GL(glGetAttribLocation, PFNGLGETATTRIBLOCATIONPROC);
	LOAD_GL(glGetProgramInfoLog, PFNGLGETPROGRAMINFOLOGPROC);
	LOAD_GL(glGetProgramiv, PFNGLGETPROGRAMIVPROC);
	LOAD_GL(glGetShaderInfoLog, PFNGLGETSHADERINFOLOGPROC);
	LOAD_GL(glGetShaderiv, PFNGLGETSHADERIVPROC);
	LOAD_GL(glGetUniformBlockIndex, PFNGLGETUNIFORMBLOCKINDEXPROC);
	LOAD_GL(glGetUniformLocation, PFNGLGETUNIFORMLOCATIONPROC);
	LOAD_GL(glLinkProgram, PFNGLLINKPROGRAMPROC);
	LOAD_GL(glShaderSource, PFNGLSHADERSOURCEPROC);
	LOAD_GL(glStencilOpSeparate, PFNGLSTENCILOPSEPARATEPROC);
	LOAD_GL(glUniform1f, PFNGLUNIFORM1FPROC);
	LOAD_GL(glUniform1i, PFNGLUNIFORM1IPROC);
	LOAD_GL(glUniform2fv, PFNGLUNIFORM2FVPROC);
	LOAD_GL(glUniform4fv, PFNGLUNIFORM4FVPROC);
	LOAD_GL(glUniformBlockBinding, PFNGLUNIFORMBLOCKBINDINGPROC);
	LOAD_GL(glUseProgram, PFNGLUSEPROGRAMPROC);
	LOAD_GL(glVertexAttribPointer, PFNGLVERTEXATTRIBPOINTERPROC);

	#undef LOAD_GL

	hx_nvg_gl_ready =
		hx_glActiveTexture &&
		hx_glAttachShader &&
		hx_glBindAttribLocation &&
		hx_glBindBuffer &&
		hx_glBindBufferRange &&
		hx_glBindVertexArray &&
		hx_glBlendFuncSeparate &&
		hx_glBufferData &&
		hx_glCompileShader &&
		hx_glCreateProgram &&
		hx_glCreateShader &&
		hx_glDeleteBuffers &&
		hx_glDeleteProgram &&
		hx_glDeleteShader &&
		hx_glDeleteVertexArrays &&
		hx_glDisableVertexAttribArray &&
		hx_glEnableVertexAttribArray &&
		hx_glGenBuffers &&
		hx_glGenerateMipmap &&
		hx_glGenVertexArrays &&
		hx_glGetAttribLocation &&
		hx_glGetProgramInfoLog &&
		hx_glGetProgramiv &&
		hx_glGetShaderInfoLog &&
		hx_glGetShaderiv &&
		hx_glGetUniformBlockIndex &&
		hx_glGetUniformLocation &&
		hx_glLinkProgram &&
		hx_glShaderSource &&
		hx_glStencilOpSeparate &&
		hx_glUniform1f &&
		hx_glUniform1i &&
		hx_glUniform2fv &&
		hx_glUniform4fv &&
		hx_glUniformBlockBinding &&
		hx_glUseProgram &&
		hx_glVertexAttribPointer;

	return hx_nvg_gl_ready;
}

#define glActiveTexture hx_glActiveTexture
#define glAttachShader hx_glAttachShader
#define glBindAttribLocation hx_glBindAttribLocation
#define glBindBuffer hx_glBindBuffer
#define glBindBufferRange hx_glBindBufferRange
#define glBindVertexArray hx_glBindVertexArray
#define glBlendFuncSeparate hx_glBlendFuncSeparate
#define glBufferData hx_glBufferData
#define glCompileShader hx_glCompileShader
#define glCreateProgram hx_glCreateProgram
#define glCreateShader hx_glCreateShader
#define glDeleteBuffers hx_glDeleteBuffers
#define glDeleteProgram hx_glDeleteProgram
#define glDeleteShader hx_glDeleteShader
#define glDeleteVertexArrays hx_glDeleteVertexArrays
#define glDisableVertexAttribArray hx_glDisableVertexAttribArray
#define glEnableVertexAttribArray hx_glEnableVertexAttribArray
#define glGenBuffers hx_glGenBuffers
#define glGenerateMipmap hx_glGenerateMipmap
#define glGenVertexArrays hx_glGenVertexArrays
#define glGetAttribLocation hx_glGetAttribLocation
#define glGetProgramInfoLog hx_glGetProgramInfoLog
#define glGetProgramiv hx_glGetProgramiv
#define glGetShaderInfoLog hx_glGetShaderInfoLog
#define glGetShaderiv hx_glGetShaderiv
#define glGetUniformBlockIndex hx_glGetUniformBlockIndex
#define glGetUniformLocation hx_glGetUniformLocation
#define glLinkProgram hx_glLinkProgram
#define glShaderSource hx_glShaderSource
#define glStencilOpSeparate hx_glStencilOpSeparate
#define glUniform1f hx_glUniform1f
#define glUniform1i hx_glUniform1i
#define glUniform2fv hx_glUniform2fv
#define glUniform4fv hx_glUniform4fv
#define glUniformBlockBinding hx_glUniformBlockBinding
#define glUseProgram hx_glUseProgram
#define glVertexAttribPointer hx_glVertexAttribPointer

#include "nanovg.h"
#define NANOVG_GL3_IMPLEMENTATION
#include "nanovg_gl.h"

static inline NVGcontext* hx_nvg_ctx(HxNanoVGContext ctx)
{
	return reinterpret_cast<NVGcontext*>(ctx);
}

static inline const char* hx_nvg_string(::String value)
{
	return value == null() ? "" : value.utf8_str();
}

static inline NVGcolor hx_nvg_rgba(int r, int g, int b, int a)
{
	return nvgRGBA((unsigned char)r, (unsigned char)g, (unsigned char)b, (unsigned char)a);
}

static inline NVGpaint hx_nvg_image_paint(int image, float width, float height, float a, float b, float c, float d, float tx, float ty, float alpha)
{
	NVGpaint paint;
	memset(&paint, 0, sizeof(paint));
	paint.xform[0] = a;
	paint.xform[1] = b;
	paint.xform[2] = c;
	paint.xform[3] = d;
	paint.xform[4] = tx;
	paint.xform[5] = ty;
	paint.extent[0] = width;
	paint.extent[1] = height;
	paint.image = image;
	paint.innerColor = paint.outerColor = nvgRGBAf(1.0f, 1.0f, 1.0f, alpha);
	return paint;
}

static GLuint hx_nvg_texture_program = 0;
static GLuint hx_nvg_texture_shader_vert = 0;
static GLuint hx_nvg_texture_shader_frag = 0;
static GLuint hx_nvg_texture_vbo = 0;
static GLuint hx_nvg_texture_vao = 0;
static GLint hx_nvg_texture_uniform_sampler = -1;
static GLint hx_nvg_texture_uniform_alpha = -1;

static void hx_nvg_reset_texture_drawer_internal()
{
	if (hx_nvg_texture_vbo != 0)
	{
		glDeleteBuffers(1, &hx_nvg_texture_vbo);
		hx_nvg_texture_vbo = 0;
	}

	if (hx_nvg_texture_vao != 0)
	{
		glDeleteVertexArrays(1, &hx_nvg_texture_vao);
		hx_nvg_texture_vao = 0;
	}

	if (hx_nvg_texture_program != 0)
	{
		glDeleteProgram(hx_nvg_texture_program);
		hx_nvg_texture_program = 0;
	}

	if (hx_nvg_texture_shader_vert != 0)
	{
		glDeleteShader(hx_nvg_texture_shader_vert);
		hx_nvg_texture_shader_vert = 0;
	}

	if (hx_nvg_texture_shader_frag != 0)
	{
		glDeleteShader(hx_nvg_texture_shader_frag);
		hx_nvg_texture_shader_frag = 0;
	}

	hx_nvg_texture_uniform_sampler = -1;
	hx_nvg_texture_uniform_alpha = -1;
}

static GLuint hx_nvg_compile_shader(GLenum type, const char* source)
{
	GLuint shader = glCreateShader(type);
	if (shader == 0)
	{
		return 0;
	}

	glShaderSource(shader, 1, &source, 0);
	glCompileShader(shader);

	GLint status = 0;
	glGetShaderiv(shader, GL_COMPILE_STATUS, &status);

	if (status == GL_FALSE)
	{
		char log[1024];
		GLsizei length = 0;
		log[0] = '\0';
		glGetShaderInfoLog(shader, sizeof(log) - 1, &length, log);
		log[length < (GLsizei)(sizeof(log) - 1) ? length : (GLsizei)(sizeof(log) - 1)] = '\0';
		OutputDebugStringA("NanoVG texture shader compile failed:\n");
		OutputDebugStringA(log);
		OutputDebugStringA("\n");
		glDeleteShader(shader);
		return 0;
	}

	return shader;
}

static bool hx_nvg_ensure_texture_drawer()
{
	if (!hx_nvg_init_gl())
	{
		return false;
	}

	if (hx_nvg_texture_program != 0 && hx_nvg_texture_vbo != 0 && hx_nvg_texture_vao != 0)
	{
		return true;
	}

	hx_nvg_reset_texture_drawer_internal();

	static const char* vertexSource =
		"#version 330 core\n"
		"layout(location = 0) in vec2 aPosition;\n"
		"layout(location = 1) in vec2 aTexCoord;\n"
		"out vec2 vTexCoord;\n"
		"void main() {\n"
		"	vTexCoord = aTexCoord;\n"
		"	gl_Position = vec4(aPosition, 0.0, 1.0);\n"
		"}\n";

	static const char* fragmentSource =
		"#version 330 core\n"
		"uniform sampler2D uTexture;\n"
		"uniform float uAlpha;\n"
		"in vec2 vTexCoord;\n"
		"out vec4 fragColor;\n"
		"void main() {\n"
		"	fragColor = texture(uTexture, vTexCoord) * uAlpha;\n"
		"}\n";

	hx_nvg_texture_shader_vert = hx_nvg_compile_shader(GL_VERTEX_SHADER, vertexSource);
	hx_nvg_texture_shader_frag = hx_nvg_compile_shader(GL_FRAGMENT_SHADER, fragmentSource);

	if (hx_nvg_texture_shader_vert == 0 || hx_nvg_texture_shader_frag == 0)
	{
		hx_nvg_reset_texture_drawer_internal();
		return false;
	}

	hx_nvg_texture_program = glCreateProgram();
	if (hx_nvg_texture_program == 0)
	{
		hx_nvg_reset_texture_drawer_internal();
		return false;
	}

	glAttachShader(hx_nvg_texture_program, hx_nvg_texture_shader_vert);
	glAttachShader(hx_nvg_texture_program, hx_nvg_texture_shader_frag);
	glBindAttribLocation(hx_nvg_texture_program, 0, "aPosition");
	glBindAttribLocation(hx_nvg_texture_program, 1, "aTexCoord");
	glLinkProgram(hx_nvg_texture_program);

	GLint status = 0;
	glGetProgramiv(hx_nvg_texture_program, GL_LINK_STATUS, &status);

	if (status == GL_FALSE)
	{
		char log[1024];
		GLsizei length = 0;
		log[0] = '\0';
		glGetProgramInfoLog(hx_nvg_texture_program, sizeof(log) - 1, &length, log);
		log[length < (GLsizei)(sizeof(log) - 1) ? length : (GLsizei)(sizeof(log) - 1)] = '\0';
		OutputDebugStringA("NanoVG texture shader link failed:\n");
		OutputDebugStringA(log);
		OutputDebugStringA("\n");
		hx_nvg_reset_texture_drawer_internal();
		return false;
	}

	hx_nvg_texture_uniform_sampler = glGetUniformLocation(hx_nvg_texture_program, "uTexture");
	hx_nvg_texture_uniform_alpha = glGetUniformLocation(hx_nvg_texture_program, "uAlpha");

	if (hx_nvg_texture_uniform_sampler < 0 || hx_nvg_texture_uniform_alpha < 0)
	{
		hx_nvg_reset_texture_drawer_internal();
		return false;
	}

	glGenVertexArrays(1, &hx_nvg_texture_vao);
	glGenBuffers(1, &hx_nvg_texture_vbo);

	if (hx_nvg_texture_vao == 0 || hx_nvg_texture_vbo == 0)
	{
		hx_nvg_reset_texture_drawer_internal();
		return false;
	}

	glBindVertexArray(hx_nvg_texture_vao);
	glBindBuffer(GL_ARRAY_BUFFER, hx_nvg_texture_vbo);
	glBufferData(GL_ARRAY_BUFFER, sizeof(float) * 16, 0, GL_STREAM_DRAW);
	glEnableVertexAttribArray(0);
	glEnableVertexAttribArray(1);
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(float) * 4, (const void*)0);
	glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(float) * 4, (const void*)(sizeof(float) * 2));
	glBindVertexArray(0);
	glBindBuffer(GL_ARRAY_BUFFER, 0);

	return true;
}

HxNanoVGContext hx_nvg_create_gl3(int flags)
{
	if (!hx_nvg_init_gl()) return 0;
	return nvgCreateGL3(flags);
}

void hx_nvg_delete(HxNanoVGContext ctx)
{
	if (ctx != 0)
	{
		nvgDeleteGL3(hx_nvg_ctx(ctx));
	}
}

void hx_nvg_begin_frame(HxNanoVGContext ctx, float width, float height, float pixelRatio)
{
	nvgBeginFrame(hx_nvg_ctx(ctx), width, height, pixelRatio);
}

void hx_nvg_end_frame(HxNanoVGContext ctx)
{
	nvgEndFrame(hx_nvg_ctx(ctx));
}

void hx_nvg_begin_path(HxNanoVGContext ctx)
{
	nvgBeginPath(hx_nvg_ctx(ctx));
}

void hx_nvg_move_to(HxNanoVGContext ctx, float x, float y)
{
	nvgMoveTo(hx_nvg_ctx(ctx), x, y);
}

void hx_nvg_line_to(HxNanoVGContext ctx, float x, float y)
{
	nvgLineTo(hx_nvg_ctx(ctx), x, y);
}

void hx_nvg_bezier_to(HxNanoVGContext ctx, float c1x, float c1y, float c2x, float c2y, float x, float y)
{
	nvgBezierTo(hx_nvg_ctx(ctx), c1x, c1y, c2x, c2y, x, y);
}

void hx_nvg_quad_to(HxNanoVGContext ctx, float cx, float cy, float x, float y)
{
	nvgQuadTo(hx_nvg_ctx(ctx), cx, cy, x, y);
}

void hx_nvg_close_path(HxNanoVGContext ctx)
{
	nvgClosePath(hx_nvg_ctx(ctx));
}

void hx_nvg_path_winding(HxNanoVGContext ctx, int dir)
{
	nvgPathWinding(hx_nvg_ctx(ctx), dir);
}

void hx_nvg_rect(HxNanoVGContext ctx, float x, float y, float w, float h)
{
	nvgRect(hx_nvg_ctx(ctx), x, y, w, h);
}

void hx_nvg_rounded_rect(HxNanoVGContext ctx, float x, float y, float w, float h, float r)
{
	nvgRoundedRect(hx_nvg_ctx(ctx), x, y, w, h, r);
}

void hx_nvg_rounded_rect_varying(HxNanoVGContext ctx, float x, float y, float w, float h, float topLeft, float topRight, float bottomRight, float bottomLeft)
{
	nvgRoundedRectVarying(hx_nvg_ctx(ctx), x, y, w, h, topLeft, topRight, bottomRight, bottomLeft);
}

void hx_nvg_fill_linear_gradient(HxNanoVGContext ctx, float sx, float sy, float ex, float ey, int r0, int g0, int b0, int a0, int r1, int g1, int b1, int a1)
{
	NVGcontext* nvg = hx_nvg_ctx(ctx);
	if (nvg == NULL) return;
	NVGpaint paint = nvgLinearGradient(nvg, sx, sy, ex, ey, nvgRGBA((unsigned char)r0, (unsigned char)g0, (unsigned char)b0, (unsigned char)a0),
		nvgRGBA((unsigned char)r1, (unsigned char)g1, (unsigned char)b1, (unsigned char)a1));
	nvgFillPaint(nvg, paint);
}

void hx_nvg_fill_radial_gradient(HxNanoVGContext ctx, float cx, float cy, float innerRadius, float outerRadius, int r0, int g0, int b0, int a0, int r1, int g1, int b1, int a1)
{
	NVGcontext* nvg = hx_nvg_ctx(ctx);
	if (nvg == NULL) return;
	NVGpaint paint = nvgRadialGradient(nvg, cx, cy, innerRadius, outerRadius, nvgRGBA((unsigned char)r0, (unsigned char)g0, (unsigned char)b0, (unsigned char)a0),
		nvgRGBA((unsigned char)r1, (unsigned char)g1, (unsigned char)b1, (unsigned char)a1));
	nvgFillPaint(nvg, paint);
}

void hx_nvg_circle(HxNanoVGContext ctx, float cx, float cy, float r)
{
	nvgCircle(hx_nvg_ctx(ctx), cx, cy, r);
}

void hx_nvg_ellipse(HxNanoVGContext ctx, float cx, float cy, float rx, float ry)
{
	nvgEllipse(hx_nvg_ctx(ctx), cx, cy, rx, ry);
}

void hx_nvg_draw_image_rect(HxNanoVGContext ctx, int image, float x, float y, float w, float h, float alpha)
{
	NVGcontext* nvg = hx_nvg_ctx(ctx);
	NVGpaint paint = nvgImagePattern(nvg, x, y, w, h, 0.0f, image, alpha);
	nvgBeginPath(nvg);
	nvgRect(nvg, x, y, w, h);
	nvgFillPaint(nvg, paint);
	nvgFill(nvg);
}

void hx_nvg_replay_path(HxNanoVGContext ctx, ::Array< int > commands, ::Array< Float > values)
{
	if (ctx == 0 || commands == null())
	{
		return;
	}

	NVGcontext* nvg = hx_nvg_ctx(ctx);
	int valueIndex = 0;
	int valueLength = values == null() ? 0 : values->length;

	for (int i = 0; i < commands->length; ++i)
	{
		switch (commands[i])
		{
			case 1:
				if (valueIndex + 1 >= valueLength) return;
				nvgMoveTo(nvg, values[valueIndex], values[valueIndex + 1]);
				valueIndex += 2;
				break;

			case 2:
				if (valueIndex + 1 >= valueLength) return;
				nvgLineTo(nvg, values[valueIndex], values[valueIndex + 1]);
				valueIndex += 2;
				break;

			case 3:
				if (valueIndex + 3 >= valueLength) return;
				nvgQuadTo(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2], values[valueIndex + 3]);
				valueIndex += 4;
				break;

			case 4:
				if (valueIndex + 5 >= valueLength) return;
				nvgBezierTo(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2], values[valueIndex + 3], values[valueIndex + 4], values[valueIndex + 5]);
				valueIndex += 6;
				break;

			case 5:
				if (valueIndex + 3 >= valueLength) return;
				nvgRect(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2], values[valueIndex + 3]);
				valueIndex += 4;
				break;

			case 6:
				if (valueIndex + 4 >= valueLength) return;
				nvgRoundedRect(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2], values[valueIndex + 3], values[valueIndex + 4]);
				valueIndex += 5;
				break;

			case 7:
				if (valueIndex + 2 >= valueLength) return;
				nvgCircle(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2]);
				valueIndex += 3;
				break;

			case 8:
				if (valueIndex + 3 >= valueLength) return;
				nvgEllipse(nvg, values[valueIndex], values[valueIndex + 1], values[valueIndex + 2], values[valueIndex + 3]);
				valueIndex += 4;
				break;

			default:
				return;
		}
	}
}

void hx_nvg_fill_rgba(HxNanoVGContext ctx, int r, int g, int b, int a)
{
	nvgFillColor(hx_nvg_ctx(ctx), hx_nvg_rgba(r, g, b, a));
}

void hx_nvg_stroke_rgba(HxNanoVGContext ctx, int r, int g, int b, int a)
{
	nvgStrokeColor(hx_nvg_ctx(ctx), hx_nvg_rgba(r, g, b, a));
}

void hx_nvg_stroke_width(HxNanoVGContext ctx, float value)
{
	nvgStrokeWidth(hx_nvg_ctx(ctx), value);
}

void hx_nvg_line_cap(HxNanoVGContext ctx, int cap)
{
	nvgLineCap(hx_nvg_ctx(ctx), cap);
}

void hx_nvg_line_join(HxNanoVGContext ctx, int join)
{
	nvgLineJoin(hx_nvg_ctx(ctx), join);
}

void hx_nvg_miter_limit(HxNanoVGContext ctx, float value)
{
	nvgMiterLimit(hx_nvg_ctx(ctx), value);
}

void hx_nvg_fill(HxNanoVGContext ctx)
{
	nvgFill(hx_nvg_ctx(ctx));
}

void hx_nvg_stroke(HxNanoVGContext ctx)
{
	nvgStroke(hx_nvg_ctx(ctx));
}

void hx_nvg_save(HxNanoVGContext ctx)
{
	nvgSave(hx_nvg_ctx(ctx));
}

void hx_nvg_restore(HxNanoVGContext ctx)
{
	nvgRestore(hx_nvg_ctx(ctx));
}

void hx_nvg_reset_transform(HxNanoVGContext ctx)
{
	nvgResetTransform(hx_nvg_ctx(ctx));
}

void hx_nvg_transform(HxNanoVGContext ctx, float a, float b, float c, float d, float tx, float ty)
{
	nvgTransform(hx_nvg_ctx(ctx), a, b, c, d, tx, ty);
}

void hx_nvg_global_alpha(HxNanoVGContext ctx, float alpha)
{
	nvgGlobalAlpha(hx_nvg_ctx(ctx), alpha);
}

int hx_nvg_create_image_rgba(HxNanoVGContext ctx, int w, int h, int imageFlags, ::Array<unsigned char> data)
{
	const unsigned char* bytes = (data == null() || data->length == 0) ? 0 : &data[0];
	return nvgCreateImageRGBA(hx_nvg_ctx(ctx), w, h, imageFlags, bytes);
}

int hx_nvg_create_image_from_handle(HxNanoVGContext ctx, int textureId, int w, int h, int imageFlags)
{
	return nvglCreateImageFromHandleGL3(hx_nvg_ctx(ctx), (GLuint)textureId, w, h, imageFlags);
}

bool hx_nvg_draw_texture_rect(int textureId, float stageWidth, float stageHeight, float x, float y, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha)
{
	if (textureId <= 0 || stageWidth <= 0.0f || stageHeight <= 0.0f)
	{
		return false;
	}

	if (!hx_nvg_ensure_texture_drawer())
	{
		return false;
	}

	auto transformPoint = [&](float px, float py, float& outX, float& outY)
	{
		outX = (a * px) + (c * py) + tx;
		outY = (b * px) + (d * py) + ty;
	};

	float x0, y0, x1, y1, x2, y2, x3, y3;
	transformPoint(x, y, x0, y0);
	transformPoint(x + w, y, x1, y1);
	transformPoint(x, y + h, x2, y2);
	transformPoint(x + w, y + h, x3, y3);

	auto clipX = [stageWidth](float value) { return (value * 2.0f / stageWidth) - 1.0f; };
	auto clipY = [stageHeight](float value) { return 1.0f - (value * 2.0f / stageHeight); };

	const float vertices[] =
	{
		clipX(x0), clipY(y0), 0.0f, 1.0f,
		clipX(x1), clipY(y1), 1.0f, 1.0f,
		clipX(x2), clipY(y2), 0.0f, 0.0f,
		clipX(x3), clipY(y3), 1.0f, 0.0f,
	};

	glDisable(GL_CULL_FACE);
	glDisable(GL_DEPTH_TEST);
	glDisable(GL_SCISSOR_TEST);
	glDisable(GL_STENCIL_TEST);
	glDepthMask(GL_FALSE);
	glEnable(GL_BLEND);
	glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
	glActiveTexture(GL_TEXTURE0);
	glBindTexture(GL_TEXTURE_2D, (GLuint)textureId);
	glUseProgram(hx_nvg_texture_program);
	glUniform1i(hx_nvg_texture_uniform_sampler, 0);
	glUniform1f(hx_nvg_texture_uniform_alpha, alpha);
	glBindVertexArray(hx_nvg_texture_vao);
	glBindBuffer(GL_ARRAY_BUFFER, hx_nvg_texture_vbo);
	glBufferData(GL_ARRAY_BUFFER, sizeof(vertices), vertices, GL_STREAM_DRAW);
	glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
	glBindVertexArray(0);
	glBindBuffer(GL_ARRAY_BUFFER, 0);
	glUseProgram(0);
	glBindTexture(GL_TEXTURE_2D, 0);
	glDepthMask(GL_TRUE);
	return true;
}

void hx_nvg_reset_texture_drawer()
{
	hx_nvg_reset_texture_drawer_internal();
}

void hx_nvg_delete_image(HxNanoVGContext ctx, int image)
{
	if (image >= 0)
	{
		nvgDeleteImage(hx_nvg_ctx(ctx), image);
	}
}

void hx_nvg_fill_image_paint(HxNanoVGContext ctx, int image, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha)
{
	nvgFillPaint(hx_nvg_ctx(ctx), hx_nvg_image_paint(image, w, h, a, b, c, d, tx, ty, alpha));
}

void hx_nvg_stroke_image_paint(HxNanoVGContext ctx, int image, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha)
{
	nvgStrokePaint(hx_nvg_ctx(ctx), hx_nvg_image_paint(image, w, h, a, b, c, d, tx, ty, alpha));
}

int hx_nvg_create_font(HxNanoVGContext ctx, ::String name, ::String path)
{
	return nvgCreateFont(hx_nvg_ctx(ctx), hx_nvg_string(name), hx_nvg_string(path));
}

void hx_nvg_font_face(HxNanoVGContext ctx, ::String name)
{
	nvgFontFace(hx_nvg_ctx(ctx), hx_nvg_string(name));
}

void hx_nvg_font_size(HxNanoVGContext ctx, float size)
{
	nvgFontSize(hx_nvg_ctx(ctx), size);
}

void hx_nvg_text_align(HxNanoVGContext ctx, int align)
{
	nvgTextAlign(hx_nvg_ctx(ctx), align);
}

float hx_nvg_text(HxNanoVGContext ctx, float x, float y, ::String text)
{
	return nvgText(hx_nvg_ctx(ctx), x, y, hx_nvg_string(text), 0);
}

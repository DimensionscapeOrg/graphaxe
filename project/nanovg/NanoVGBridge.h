#ifndef NANOVG_BRIDGE_H
#define NANOVG_BRIDGE_H

#include <hxcpp.h>
#include <Array.h>

typedef void* HxNanoVGContext;

HxNanoVGContext hx_nvg_create_gl3(int flags);
void hx_nvg_delete(HxNanoVGContext ctx);

void hx_nvg_begin_frame(HxNanoVGContext ctx, float width, float height, float pixelRatio);
void hx_nvg_end_frame(HxNanoVGContext ctx);

void hx_nvg_begin_path(HxNanoVGContext ctx);
void hx_nvg_move_to(HxNanoVGContext ctx, float x, float y);
void hx_nvg_line_to(HxNanoVGContext ctx, float x, float y);
void hx_nvg_bezier_to(HxNanoVGContext ctx, float c1x, float c1y, float c2x, float c2y, float x, float y);
void hx_nvg_quad_to(HxNanoVGContext ctx, float cx, float cy, float x, float y);
void hx_nvg_close_path(HxNanoVGContext ctx);
void hx_nvg_path_winding(HxNanoVGContext ctx, int dir);
void hx_nvg_rect(HxNanoVGContext ctx, float x, float y, float w, float h);
void hx_nvg_rounded_rect(HxNanoVGContext ctx, float x, float y, float w, float h, float r);
void hx_nvg_rounded_rect_varying(HxNanoVGContext ctx, float x, float y, float w, float h, float topLeft, float topRight, float bottomRight, float bottomLeft);
void hx_nvg_fill_linear_gradient(HxNanoVGContext ctx, float sx, float sy, float ex, float ey, int r0, int g0, int b0, int a0, int r1, int g1, int b1, int a1);
void hx_nvg_fill_radial_gradient(HxNanoVGContext ctx, float cx, float cy, float innerRadius, float outerRadius, int r0, int g0, int b0, int a0, int r1, int g1, int b1, int a1);
void hx_nvg_circle(HxNanoVGContext ctx, float cx, float cy, float r);
void hx_nvg_ellipse(HxNanoVGContext ctx, float cx, float cy, float rx, float ry);
void hx_nvg_draw_image_rect(HxNanoVGContext ctx, int image, float x, float y, float w, float h, float alpha);
void hx_nvg_replay_path(HxNanoVGContext ctx, ::Array< int > commands, ::Array< Float > values);

void hx_nvg_fill_rgba(HxNanoVGContext ctx, int r, int g, int b, int a);
void hx_nvg_stroke_rgba(HxNanoVGContext ctx, int r, int g, int b, int a);
void hx_nvg_stroke_width(HxNanoVGContext ctx, float value);
void hx_nvg_line_cap(HxNanoVGContext ctx, int cap);
void hx_nvg_line_join(HxNanoVGContext ctx, int join);
void hx_nvg_miter_limit(HxNanoVGContext ctx, float value);
void hx_nvg_fill(HxNanoVGContext ctx);
void hx_nvg_stroke(HxNanoVGContext ctx);

void hx_nvg_save(HxNanoVGContext ctx);
void hx_nvg_restore(HxNanoVGContext ctx);
void hx_nvg_reset_transform(HxNanoVGContext ctx);
void hx_nvg_transform(HxNanoVGContext ctx, float a, float b, float c, float d, float tx, float ty);
void hx_nvg_global_alpha(HxNanoVGContext ctx, float alpha);
int hx_nvg_create_image_rgba(HxNanoVGContext ctx, int w, int h, int imageFlags, ::Array<unsigned char> data);
int hx_nvg_create_image_from_handle(HxNanoVGContext ctx, int textureId, int w, int h, int imageFlags);
bool hx_nvg_draw_texture_rect(int textureId, float stageWidth, float stageHeight, float x, float y, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha);
void hx_nvg_reset_texture_drawer();
void hx_nvg_delete_image(HxNanoVGContext ctx, int image);
void hx_nvg_fill_image_paint(HxNanoVGContext ctx, int image, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha);
void hx_nvg_stroke_image_paint(HxNanoVGContext ctx, int image, float w, float h, float a, float b, float c, float d, float tx, float ty, float alpha);

int hx_nvg_create_font(HxNanoVGContext ctx, ::String name, ::String path);
void hx_nvg_font_face(HxNanoVGContext ctx, ::String name);
void hx_nvg_font_size(HxNanoVGContext ctx, float size);
void hx_nvg_text_align(HxNanoVGContext ctx, int align);
float hx_nvg_text(HxNanoVGContext ctx, float x, float y, ::String text);

#endif

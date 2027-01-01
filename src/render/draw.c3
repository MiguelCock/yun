module yun::render;

import std::collections::list;
import std::math::geometry;
import std::math::vector;

fn Rect render_clip_intersection(Rect a, Rect b)
{
	Rect? overlap = a.intersection(b);
	if (try result = overlap) return result;
	return { .x = 0.0f, .y = 0.0f, .width = 0.0f, .height = 0.0f };
}

fn void render_draw_list_init(RenderDrawList* list, Allocator allocator)
{
	*list = { };
	list.commands.init(allocator);
	list.text_glyphs.init(allocator);
	list.initialized = true;
}

fn void render_draw_list_destroy(RenderDrawList* list)
{
	if (list == null || !list.initialized) return;
	list.commands.free();
	list.text_glyphs.free();
	*list = { };
}

fn void render_draw_list_begin(RenderDrawList* list, RenderPipeline pipeline, RenderTexture texture)
{
	if (list == null || !list.initialized) return;
	list.commands.clear();
	list.text_glyphs.clear();
	list.pipeline = pipeline;
	list.texture = texture;
	list.clip_count = 0;
	list.recording = true;
}

fn void render_draw_list_end(RenderDrawList* list)
{
	if (list == null || !list.initialized) return;
	list.recording = false;
}

fn void render_draw_list_append(RenderDrawList* list, RenderDrawCommand command)
{
	if (list == null || !list.initialized || !list.recording) return;
	list.commands.push(command);
}

fn void render_draw_list_rect(RenderDrawList* list, Rect rect, RenderColor color)
{
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.RECT, .rect = rect, .color = color });
}

fn void render_draw_list_rounded_rect(RenderDrawList* list, Rect rect, float radius, RenderColor color)
{
	float r = radius > 0.0f ? radius : 0.0f;
	render_draw_list_append(
		list,
		{ .kind = RenderDrawCommandKind.ROUNDED_RECT, .rect = rect, .color = color, .radius = r }
	);
}

fn void render_draw_list_rect_lines(RenderDrawList* list, Rect rect, float thickness, RenderColor color)
{
	float t = thickness > 0.0f ? thickness : 0.0f;
	render_draw_list_append(
		list,
		{ .kind = RenderDrawCommandKind.RECT_LINES, .rect = rect, .color = color, .thickness = t }
	);
}

fn void render_draw_list_line(RenderDrawList* list, Vec2 start, Vec2 end, float thickness, RenderColor color)
{
	float t = thickness > 0.0f ? thickness : 0.0f;
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.LINE,
			.a = start,
			.b = end,
			.color = color,
			.thickness = t,
		}
	);
}

fn void render_draw_list_texture(RenderDrawList* list, RenderTexture texture, Rect rect, RenderColor tint)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.TEXTURE,
			.rect = rect,
			.color = tint,
			.texture = texture,
		}
	);
}

fn bool render_draw_list_push_clip(RenderDrawList* list, Rect clip)
{
	if (list == null || !list.initialized || !list.recording) return false;
	if (list.clip_count >= RENDER_MAX_CLIPS) return false;
	Rect effective = clip;
	if (list.clip_count > 0)
	{
		effective = render_clip_intersection(list.clips[list.clip_count - 1], effective);
	}
	list.clips[list.clip_count] = effective;
	list.clip_count++;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.CLIP_PUSH, .rect = effective });
	return true;
}

fn bool render_draw_list_pop_clip(RenderDrawList* list)
{
	if (list == null || !list.initialized || !list.recording || list.clip_count <= 0) return false;
	list.clip_count--;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.CLIP_POP });
	return true;
}

fn Rect render_draw_list_current_clip(RenderDrawList* list)
{
	if (list == null || list.clip_count <= 0)
	{
		return { .x = 0.0f, .y = 0.0f, .width = 1.0e9f, .height = 1.0e9f };
	}
	return list.clips[list.clip_count - 1];
}
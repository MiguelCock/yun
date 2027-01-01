module yun::render;

import std::collections::list;
import std::math::geometry;
import std::math::vector;

fn void render_draw_list_init(RenderDrawList* list, Allocator allocator)
{
	*list = { };
	list.commands.init(allocator);
	list.text_glyphs.init(allocator);
	list.quads.init(allocator);
	list.initialized = true;
}

fn void render_draw_list_destroy(RenderDrawList* list)
{
	if (list == null || !list.initialized) return;
	list.commands.free();
	list.text_glyphs.free();
	list.quads.free();
	*list = { };
}

fn void render_draw_list_begin(RenderDrawList* list, RenderPipeline pipeline, RenderTexture texture)
{
	if (list == null || !list.initialized) return;
	list.commands.clear();
	list.text_glyphs.clear();
	list.quads.clear();
	list.pipeline = pipeline;
	list.texture = texture;
	render_clip_stack_reset(&list.clip_stack);
	list.clip_diagnostics = { };
	render_transform_stack_reset(&list.transform_stack);
	list.transform_diagnostics = { };
	list.opacity = 1.0f;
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
	command.opacity = list.opacity;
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
		{
			.kind = RenderDrawCommandKind.ROUNDED_RECT,
			.rect = rect,
			.color = color,
			.radius = r,
			.segments = RENDER_DEFAULT_ROUNDED_SEGMENTS,
		}
	);
}

fn void render_draw_list_rect_lines(RenderDrawList* list, Rect rect, float thickness, RenderColor color)
{
	float t = thickness > 0.0f ? thickness : 0.0f;
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.RECT_LINES,
			.rect = rect,
			.color = color,
			.thickness = t,
			.segments = RENDER_DEFAULT_ROUNDED_SEGMENTS,
		}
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

fn void render_draw_list_material(
	RenderDrawList* list,
	RenderMaterial material,
	RenderTexture texture,
	RenderColor tint
)
{
	render_draw_list_append(
		list,
		{
			.kind = RenderDrawCommandKind.MATERIAL,
			.material = material,
			.texture = texture,
			.color = tint,
		}
	);
}

fn void render_draw_list_material_texture(
	RenderDrawList* list,
	RenderMaterial material,
	RenderTexture texture,
	RenderColor tint
)
{
	render_draw_list_material(list, material, texture, tint);
}

fn void render_draw_list_material_rect(RenderDrawList* list, RenderMaterial material, RenderColor tint)
{
	render_draw_list_material(list, material, 0, tint);
}

fn bool render_draw_list_push_clip(RenderDrawList* list, Rect clip)
{
	if (list == null || !list.initialized || !list.recording) return false;
	if (render_clip_stack_depth(&list.clip_stack) >= RENDER_MAX_CLIPS) return false;
	if (render_clip_stack_depth(&list.clip_stack) > 0) list.clip_diagnostics.intersections++;
	bool pushed = render_clip_stack_push(&list.clip_stack, clip);
	if (!pushed) return false;
	list.clip_diagnostics.pushes++;
	Rect effective = render_clip_stack_current(&list.clip_stack);
	if (render_clip_rect_is_empty(effective)) list.clip_diagnostics.empty_pushes++;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.CLIP_PUSH, .rect = effective });
	return true;
}

fn bool render_draw_list_pop_clip(RenderDrawList* list)
{
	if (list == null || !list.initialized || !list.recording || !render_clip_stack_pop(&list.clip_stack)) return false;
	list.clip_diagnostics.pops++;
	render_draw_list_append(list, { .kind = RenderDrawCommandKind.CLIP_POP });
	return true;
}

fn Rect render_draw_list_current_clip(RenderDrawList* list)
{
	if (list == null) return render_clip_unbounded();
	return render_clip_stack_current(&list.clip_stack);
}

fn void render_draw_list_clip_diagnostics(RenderDrawList* list, RenderClipDiagnostics* out)
{
	if (out == null) return;
	if (list == null)
	{
		*out = { };
		return;
	}
	render_clip_diagnostics_fill(&list.clip_stack, &list.clip_diagnostics, out);
}
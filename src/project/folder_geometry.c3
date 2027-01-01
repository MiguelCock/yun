module yun::project;

import raylib6::rl;
import std::math;
import yun::icons;
import yun::render;
import yun::skin;
import yun::style;
import yun::ui;

fn void draw_folder_kind_icon(skin::FolderStyle style, bool open, Rect box, RLColor color)
{
	if (style == skin::FolderStyle.TRAY)
	{
		float stroke = icons::icon_stroke(box.width);
		render::render_workspace_rect_lines(
			{ box.x + box.width * 0.10f, box.y + box.height * 0.24f, box.width * 0.80f, box.height * 0.58f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ box.x + box.width * 0.24f, box.y + box.height * 0.42f },
			{ box.x + box.width * 0.76f, box.y + box.height * 0.42f },
			stroke * 0.8f,
			color
		);
		render::render_workspace_line(
			{ box.x + box.width * 0.14f, box.y + box.height * 0.74f },
			{ box.x + box.width * 0.86f, box.y + box.height * 0.74f },
			stroke,
			color
		);
		return;
	}
	if (style == skin::FolderStyle.BOX)
	{
		float stroke = icons::icon_stroke(box.width);
		render::render_workspace_rect_lines(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.22f, box.width * 0.76f, box.height * 0.62f },
			stroke,
			color
		);
		render::render_workspace_line(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.40f },
			{ box.x + box.width * 0.88f, box.y + box.height * 0.40f },
			stroke,
			color
		);
		render::render_workspace_rect_lines(
			{ box.x + box.width * 0.34f, box.y + box.height * 0.48f, box.width * 0.32f, box.height * 0.16f },
			stroke * 0.75f,
			color
		);
		return;
	}
	render::render_workspace_legacy_begin();
	icons::draw_folder(open, box, color);
	render::render_workspace_legacy_end();
}

struct FolderHeaderLayout
{
	Rect icon;
	Rect label;
	Rect count;
	Rect action;
	bool icon_visible;
	bool label_visible;
	bool count_visible;
	bool action_visible;
}

fn String folder_count_text(int card_count)
{
	return string::format(tmem, "%d", (long)(card_count < 0 ? 0 : card_count));
}

fn FolderHeaderLayout folder_header_layout(
	Rect band,
	float icon_size,
	float pad,
	float gap,
	float action_width,
	float count_width
)
{
	FolderHeaderLayout layout = { };
	if (band.width <= 0.0f || band.height <= 0.0f) return layout;
	float pad_x       = math::min(math::max(pad, 0.0f), band.width * 0.2f);
	float inner_left  = band.x + pad_x;
	float inner_right = band.x + band.width - pad_x;
	float gap_x       = math::max(gap, 0.0f);
	float cursor      = inner_right;
	float action_w    = math::max(action_width, 0.0f);
	if (action_w > 0.0f && action_w <= inner_right - inner_left)
	{
		layout.action = {
			.x = inner_right - action_w,
			.y = band.y,
			.width = action_w,
			.height = band.height,
		};
		layout.action_visible = true;
		cursor = layout.action.x - gap_x;
	}
	float icon_w = math::max(icon_size, 0.0f);
	float icon_h = math::min(icon_w, band.height);
	if (icon_w > 0.0f && icon_h > 0.0f && inner_left + icon_w <= math::min(cursor, inner_right))
	{
		layout.icon = {
			.x = inner_left,
			.y = band.y + (band.height - icon_h) * 0.5f,
			.width = icon_w,
			.height = icon_h,
		};
		layout.icon_visible = true;
	}
	float label_x = layout.icon_visible ? layout.icon.x + layout.icon.width + gap_x : inner_left;
	label_x = math::min(label_x, inner_right);
	float count_w   = math::max(count_width, 0.0f);
	float min_label = math::max(gap_x, math::max(icon_size, 0.0f) * 0.75f);
	if (count_w > 0.0f && cursor - count_w - gap_x - min_label >= label_x)
	{
		layout.count = {
			.x = cursor - count_w,
			.y = band.y,
			.width = count_w,
			.height = band.height,
		};
		layout.count_visible = true;
		cursor = layout.count.x - gap_x;
	}
	cursor = math::max(cursor, label_x);
	layout.label = {
		.x = label_x,
		.y = band.y,
		.width = math::max(0.0f, cursor - label_x),
		.height = band.height,
	};
	layout.label_visible = layout.label.width > 0.0f;
	return layout;
}

fn void draw_folder_header(Rect band, String name, int card_count, bool collapsed, style::FolderLook look, float zoom)
{
	if (zoom < CLUSTER_TEXT_MIN_ZOOM || band.width <= 8.0f || band.height <= 1.0f) return;
	float text_size  = (float)ui::tpx(18);
	float count_size = (float)ui::tpx(13);
	float icon_size  = icons::icon_size(20);
	float pad        = (float)ui::px(10);
	float gap        = (float)ui::px(5);
	RLFont font      = ui::font();
	@pool()
	{
		String toggle            = collapsed ? "+" : "-";
		float toggle_w           = ui::measure_text(font, toggle, text_size);
		float action_w           = math::max((float)ui::px(18), toggle_w + (float)ui::px(4));
		String count             = folder_count_text(card_count);
		float count_w            = count.len > 0 ? ui::measure_text(font, count, count_size) : 0.0f;
		FolderHeaderLayout slots = folder_header_layout(band, icon_size, pad, gap, action_w, count_w);
		if (slots.icon_visible)
		{
			draw_folder_kind_icon(look.style, !collapsed, slots.icon, look.text);
		}
		if (slots.label_visible)
		{
			String shown = ui::elide_text(font, name, text_size, slots.label.width);
			if (shown.len > 0)
			{
				float text_y = band.y + (band.height - text_size) * 0.5f - ui::pxf(1.0f);
				ui::text_draw_ex(font, shown.zstr_tcopy(), { slots.label.x, text_y }, text_size, 0.0f, look.text);
			}
		}
		if (slots.action_visible)
		{
			float toggle_y = band.y + (band.height - text_size) * 0.5f - ui::pxf(1.0f);
			ui::text_draw_ex(
				font,
				toggle.zstr_tcopy(),
				{ slots.action.x + (slots.action.width - toggle_w) * 0.5f, toggle_y },
				text_size,
				0.0f,
				look.text
			);
		}
		if (slots.count_visible)
		{
			float count_y = band.y + (band.height - count_size) * 0.5f;
			ui::text_draw_ex(font, count.zstr_tcopy(), { slots.count.x, count_y }, count_size, 0.0f, look.text);
		}
	};
}

fn Rect folder_header_band(Rect bounds, Rect title, style::FolderLook look, float zoom, bool collapsed)
{
	(void)zoom;
	if (bounds.width <= 0.0f || title.height <= 0.0f) return {
		.x = bounds.x,
		.y = bounds.y,
		.width = 0.0f,
		.height = 0.0f
	};
	if (look.tab)
	{
		float available = bounds.width;
		float max_w     = collapsed ? ui::pxf(220.0f) : math::min(bounds.width * 0.56f, ui::pxf(280.0f));
		float tab_w     = math::min(bounds.width - ui::pxf(18.0f), math::max(max_w, ui::pxf(120.0f)));
		if (tab_w < ui::pxf(72.0f) || bounds.width < ui::pxf(140.0f)) tab_w = available;
		tab_w = math::clamp(tab_w, 0.0f, available);
		return {
			.x = bounds.x,
			.y = bounds.y,
			.width = tab_w,
			.height = title.height * 0.90f,
		};
	}
	if (look.lid)
	{
		return { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.86f };
	}
	if (look.rails)
	{
		return { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.96f };
	}
	return { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height };
}

struct FolderGeometry
{
	Rect body;
	Rect header;
	Rect well;
	Rect front;
	Rect plate;
	Rect handle;
	float radius;
	bool well_visible;
	bool front_visible;
	bool plate_visible;
	bool handle_visible;
}

fn FolderGeometry folder_geometry(Rect bounds, style::FolderLook look, float zoom, bool collapsed)
{
	FolderGeometry g = { };
	float title_h    = ui::pxf(CLUSTER_TITLE_HEIGHT);
	float width      = math::max(0.0f, bounds.width);
	float height     = math::max(0.0f, bounds.height);
	Rect title       = { .x = bounds.x, .y = bounds.y, .width = width, .height = title_h };
	float radius     = ui::style_radius(look.radius);
	g.radius = zoom > 0.0f ? radius / zoom : radius;
	g.header = folder_header_band(bounds, title, look, zoom, collapsed);
	float body_ratio = look.tab ? 0.42f : 0.25f;
	float body_top   = bounds.y + title_h * body_ratio;
	g.body = {
		.x = bounds.x,
		.y = body_top,
		.width = width,
		.height = math::max(0.0f, bounds.y + height - body_top),
	};
	if (collapsed)
	{
		g.well = g.body;
	}
	else if (look.style != skin::FolderStyle.CLASSIC)
	{
		float side     = ui::pxf(18.0f);
		float well_top = bounds.y + title_h + ui::pxf(4.0f);
		float well_h   = height - title_h - ui::pxf(38.0f);
		g.well = {
			.x = bounds.x + side,
			.y = well_top,
			.width = math::max(0.0f, width - side * 2.0f),
			.height = math::max(0.0f, well_h),
		};
		g.well_visible = g.well.width > 0.0f && g.well.height > 0.0f;
	}
	float bottom = bounds.y + height;
	if (look.style == skin::FolderStyle.EXPLORER || (look.tab && look.lip))
	{
		float margin_x = ui::pxf(6.0f);
		float top      = math::max(bounds.y, bottom - ui::pxf(32.0f));
		float lip_h    = math::min(ui::pxf(24.0f), math::max(0.0f, bottom - top));
		g.front = {
			.x = bounds.x + margin_x,
			.y = top,
			.width = math::max(0.0f, width - margin_x * 2.0f),
			.height = lip_h,
		};
		g.front_visible = g.front.width > 0.0f && g.front.height > 0.0f;
	}
	else if (look.rails)
	{
		float margin_x = ui::pxf(4.0f);
		float top      = math::max(bounds.y, bottom - ui::pxf(28.0f));
		float lip_h    = math::min(ui::pxf(22.0f), math::max(0.0f, bottom - top));
		g.front = {
			.x = bounds.x + margin_x,
			.y = top,
			.width = math::max(0.0f, width - margin_x * 2.0f),
			.height = lip_h,
		};
		g.front_visible = g.front.width > 0.0f && g.front.height > 0.0f;
		float handle_w = math::min(ui::pxf(60.0f), math::max(0.0f, g.front.width - ui::pxf(12.0f)));
		float handle_h = math::min(ui::pxf(6.0f), math::max(0.0f, g.front.height - ui::pxf(8.0f)));
		g.handle = {
			.x = g.front.x + (g.front.width - handle_w) * 0.5f,
			.y = g.front.y + ui::pxf(7.0f),
			.width = handle_w,
			.height = handle_h,
		};
		g.handle_visible = !look.terminal && handle_w > 0.0f && handle_h > 0.0f;
	}
	else if (look.lid)
	{
		float margin_x = ui::pxf(4.0f);
		float top      = math::max(bounds.y, bottom - ui::pxf(30.0f));
		float lip_h    = math::min(ui::pxf(24.0f), math::max(0.0f, bottom - top));
		g.front = {
			.x = bounds.x + margin_x,
			.y = top,
			.width = math::max(0.0f, width - margin_x * 2.0f),
			.height = lip_h,
		};
		g.front_visible = g.front.width > 0.0f && g.front.height > 0.0f;
		float plate_w = math::min(ui::pxf(84.0f), math::max(0.0f, g.front.width - ui::pxf(12.0f)));
		float plate_h = math::min(ui::pxf(14.0f), math::max(0.0f, g.front.height - ui::pxf(10.0f)));
		g.plate = {
			.x = g.front.x + (g.front.width - plate_w) * 0.5f,
			.y = g.front.y + ui::pxf(5.0f),
			.width = plate_w,
			.height = plate_h,
		};
		g.plate_visible = plate_w > 0.0f && plate_h > 0.0f;
	}
	return g;
}

const int FOLDER_OUTLINE_MAX_POINTS = 64;

struct FolderOutline
{
	Rect bounds;
	RLVector2[FOLDER_OUTLINE_MAX_POINTS] points;
	int count;
	bool polygon;
}

fn void folder_outline_add(FolderOutline* out, float x, float y)
{
	if (out.count >= FOLDER_OUTLINE_MAX_POINTS) return;
	out.points[out.count] = { x, y };
	out.count++;
}

fn void folder_outline_arc(FolderOutline* out, float cx, float cy, float radius, float start, float end)
{
	int steps = 5;
	for (int i = 0; i <= steps; i++)
	{
		float t = (float)i / (float)steps;
		float a = start + (end - start) * t;
		folder_outline_add(out, cx + math::cos(a) * radius, cy + math::sin(a) * radius);
	}
}

fn FolderOutline folder_outline(Rect bounds, style::FolderLook look, float zoom, bool collapsed)
{
	FolderOutline out = { .bounds = bounds };
	FolderGeometry g  = folder_geometry(bounds, look, zoom, collapsed);
	if (!look.tab || g.header.width <= 0.0f || g.header.width >= bounds.width - 0.5f || g.body.width <= 0.0f
		|| g.body.height <= 0.0f)
	{
		return out;
	}
	float x0        = bounds.x;
	float y0        = bounds.y;
	float x1        = bounds.x + math::max(0.0f, bounds.width);
	float y1        = bounds.y + math::max(0.0f, bounds.height);
	float tab_right = g.header.x + g.header.width;
	float body_top  = g.body.y;
	float tab_w     = tab_right - x0;
	if (tab_w <= 0.5f || body_top <= y0 || body_top >= y1 || x1 - tab_right <= 0.5f) return out;
	float body_h = y1 - body_top;
	float r_tab  = math::min(g.radius, math::min(tab_w * 0.5f, body_top - y0));
	float r_body = math::min(g.radius, math::min(bounds.width * 0.5f, body_h * 0.5f));
	float r_top  = math::min(r_body, x1 - tab_right);
	if (r_tab < 0.5f) r_tab = 0.0f;
	if (r_body < 0.5f) r_body = 0.0f;
	if (r_top < 0.5f) r_top = 0.0f;

	folder_outline_arc(&out, x0 + r_tab, y0 + r_tab, r_tab, math::PI, math::PI * 1.5f);
	folder_outline_arc(&out, tab_right - r_tab, y0 + r_tab, r_tab, math::PI * 1.5f, math::PI * 2.0f);
	folder_outline_add(&out, tab_right, body_top);
	folder_outline_arc(&out, x1 - r_top, body_top + r_top, r_top, math::PI * 1.5f, math::PI * 2.0f);
	folder_outline_arc(&out, x1 - r_body, y1 - r_body, r_body, 0.0f, math::PI * 0.5f);
	folder_outline_arc(&out, x0 + r_body, y1 - r_body, r_body, math::PI * 0.5f, math::PI);
	out.polygon = out.count >= 2;
	return out;
}

fn float folder_surface_clip_radius(Rect dest, style::FolderLook look, float zoom)
{
	return skin::surface_clip_radius(dest, ui::style_radius(look.radius), zoom);
}

fn float folder_surface_title_clip_radius(Rect dest, style::FolderLook look, float zoom)
{
	return skin::surface_clip_radius_for(dest, ui::style_radius(look.radius), zoom, 1);
}

struct FolderSurfaceLayers
{
	Rect body;
	Rect title;
	float body_radius;
	float title_radius;
}

fn FolderSurfaceLayers folder_surface_layers(FolderGeometry g, style::FolderLook look, float zoom)
{
	return {
		.body = g.body,
		.title = g.header,
		.body_radius = folder_surface_clip_radius(g.body, look, zoom),
		.title_radius = folder_surface_title_clip_radius(g.header, look, zoom),
	};
}

struct FolderShadowShape
{
	Rect body;
	Rect header;
	bool has_body;
	bool has_header;
}

fn FolderShadowShape folder_shadow_shape(FolderGeometry g, style::FolderLook look)
{
	(void)look;
	return {
		.body = g.body,
		.header = g.header,
		.has_body = g.body.width > 0.0f && g.body.height > 0.0f,
		.has_header = g.header.width > 0.0f && g.header.height > 0.0f,
	};
}

fn RLColor folder_inner_shadow_color(RLColor shadow)
{
	RLColor out = shadow;
	int alpha   = ((int)shadow[3]) & 0xFF;
	out[3] = (char)((alpha * 40) / 100);
	return out;
}
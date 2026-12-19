module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::findbar;
import yun::git;
import yun::icons;
import yun::lsp;
import yun::markdown;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

fn void draw_folder_kind_icon(skin::FolderStyle style, bool open, Rect box, RLColor color)
{
	if (style == skin::FolderStyle.TRAY)
	{
		float stroke = math::max(1.0f, box.width * 0.075f);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.10f, box.y + box.height * 0.24f, box.width * 0.80f, box.height * 0.58f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.24f, box.y + box.height * 0.42f },
			{ box.x + box.width * 0.76f, box.y + box.height * 0.42f },
			stroke * 0.8f,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.14f, box.y + box.height * 0.74f },
			{ box.x + box.width * 0.86f, box.y + box.height * 0.74f },
			stroke,
			color
		);
		return;
	}
	if (style == skin::FolderStyle.BOX)
	{
		float stroke = math::max(1.0f, box.width * 0.075f);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.22f, box.width * 0.76f, box.height * 0.62f },
			stroke,
			color
		);
		rl::draw_line_ex(
			{ box.x + box.width * 0.12f, box.y + box.height * 0.40f },
			{ box.x + box.width * 0.88f, box.y + box.height * 0.40f },
			stroke,
			color
		);
		rl::draw_rectangle_lines_ex(
			{ box.x + box.width * 0.34f, box.y + box.height * 0.48f, box.width * 0.32f, box.height * 0.16f },
			stroke * 0.75f,
			color
		);
		return;
	}
	icons::draw_folder(open, box, color);
}

fn void Project.draw_cluster(&self, int index, float zoom)
{
	self.draw_cluster_at(index, self.cluster_visual_bounds(index), zoom);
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
	if (cursor < label_x) cursor = label_x;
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
	float icon_size  = (float)ui::px(18);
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
				rl::draw_text_ex(font, shown.zstr_tcopy(), { slots.label.x, text_y }, text_size, 0.0f, look.text);
			}
		}
		if (slots.action_visible)
		{
			float toggle_y = band.y + (band.height - text_size) * 0.5f - ui::pxf(1.0f);
			rl::draw_text_ex(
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
			rl::draw_text_ex(font, count.zstr_tcopy(), { slots.count.x, count_y }, count_size, 0.0f, look.text);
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

fn float folder_surface_clip_radius(Rect dest, style::FolderLook look, float zoom)
{
	return skin::surface_clip_radius(dest, ui::style_radius(look.radius), zoom);
}

fn float folder_surface_title_clip_radius(Rect dest, style::FolderLook look, float zoom)
{
	return skin::surface_clip_radius_for(dest, ui::style_radius(look.radius), zoom, 1);
}

struct FolderShadowShape
{
	Rect body;
	Rect tab;
	bool has_body;
	bool has_tab;
}

fn FolderShadowShape folder_shadow_shape(Rect bounds, FolderGeometry g, style::FolderLook look)
{
	if (!look.tab)
	{
		return {
			.body = bounds,
			.has_body = bounds.width > 0.0f && bounds.height > 0.0f,
		};
	}
	return {
		.body = g.body,
		.tab = g.header,
		.has_body = g.body.width > 0.0f && g.body.height > 0.0f,
		.has_tab = g.header.width > 0.0f && g.header.height > 0.0f,
	};
}

fn void Project.draw_cluster_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster  = self.folders[index];
	style::FolderLook look = style::folder_look();
	float px               = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h          = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title             = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	FolderGeometry g       = folder_geometry(bounds, look, zoom, cluster.collapsed);
	float radius           = g.radius;
	bool image_selected    = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images            = skin::show_image(
		image_selected
	) && (skin::surface_ready(skin::SurfaceId.FOLDER) || skin::surface_ready(skin::SurfaceId.FOLDER_TITLE));
	bool show_images       = images && skin::show_image(image_selected);
	if (look.shadow.a != 0)
	{
		float off                = ui::pxf(6.0f) * px;
		float spread             = ui::pxf(3.0f) * px;
		FolderShadowShape shadow = folder_shadow_shape(bounds, g, look);
		if (shadow.has_body)
		{
			style::soft_shadow(shadow.body, radius, radius * zoom, off * 0.45f, off, spread, look.shadow);
		}
		if (shadow.has_tab)
		{
			float tab_radius = math::min(radius, math::min(shadow.tab.height, shadow.tab.width * 0.5f));
			style::soft_shadow(shadow.tab, tab_radius, tab_radius * zoom, off * 0.45f, off, spread, look.shadow);
		}
	}
	float border_w = (look.blueprint ? 1.25f : 1.0f) * px;
	if (look.tab)
	{
		ui::rounded_rect(g.body, radius, look.body);
		if (g.well_visible)
		{
			ui::rounded_rect(g.well, math::max(0.0f, radius * 0.75f), look.inset);
		}
		if (show_images)
		{
			skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, folder_surface_clip_radius(bounds, look, zoom));
		}
		if (look.border_enabled && g.body.width > 0.0f && g.body.height > 0.0f)
		{
			ui::rounded_rect_lines(g.body, radius, border_w, look.border);
		}
		style::FolderMotif motif = {
			.bounds = bounds,
			.body = g.body,
			.title = title,
			.header = g.header,
			.well = g.well,
			.radius = radius,
			.px = ui::pxf(1.0f),
			.zoom = zoom,
			.collapsed = cluster.collapsed,
			.front = false,
			.with_images = images,
			.look = look,
		};
		style::folder_motif(&motif);
		draw_folder_tab(g.header, radius, look.panel);
		if (show_images)
		{
			skin::draw_world_top(
				skin::SurfaceId.FOLDER_TITLE,
				g.header,
				zoom,
				folder_surface_title_clip_radius(g.header, look, zoom)
			);
		}
	}
	else
	{
		ui::rounded_rect(g.body, radius, look.body);
		if (look.rails)
		{
			if (g.well_visible)
			{
				ui::rounded_rect(g.well, math::max(0.0f, radius * 0.75f), look.inset);
			}
			float rail_w   = ui::pxf(10.0f);
			float rail_x   = ui::pxf(4.0f);
			float rail_top = bounds.y + g.header.height - ui::pxf(3.0f);
			float rail_bot = bounds.y + bounds.height - ui::pxf(4.0f);
			float rail_h   = math::max(0.0f, rail_bot - rail_top);
			if (rail_h > 0.0f && bounds.width >= rail_w * 2.0f + rail_x * 2.0f)
			{
				float rail_radius = math::min(radius, ui::pxf(3.0f));
				ui::rounded_rect(
					{ .x = bounds.x + rail_x, .y = rail_top, .width = rail_w, .height = rail_h },
					rail_radius,
					look.panel
				);
				ui::rounded_rect(
					{
						.x = bounds.x + bounds.width - rail_x - rail_w,
						.y = rail_top,
						.width = rail_w,
						.height = rail_h,
					},
					rail_radius,
					look.panel
				);
			}
		}
		else if (g.well_visible)
		{
			ui::rounded_rect(g.well, math::max(0.0f, radius * 0.75f), look.inset);
		}
		draw_folder_tab(g.header, radius, look.panel);
		if (show_images)
		{
			skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, folder_surface_clip_radius(bounds, look, zoom));
			skin::draw_world_top(
				skin::SurfaceId.FOLDER_TITLE,
				g.header,
				zoom,
				folder_surface_title_clip_radius(g.header, look, zoom)
			);
		}
		style::FolderMotif motif = {
			.bounds = bounds,
			.body = g.body,
			.title = title,
			.header = g.header,
			.well = g.well,
			.radius = radius,
			.px = ui::pxf(1.0f),
			.zoom = zoom,
			.collapsed = cluster.collapsed,
			.front = false,
			.with_images = images,
			.look = look,
		};
		style::folder_motif(&motif);
		if (look.border_enabled && bounds.width > 0.0f && bounds.height > 0.0f)
		{
			ui::rounded_rect_lines(bounds, radius, border_w, look.border);
		}
	}
	String name = rl::get_file_name((ZString)cluster.path.ptr).str_view();
	draw_folder_header(g.header, name, cluster.card_count, cluster.collapsed, look, zoom);
}

fn void draw_folder_tab(Rect header, float radius, RLColor fill)
{
	if (header.width <= 0.0f || header.height <= 0.0f) return;
	float tab_radius = math::min(radius, math::min(header.height, header.width * 0.5f));
	ui::rounded_top(header, tab_radius, fill);
}

fn void Project.draw_folder_front_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster  = self.folders[index];
	style::FolderLook look = style::folder_look();
	float px               = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h          = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title             = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	FolderGeometry g       = folder_geometry(bounds, look, zoom, cluster.collapsed);
	if (!g.front_visible) return;
	float radius  = g.radius;
	bool explorer = look.style == skin::FolderStyle.EXPLORER || (look.tab && look.lip);
	if (explorer)
	{
		float left      = g.front.x;
		float right     = g.front.x + g.front.width;
		float bottom    = g.front.y + g.front.height;
		float left_top  = g.front.y + math::min(ui::pxf(2.0f), g.front.height * 0.25f);
		float right_top = g.front.y + math::min(ui::pxf(10.0f), g.front.height * 0.5f);
		rl::draw_triangle({ left, left_top }, { right, right_top }, { right, bottom }, look.front);
		rl::draw_triangle({ left, left_top }, { right, bottom }, { left, bottom }, look.front);
	}
	else if (look.rails)
	{
		float front_radius = math::min(radius, ui::pxf(4.0f));
		ui::rounded_rect(g.front, front_radius, look.front);
	}
	else if (look.lid)
	{
		float front_radius = math::min(radius, ui::pxf(3.0f));
		ui::rounded_rect(g.front, front_radius, look.front);
	}
	style::FolderMotif motif = {
		.bounds = bounds,
		.body = g.body,
		.title = title,
		.header = g.header,
		.well = g.well,
		.radius = radius,
		.px = ui::pxf(1.0f),
		.zoom = zoom,
		.collapsed = cluster.collapsed,
		.front = true,
		.with_images = false,
		.look = look,
	};
	style::folder_motif(&motif);
	if (explorer)
	{
		if (look.highlight.a != 0 && g.front.width > 0.0f)
		{
			float left      = g.front.x;
			float right     = g.front.x + g.front.width;
			float left_top  = g.front.y + math::min(ui::pxf(2.0f), g.front.height * 0.25f);
			float right_top = g.front.y + math::min(ui::pxf(10.0f), g.front.height * 0.5f);
			rl::draw_line_ex(
				{ left, left_top },
				{ right, right_top },
				1.0f * px,
				theme::with_alpha(look.highlight, 90)
			);
		}
	}
	else if (look.rails)
	{
		float front_radius = math::min(radius, ui::pxf(4.0f));
		if (g.handle_visible)
		{
			ui::rounded_rect(g.handle, math::min(front_radius, ui::pxf(3.0f)), theme::with_alpha(look.border, 140));
		}
	}
	else if (look.lid)
	{
		float front_radius = math::min(radius, ui::pxf(3.0f));
		if (g.plate_visible)
		{
			ui::rounded_rect(g.plate, math::min(front_radius, ui::pxf(2.0f)), look.label);
		}
	}
}

fn bool folder_draw_visible(Rect bounds, Rect visible, bool selected_or_current)
{
	return selected_or_current || rect_intersects(bounds, visible);
}

fn void Project.draw_folders(&self, RLCamera2D camera)
{
	Rect visible = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	@pool()
	{
		List{int} order;
		order.init(tmem);
		self.visible_folders_in_draw_order(&order);
		for (sz i = 0; i < order.len(); i++)
		{
			int folder      = order[i];
			Rect bounds     = self.cluster_visual_bounds(folder);
			bool ring_owner = folder == self.selected_cluster || folder == self.current_folder;
			if (!folder_draw_visible(bounds, visible, ring_owner)) continue;
			self.draw_cluster_at(folder, bounds, camera.zoom);
		}
	};
}

fn void Project.draw_folder_fronts(&self, RLCamera2D camera)
{
	Rect visible           = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	style::FolderLook look = style::folder_look();
	float px               = camera.zoom > 0.0f ? 1.0f / camera.zoom : 1.0f;
	float display_radius   = ui::style_radius(look.radius);
	float radius           = camera.zoom > 0.0f ? display_radius / camera.zoom : display_radius;
	@pool()
	{
		List{int} order;
		order.init(tmem);
		self.visible_folders_in_draw_order(&order);
		for (sz i = 0; i < order.len(); i++)
		{
			int folder      = order[i];
			Rect bounds     = self.cluster_visual_bounds(folder);
			bool ring_owner = folder == self.selected_cluster || folder == self.current_folder;
			if (!folder_draw_visible(bounds, visible, ring_owner)) continue;
			self.draw_folder_front_at(folder, bounds, camera.zoom);
		}
	};
	int selected = self.selected_cluster;
	int current  = self.current_folder;
	if (current >= 0 && current < (int)self.folders.len() && current != selected && self.cluster_visible(current))
	{
		Rect bounds = self.cluster_visual_bounds(current);
		ui::rounded_rect_lines(bounds, radius, 1.0f * px, theme::with_alpha(look.accent, 120));
	}
	if (selected >= 0 && selected < (int)self.folders.len() && self.cluster_visible(selected))
	{
		Rect bounds = self.cluster_visual_bounds(selected);
		ui::selection_ring(bounds, radius, camera.zoom);
	}
}

fn void Project.draw_snap_guides(&self, RLCamera2D camera)
{
	if (!canvas::settings().snap_to_grid || alt_down()) return;
	if (!self.drag_card && !self.drag_cluster && !self.resizing && !self.grabbing) return;
	Rect r;
	if (self.resizing)
	{
		if (self.resize_card < 0 || self.resize_card >= (int)self.cards.len()) return;
		r = self.cards[self.resize_card].rect;
	}
	else if (self.drag_card)
	{
		if (self.drag_index < 0 || self.drag_index >= (int)self.cards.len()) return;
		r = self.cards[self.drag_index].rect;
	}
	else if (self.drag_cluster)
	{
		if (self.drag_cluster_index < 0 || self.drag_cluster_index >= (int)self.folders.len()) return;
		r = self.cluster_visual_bounds(self.drag_cluster_index);
	}
	else
	{
		r = self.selected_item_rect();
		if (r.width <= 0.0f) return;
	}
	Rect view       = visible_world_rect(camera);
	float thickness = card::screen_thickness(1.0f, camera.zoom);
	RLColor base    = theme::current().card_focus;
	RLColor guide   = { base[0], base[1], base[2], 150 };
	rl::draw_line_ex({ r.x, view.y }, { r.x, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ r.x + r.width, view.y }, { r.x + r.width, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y }, { view.x + view.width, r.y }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y + r.height }, { view.x + view.width, r.y + r.height }, thickness, guide);
}

enum CardLodMode : int
{
	DETAIL,
	TITLE,
	SIMPLE,
}

fn CardLodMode card_lod_mode(bool focused, bool selected, bool hovered, float on_screen_width)
{
	if (!focused && on_screen_width < CARD_LOD_MIN_PX) return CardLodMode.SIMPLE;
	if (!focused && on_screen_width < CARD_DETAIL_MIN_PX && !selected && !hovered) return CardLodMode.TITLE;
	return CardLodMode.DETAIL;
}

fn CardLodMode Project.card_lod_at(&self, int index, float zoom)
{
	if (index < 0 || index >= (int)self.cards.len()) return CardLodMode.DETAIL;
	bool stack        = self.card_layout != CardLayout.GRID;
	bool focus_live   = self.editing || self.focus_card >= 0;
	bool is_focused   = index == self.focused && (!stack || focus_live);
	bool is_selected  = self.is_card_selected(index);
	bool is_hovered   = index == self.hover_card;
	float on_screen_w = self.cards[index].rect.width * zoom;
	return card_lod_mode(is_focused, is_selected, is_hovered, on_screen_w);
}

fn void Project.draw_cards(
	&self,
	RLCamera2D camera,
	RLFont font,
	RLFont editor_font,
	EditorMetrics metrics,
	findbar::FindBar* find_bar,
	int only_card,
	bool editing,
	git::GitStatus* git_status
)
{
	double elapsed        = rl::get_time() - self.last_input_time;
	bool caret_on         = ui::caret_visible(elapsed, editor::settings().caret_blink_ms);
	Rect visible          = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	RLVector2 mouse_world = canvas::screen_to_world_camera(camera, rl::get_mouse_position());
	style::begin_card_theme();
	defer style::end_card_theme();

	@pool()
	{
		List{int} draw_list;
		draw_list.init(tmem);
		if (only_card >= 0)
		{
			draw_list.push(only_card);
		}
		else
		{
			self.visible_cards(visible, &draw_list);
			int[3] preserved = { self.selected, self.focused, self.hover_card };
			for (int p = 0; p < 3; p++)
			{
				int index = preserved[p];
				if (index < 0 || index >= (int)self.cards.len()) continue;
				bool exists = false;
				for (sz d = 0; d < draw_list.len(); d++)
				{
					if (draw_list[d] == index)
					{
						exists = true;
						break;
					}
				}
				if (!exists) draw_list.push(index);
			}
		}
		List{int} ordered;
		ordered.init(tmem);
		sz draw_count =  draw_list.len();
		int jump_card = -1;
		if (self.jump_path.len > 0)
		{
			if (rl::get_time() < self.jump_until)
			{
				jump_card = self.find_card(self.jump_path);
			}
			else
			{
				self.clear_jump();
			}
		}
		if (only_card < 0)
		{
			bool stack      = self.card_layout != CardLayout.GRID;
			bool focus_live = editing || self.focus_card >= 0;
			List{int} raised;
			raised.init(tmem);
			if (self.grabbing)
			{
				for (sz g = 0; g < self.cards.len(); g++)
				{
					if (self.is_card_selected((int)g)) raised.push((int)g);
				}
			}
			else if (!stack)
			{
				raised.push(self.selected);
			}
			if (focus_live) raised.push(self.focused);
			if (self.drag_card)
			{
				if (self.drag_group.len() > 0)
				{
					for (sz d = 0; d < self.drag_group.len(); d++) raised.push(self.drag_group[d].index);
				}
				else
				{
					raised.push(self.drag_index);
				}
			}
			if (self.resizing) raised.push(self.resize_card);
			if (jump_card >= 0) raised.push(jump_card);
			for (sz c = 0; c < draw_list.len(); c++)
			{
				int index = draw_list[c];
				bool skip = false;
				for (sz r = 0; r < raised.len(); r++)
				{
					if (raised[r] == index)
					{
						skip = true;
						break;
					}
				}
				if (!skip) ordered.push(index);
			}
			for (sz r = 0; r < raised.len(); r++)
			{
				int index = raised[r];
				if (index < 0 || index >= (int)self.cards.len()) continue;
				bool duplicate = false;
				for (sz p = 0; p < r; p++)
				{
					if (raised[p] == index)
					{
						duplicate = true;
						break;
					}
				}
				if (!duplicate) ordered.push(index);
			}
			draw_count = ordered.len();
		}
		List{int}* order = only_card < 0 ? &ordered : &draw_list;
		for (sz c = 0; c < draw_count; c++)
		{
			sz i = (sz)(*order)[c];
			if (only_card < 0 && !self.card_visible((int)i)) continue;
			FileCard* card      = &self.cards[i];
			bool stack          = self.card_layout != CardLayout.GRID;
			bool focus_live     = editing || self.focus_card >= 0;
			bool is_focused     = (int)i == self.focused && (!stack || focus_live);
			bool is_editing     = is_focused && editing;
			bool is_selected    = self.is_card_selected((int)i);
			bool is_hovered     = (int)i == self.hover_card;
			bool image_selected = is_focused || is_selected || only_card >= 0;
			bool preserve       = is_focused || is_selected || is_hovered || only_card >= 0;
			if (is_focused) editor::ensure_buffer(card, self.allocator);
			if (!preserve && !rect_intersects(card.rect, visible)) continue;
			float on_screen_w = card.rect.width * camera.zoom;
			if (!is_focused && !is_selected && !is_hovered && on_screen_w < CARD_MIN_DRAW_PX) continue;
			CardLodMode lod = card_lod_mode(is_focused, is_selected, is_hovered, on_screen_w);
			bool simple_lod = lod == CardLodMode.SIMPLE;
			bool title_lod  = lod == CardLodMode.TITLE;
			if (simple_lod)
			{
				card.draw_lod(camera.zoom, image_selected);
			}
			else if (title_lod)
			{
				card.draw_lod_title(font, camera.zoom, image_selected, git_status);
			}
			else
			{
				card.draw(is_focused, image_selected, camera, mouse_world, self.focus_card >= 0, git_status);
			}
			if (simple_lod || title_lod)
			{
				if (card.open)
				{
					card::draw_editor_surface(
						editor::inner_rect(card.rect, metrics),
						camera.zoom,
						card.open,
						image_selected
					);
				}
				continue;
			}
			if (!card.open) continue;

			if (card.preview && markdown::is_markdown_path((String)card.path))
			{
				editor::ensure_buffer(card, self.allocator);
				Rect area = editor::inner_rect(card.rect, metrics);
				card::draw_editor_surface(area, camera.zoom, card.open, image_selected);
				float max = 0.0f;
				if (card.buffer && card.view)
				{
					max = markdown::view_draw(
						card.view,
						card.buffer,
						area,
						card.preview_scroll,
						camera,
						editor_font,
						metrics.font_size,
						metrics.char_width,
						metrics.line_height,
						card.highlight
					);
					if (card.preview_scroll > max) card.preview_scroll = max;
					editor::draw_scrollbar(
						area,
						area.height + max,
						card.preview_scroll,
						camera,
						theme::current().editor_scrollbar
					);
				}
				if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
				continue;
			}

			if (!card.buffer)
			{
				Rect area = editor::inner_rect(card.rect, metrics);
				card::draw_editor_surface(area, camera.zoom, card.open, image_selected);
				editor::draw_placeholder(area, metrics, camera, ui::style_editor_placeholder());
				continue;
			}

			usz line_count = card.buffer.line_count();
			card::draw_editor_surface(editor::inner_rect(card.rect, metrics), camera.zoom, card.open, image_selected);
			Rect gutter = editor::gutter_rect(card.rect, metrics, line_count);
			Rect text   = editor::text_rect(card.rect, metrics, line_count);

			if (is_editing) editor::draw_current_line(
				card.buffer,
				text,
				card.scroll,
				metrics,
				camera,
				card.cursor,
				ui::style_editor_current_line()
			);
			lsp::InlayHint[] inlay_hints = lsp::lsp_inlay_hints_for((String)card.path);
			if (is_editing && editor::has_selection(card.selection_anchor, card.cursor))
			{
				usz sel_start = 0;
				usz sel_end   = 0;
				editor::selection_range(card.selection_anchor, card.cursor, &sel_start, &sel_end);
				editor::draw_selection(
					card.buffer,
					text,
					card.scroll,
					card.scroll_x,
					metrics,
					camera,
					sel_start,
					sel_end,
					inlay_hints,
					ui::style_editor_selection()
				);
			}
			if (is_editing && find_bar) find_bar.draw_matches(
				card.rect,
				card.buffer,
				card.scroll,
				card.scroll_x,
				metrics,
				camera,
				inlay_hints
			);
			editor::draw_gutter(
				card.buffer,
				gutter,
				card.scroll,
				metrics,
				camera,
				editor_font,
				metrics.font_size,
				ui::style_editor_gutter_text()
			);
			editor::draw_gutter_separator(gutter, camera, theme::with_alpha(ui::style_editor_gutter_text(), 80));
			if (self.jump_path.len > 0 && self.jump_path.compare_to((String)card.path) == 0)
			{
				double now = rl::get_time();
				if (now < self.jump_until)
				{
					float fade = jump_fade_for(now, self.jump_until, self.jump_highlight_seconds, ui::reduced_motion());
					RLColor base = theme::current().card_focus;
					RLColor color = { base[0], base[1], base[2], (char)(fade * (float)JUMP_HIGHLIGHT_ALPHA) };
					editor::draw_line_highlight(text, self.jump_line, card.scroll, metrics, camera, color);
				}
			}
			editor::draw_text_highlighted(
				card.highlight,
				card.buffer,
				text,
				card.scroll,
				card.scroll_x,
				metrics,
				camera,
				editor_font,
				metrics.font_size,
				inlay_hints,
				ui::style_editor_text()
			);
			if (is_focused)
			{
				lsp::LspDiagnostic[] diags = lsp::lsp_diagnostics_for((String)card.path);
				if (diags.len > 0)
				{
					editor::draw_diagnostics(
						card.buffer,
						text,
						card.scroll,
						card.scroll_x,
						metrics,
						camera,
						inlay_hints,
						diags
					);
				}
			}
			if (is_editing && caret_on)
			{
				editor::draw_caret(
					card.buffer,
					text,
					card.scroll,
					card.scroll_x,
					metrics,
					camera,
					card.cursor,
					inlay_hints,
					ui::style_editor_caret()
				);
			}
			float content_height = (float)line_count * metrics.line_height + metrics.padding_y * 2.0f;
			editor::draw_scrollbar(text, content_height, card.scroll, camera, ui::style_editor_scrollbar());
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, camera);
			if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
		}
		for (sz c = 0; c < draw_count; c++)
		{
			sz i = (sz)(*order)[c];
			if (i >= self.cards.len()) continue;
			if (only_card < 0 && !self.card_visible((int)i)) continue;
			bool stack       = self.card_layout != CardLayout.GRID;
			bool focus_live  = editing || self.focus_card >= 0;
			bool is_focused  = (int)i == self.focused && (!stack || focus_live);
			bool is_selected = self.is_card_selected((int)i);
			bool is_hovered  = (int)i == self.hover_card;
			if (!is_focused && !is_selected && !is_hovered) continue;
			Rect ring_rect = self.cards[i].effective_rect();
			float radius   = camera.zoom > 0.0f ? ui::style_card_radius() / camera.zoom : ui::style_card_radius();
			if (is_focused || is_selected)
			{
				ui::selection_ring(ring_rect, radius, camera.zoom);
			}
			else
			{
				RLColor base  = theme::current().card_focus;
				RLColor hover = { base[0], base[1], base[2], (char)140 };
				ui::rounded_rect_lines(ring_rect, radius, card::screen_thickness(1.0f, camera.zoom), hover);
			}
		}
	};
	self.draw_snap_guides(camera);
}

fn void Project.draw_marquee(&self, RLCamera2D camera)
{
	if (!self.marquee_active || !self.marquee_dragging) return;
	Rect box = self.marquee_rect();
	if (box.width <= 0.0f && box.height <= 0.0f) return;
	float radius     = camera.zoom > 0.0f ? ui::style_card_radius() / camera.zoom : ui::style_card_radius();
	float max_radius = math::min(box.width, box.height) * 0.5f;
	if (radius > max_radius) radius = max_radius;
	ui::rounded_rect(box, radius, theme::with_alpha(theme::current().selection, 90));
	float thickness = card::screen_thickness(1.5f, camera.zoom);
	ui::rounded_rect_lines(box, radius, thickness, theme::current().focus_ring);
}
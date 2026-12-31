module yun::project;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

fn style::FolderLook folder_look_for_color(card::ColorTag color)
{
	style::FolderLook look = style::folder_look();
	if (color == card::ColorTag.NONE) return look;
	RLColor accent = card::color_tag_color(color);
	look.body = theme::mix(look.body, accent, 0.20f);
	look.panel = theme::mix(look.panel, accent, 0.30f);
	look.front = theme::mix(look.front, accent, 0.25f);
	look.border = theme::ensure_contrast(theme::mix(look.border, accent, 0.82f), look.body, 1.8f);
	look.accent = theme::ensure_contrast(accent, look.body, 2.4f);
	look.highlight = theme::with_alpha(accent, 190);
	look.text = theme::ensure_contrast(look.text, look.body, 4.5f);
	look.label = theme::mix(look.label, accent, 0.33f);
	look.label_text = theme::ensure_contrast(look.label_text, look.label, 4.5f);
	return look;
}

fn void Project.draw_cluster(&self, int index, float zoom)
{
	self.draw_cluster_at(index, self.cluster_visual_bounds(index), zoom);
}

fn void Project.draw_cluster_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster       = self.folders[index];
	style::FolderLook look      = folder_look_for_color(cluster.color);
	float px                    = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h               = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title                  = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	FolderGeometry g            = folder_geometry(bounds, look, zoom, cluster.collapsed);
	FolderSurfaceLayers surface = folder_surface_layers(g, look, zoom);
	FolderShadowShape shadow    = folder_shadow_shape(g, look);
	RLColor inner_shadow        = folder_inner_shadow_color(look.shadow);
	float inner_fade            = ui::pxf(9.0f);
	float radius                = g.radius;
	bool image_selected         = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images                 = skin::show_image(
		image_selected
	) && (skin::surface_ready(skin::SurfaceId.FOLDER) || skin::surface_ready(skin::SurfaceId.FOLDER_TITLE));
	bool show_images            = images && skin::show_image(image_selected);
	float border_w              = (look.blueprint ? 1.25f : 1.0f) * px;
	if (look.tab)
	{
		ui::rounded_rect(g.body, radius, look.body);
		if (g.well_visible)
		{
			ui::rounded_rect(g.well, math::max(0.0f, radius * 0.75f), look.inset);
		}
		if (show_images)
		{
			skin::draw_world(skin::SurfaceId.FOLDER, surface.body, zoom, surface.body_radius);
		}
		if (shadow.has_body)
		{
			skin::draw_world_inner_shadow(surface.body, zoom, surface.body_radius, 0, inner_shadow, inner_fade);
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
		draw_folder_tab(surface.title, radius, look.panel);
		if (show_images)
		{
			skin::draw_world_top(skin::SurfaceId.FOLDER_TITLE, surface.title, zoom, surface.title_radius);
		}
		if (shadow.has_header)
		{
			skin::draw_world_inner_shadow(surface.title, zoom, surface.title_radius, 1, inner_shadow, inner_fade);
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
		if (show_images)
		{
			skin::draw_world(skin::SurfaceId.FOLDER, surface.body, zoom, surface.body_radius);
		}
		if (shadow.has_body)
		{
			skin::draw_world_inner_shadow(surface.body, zoom, surface.body_radius, 0, inner_shadow, inner_fade);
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
		draw_folder_tab(surface.title, radius, look.panel);
		if (show_images)
		{
			skin::draw_world_top(skin::SurfaceId.FOLDER_TITLE, surface.title, zoom, surface.title_radius);
		}
		if (shadow.has_header)
		{
			skin::draw_world_inner_shadow(surface.title, zoom, surface.title_radius, 1, inner_shadow, inner_fade);
		}
		if (look.border_enabled && bounds.width > 0.0f && bounds.height > 0.0f)
		{
			ui::rounded_rect_lines(bounds, radius, border_w, look.border);
		}
	}
	String name = rl::get_file_name((ZString)cluster.path.ptr).str_view();
	if (cluster.card_count == 0 && !cluster.collapsed && zoom >= CLUSTER_TEXT_MIN_ZOOM && g.body.width > ui::pxf(
		40.0f
	) && g.body.height > ui::pxf(18.0f))
	{
		float size  = (float)ui::tpx(13);
		String hint = ui::elide_text(ui::font(), "Empty - drop files here", size, g.body.width - ui::pxf(16.0f));
		if (hint.len > 0)
		{
			float w = ui::measure_text(ui::font(), hint, size);
			ui::text_draw(
				ui::font(),
				hint,
				g.body.x + (g.body.width - w) * 0.5f,
				g.body.y + (g.body.height - size) * 0.5f,
				size,
				theme::with_alpha(look.text, 150)
			);
		}
	}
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
	style::FolderLook look = folder_look_for_color(cluster.color);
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

fn void Project.draw_collapsed_folder_ghosts(&self, int index, Rect visible, float zoom)
{
	if (index < 0 || index >= (int)self.folders.len() || !self.folders[index].collapsed) return;
	FolderCluster cluster = self.folders[index];
	Rect full             = self.cluster_bounds(index);
	if (!rect_intersects(full, visible)) return;
	style::FolderLook look = folder_look_for_color(cluster.color);
	RLColor outline        = theme::with_alpha(look.accent, 70);
	RLColor fill           = theme::with_alpha(look.body, 24);
	float z                = zoom > 0.0f ? zoom : 1.0f;
	float radius           = ui::style_card_radius() / z;
	float thickness        = math::max(1.0f / z, card::screen_thickness(1.0f, z));
	String root            = (String)cluster.path;
	int drawn              = 0;
	for (sz i = 0; i < self.cards.len() && drawn < 64; i++)
	{
		FileCard card = self.cards[i];
		Rect r        = card.effective_rect();
		if (!rect_intersects(r, visible)) continue;
		if (!path_is_inside(root, (String)card.path)) continue;
		ui::rounded_rect(r, radius, fill);
		ui::rounded_rect_lines(r, radius, thickness, outline);
		float title_h = math::min(ui::pxf(card::CARD_TITLE_HEIGHT), r.height);
		if (title_h > 1.0f)
		{
			rl::draw_rectangle_rec(
				{
					.x = r.x + thickness,
					.y = r.y + title_h,
					.width = math::max(0.0f, r.width - thickness * 2.0f),
					.height = thickness,
				},
				outline
			);
		}
		drawn++;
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
			if (self.folders[folder].collapsed) self.draw_collapsed_folder_ghosts(folder, visible, camera.zoom);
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
		Rect bounds                = self.cluster_visual_bounds(current);
		bool collapsed             = self.folders[current].collapsed;
		FolderSelectionParts parts = folder_selection_parts(bounds, look, camera.zoom, collapsed);
		RLColor ring               = theme::with_alpha(look.accent, 120);
		ui::rounded_rect_lines(parts.body, radius, 1.0f * px, ring);
		if (parts.split) ui::rounded_rect_lines(parts.header, radius, 1.0f * px, ring);
	}
	if (selected >= 0 && selected < (int)self.folders.len() && self.cluster_visible(selected))
	{
		Rect bounds                = self.cluster_visual_bounds(selected);
		bool collapsed             = self.folders[selected].collapsed;
		FolderSelectionParts parts = folder_selection_parts(bounds, look, camera.zoom, collapsed);
		ui::selection_ring(parts.body, radius, camera.zoom);
		if (parts.split) ui::selection_ring(parts.header, radius, camera.zoom);
	}
}
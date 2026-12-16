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

fn void draw_folder_header(Rect band, String name, int card_count, bool collapsed, style::FolderLook look, float zoom)
{
	if (zoom < CLUSTER_TEXT_MIN_ZOOM || band.width <= 8.0f) return;
	float text_size  = (float)ui::tpx(18);
	float count_size = (float)ui::tpx(13);
	float icon_size  = (float)ui::px(18);
	float pad        = (float)ui::px(10);
	float gap        = (float)ui::px(5);
	float action_w = math::max(
		(float)ui::px(18),
		ui::measure_text(ui::font(), collapsed ? "+" : "-", text_size) + (float)ui::px(4)
	);
	float right     = band.x + band.width - pad;
	Rect action     = { .x = right - action_w, .y = band.y, .width = action_w, .height = band.height };
	float cursor    = action.x - gap;
	Rect count_rect = { 0, 0, 0, 0 };
	String count    = !collapsed ? string::format(tmem, "%d", (long)card_count) : "";
	float count_w   = count.len > 0 ? ui::measure_text(ui::font(), count, count_size) : 0.0f;
	if (count_w > 0.0f && cursor - count_w - gap > band.x + pad + icon_size + gap)
	{
		count_rect = { .x = cursor - count_w, .y = band.y, .width = count_w, .height = band.height };
		cursor = count_rect.x - gap;
	}
	float icon_x  = band.x + pad;
	float label_x = icon_x + icon_size + gap;
	float label_w = math::max(0.0f, cursor - label_x);
	float icon_y  = band.y + (band.height - icon_size) * 0.5f;
	draw_folder_kind_icon(
		look.style,
		!collapsed,
		{ .x = icon_x, .y = icon_y, .width = icon_size, .height = icon_size },
		look.text
	);
	@pool()
	{
		String shown = ui::elide_text(ui::font(), name, text_size, label_w);
		if (shown.len > 0)
		{
			float text_y = band.y + (band.height - text_size) * 0.5f - (float)ui::px(1);
			rl::draw_text_ex(ui::font(), shown.zstr_tcopy(), { label_x, text_y }, text_size, 0.0f, look.text);
		}
		String toggle  = collapsed ? "+" : "-";
		float toggle_w = ui::measure_text(ui::font(), toggle, text_size);
		float toggle_y = band.y + (band.height - text_size) * 0.5f - (float)ui::px(1);
		rl::draw_text_ex(
			ui::font(),
			toggle.zstr_tcopy(),
			{ action.x + (action.width - toggle_w) * 0.5f, toggle_y },
			text_size,
			0.0f,
			look.text
		);
		if (count_rect.width > 0.0f)
		{
			float count_y = band.y + (band.height - count_size) * 0.5f;
			rl::draw_text_ex(ui::font(), count.zstr_tcopy(), { count_rect.x, count_y }, count_size, 0.0f, look.text);
		}
	};
}

fn Rect folder_header_band(Rect bounds, Rect title, style::FolderLook look, float zoom, bool collapsed)
{
	float px = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	if (look.tab)
	{
		float max_w = collapsed ? (float)ui::px(220) : math::min(bounds.width * 0.56f, (float)ui::px(280));
		float tab_w = math::min(bounds.width - (float)ui::px(18), math::max(max_w, (float)ui::px(120)));
		if (tab_w < (float)ui::px(
			72
		) || bounds.width < (float)ui::px(140)) tab_w = math::max(0.0f, bounds.width - 2.0f * px);
		return { .x = bounds.x + 2.0f * px, .y = bounds.y, .width = tab_w, .height = title.height * 0.90f };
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

fn void Project.draw_cluster_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster  = self.folders[index];
	style::FolderLook look = style::folder_look();
	float px               = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h          = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title             = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	float radius           = zoom > 0.0f ? look.radius / zoom : look.radius;
	bool image_selected    = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images            = skin::show_image(
		image_selected
	) && (skin::has_image(skin::SurfaceId.FOLDER) || skin::has_image(skin::SurfaceId.FOLDER_TITLE));
	if (look.shadow.a != 0)
	{
		float off = (float)ui::px(5) * px;
		ui::rounded_rect(
			{ .x = bounds.x + off, .y = bounds.y + off, .width = bounds.width, .height = bounds.height },
			radius,
			look.shadow
		);
	}
	float border_w = look.blueprint ? 1.25f * px : 1.0f * px;
	if (cluster.collapsed)
	{
		Rect body = bounds;
		body.y = bounds.y + title.height * 0.42f;
		body.height = bounds.height - title.height * 0.42f;
		ui::rounded_rect(body, radius, look.body);
		Rect header = folder_header_band(bounds, title, look, zoom, true);
		if (look.tab)
		{
			ui::rounded_top(header, radius, look.panel);
		}
		else if (look.lid)
		{
			Rect lid = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.78f };
			ui::rounded_top(lid, radius, look.panel);
			header = lid;
		}
		else if (look.rails)
		{
			Rect back = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title.height * 0.95f };
			ui::rounded_rect(back, radius, look.panel);
			header = back;
		}
		if (images && skin::show_image(image_selected))
		{
			skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, radius);
		}
		style::FolderMotif motif = {
			.bounds = bounds,
			.body = body,
			.title = title,
			.well = body,
			.radius = radius,
			.px = px,
			.zoom = zoom,
			.collapsed = true,
			.front = false,
			.with_images = images,
			.look = look,
		};
		style::folder_motif(&motif);
		if (look.border_enabled)
		{
			ui::rounded_rect_lines(body, radius, border_w, look.border);
		}
		String name = rl::get_file_name((ZString)cluster.path.ptr).str_view();
		draw_folder_header(header, name, cluster.card_count, true, look, zoom);
		return;
	}
	Rect header = folder_header_band(bounds, title, look, zoom, false);
	Rect body;
	if (look.tab)
	{
		body = {
			.x = bounds.x,
			.y = bounds.y + title.height * 0.42f,
			.width = bounds.width,
			.height = bounds.height - title.height * 0.42f
		};
		ui::rounded_rect(body, radius, look.body);
		ui::rounded_top(header, radius, look.panel);
	}
	else
	{
		body = {
			.x = bounds.x,
			.y = bounds.y + title.height * 0.25f,
			.width = bounds.width,
			.height = bounds.height - title.height * 0.25f
		};
		if (look.rails)
		{
			ui::rounded_rect(body, radius, look.inset);
			ui::rounded_rect(header, radius, look.panel);
			float rail_w = (float)ui::px(10);
			float rail_y = bounds.y + title.height * 0.55f;
			float rail_h = math::max(0.0f, bounds.height - title.height * 0.55f - (float)ui::px(4));
			ui::rounded_rect(
				{ .x = bounds.x + (float)ui::px(4), .y = rail_y, .width = rail_w, .height = rail_h },
				math::min(radius, (float)ui::pxf(3.0f)),
				look.panel
			);
			ui::rounded_rect(
				{
					.x = bounds.x + bounds.width - (float)ui::px(4) - rail_w,
					.y = rail_y,
					.width = rail_w,
					.height = rail_h
				},
				math::min(radius, (float)ui::pxf(3.0f)),
				look.panel
			);
		}
		else
		{
			ui::rounded_rect(body, radius, look.body);
			ui::rounded_top(header, radius, look.panel);
		}
	}
	Rect well = {
		.x = bounds.x + (float)ui::px(18),
		.y = bounds.y + title.height + (float)ui::px(4),
		.width = math::max(0.0f, bounds.width - (float)ui::px(36)),
		.height = math::max(0.0f, bounds.height - title.height - (float)ui::px(38)),
	};
	if (well.width > 0.0f && well.height > 0.0f)
	{
		ui::rounded_rect(well, math::max(0.0f, radius * 0.75f), look.inset);
	}
	if (images && skin::show_image(image_selected))
	{
		skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, radius);
		skin::draw_world(skin::SurfaceId.FOLDER_TITLE, header, zoom, radius);
	}
	style::FolderMotif motif = {
		.bounds = bounds,
		.body = body,
		.title = title,
		.well = well,
		.radius = radius,
		.px = px,
		.zoom = zoom,
		.collapsed = false,
		.front = false,
		.with_images = images,
		.look = look,
	};
	style::folder_motif(&motif);
	if (look.border_enabled)
	{
		ui::rounded_rect_lines(body, radius, border_w, look.border);
	}
	String name = rl::get_file_name((ZString)cluster.path.ptr).str_view();
	draw_folder_header(header, name, cluster.card_count, false, look, zoom);
}

fn void Project.draw_folder_front_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster  = self.folders[index];
	style::FolderLook look = style::folder_look();
	float px               = zoom > 0.0f ? 1.0f / zoom : 1.0f;
	float title_h          = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect title             = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	float radius           = zoom > 0.0f ? look.radius / zoom : look.radius;
	if (cluster.collapsed)
	{
		if ((int)index == self.selected_cluster) ui::selection_ring(bounds, radius, zoom);
		return;
	}
	Rect header = folder_header_band(bounds, title, look, zoom, false);
	if (look.style == skin::FolderStyle.EXPLORER || (look.tab && look.lip))
	{
		float lip_h   = (float)ui::px(24);
		float left    = bounds.x + (float)ui::px(6);
		float right   = bounds.x + bounds.width - (float)ui::px(6);
		float top     = bounds.y + bounds.height - (float)ui::px(32);
		RLColor front = look.front;
		rl::draw_rectangle_rec(
			{ .x = left, .y = top + (float)ui::px(4), .width = right - left, .height = lip_h },
			front
		);
		rl::draw_triangle(
			{ left, top + (float)ui::px(4) },
			{ left + (right - left) * 0.18f, top },
			{ left, top },
			front
		);
		rl::draw_triangle(
			{ right, top + (float)ui::px(4) },
			{ right, top },
			{ right - (right - left) * 0.12f, top },
			front
		);
	}
	else if (look.rails)
	{
		float lip_h = (float)ui::px(22);
		float top   = bounds.y + bounds.height - (float)ui::px(28);
		float x0    = bounds.x + (float)ui::px(4);
		float w     = bounds.width - (float)ui::px(8);
		ui::rounded_rect(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, (float)ui::pxf(4.0f)),
			look.front
		);
		if (!look.terminal)
		{
			Rect handle = {
				.x = bounds.x + bounds.width * 0.5f - (float)ui::px(30),
				.y = top + (float)ui::px(7),
				.width = (float)ui::px(60),
				.height = (float)ui::px(6),
			};
			ui::rounded_rect(handle, 3.0f * px, theme::with_alpha(look.border, 120));
		}
	}
	else if (look.lid)
	{
		float lip_h = (float)ui::px(24);
		float top   = bounds.y + bounds.height - (float)ui::px(30);
		float x0    = bounds.x + (float)ui::px(4);
		float w     = bounds.width - (float)ui::px(8);
		ui::rounded_rect(
			{ .x = x0, .y = top, .width = w, .height = lip_h },
			math::min(radius, (float)ui::pxf(3.0f)),
			look.front
		);
		Rect plate = {
			.x = bounds.x + bounds.width * 0.5f - (float)ui::px(42),
			.y = top + (float)ui::px(5),
			.width = (float)ui::px(84),
			.height = (float)ui::px(14),
		};
		ui::rounded_rect(plate, math::min(radius, (float)ui::pxf(2.0f)), look.label);
	}
	style::FolderMotif motif = {
		.bounds = bounds,
		.body = bounds,
		.title = title,
		.well = { 0, 0, 0, 0 },
		.radius = radius,
		.px = px,
		.zoom = zoom,
		.collapsed = false,
		.front = true,
		.with_images = false,
		.look = look,
	};
	style::folder_motif(&motif);
	if ((int)index == self.selected_cluster)
	{
		ui::selection_ring(bounds, radius, zoom);
	}
	else if ((int)index == self.current_folder)
	{
		ui::rounded_rect_lines(bounds, radius, 1.0f * px, theme::with_alpha(look.accent, 120));
	}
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
			int folder = order[i];
			if (!rect_intersects(self.cluster_visual_bounds(folder), visible)) continue;
			self.draw_cluster(folder, camera.zoom);
		}
	};
}

fn void Project.draw_folder_fronts(&self, RLCamera2D camera)
{
	Rect visible = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	@pool()
	{
		List{int} order;
		order.init(tmem);
		self.visible_folders_in_draw_order(&order);
		for (sz i = 0; i < order.len(); i++)
		{
			int folder = order[i];
			if (!rect_intersects(self.cluster_visual_bounds(folder), visible)) continue;
			self.draw_folder_front_at(folder, self.cluster_visual_bounds(folder), camera.zoom);
		}
	};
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
			int[5] raised = {
				stack ? (self.grabbing ? self.selected : -1) : self.selected,
				focus_live ? self.focused : -1,
				self.drag_card ? self.drag_index : -1,
				self.resizing ? self.resize_card : -1,
				jump_card,
			};
			for (sz c = 0; c < draw_list.len(); c++)
			{
				int index = draw_list[c];
				bool skip = false;
				for (int r = 0; r < 5; r++)
				{
					if (raised[r] == index)
					{
						skip = true;
						break;
					}
				}
				if (!skip) ordered.push(index);
			}
			for (int r = 0; r < 5; r++)
			{
				int index = raised[r];
				if (index < 0) continue;
				bool duplicate = false;
				for (int p = 0; p < r; p++)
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
			bool image_selected = is_focused || (int)i == self.selected || only_card >= 0;
			if (is_focused) editor::ensure_buffer(card, self.allocator);
			if (!rect_intersects(card.rect, visible)) continue;
			float on_screen_w = card.rect.width * camera.zoom;
			if (!is_focused && (int)i != self.selected && (int)i != self.hover_card
				&& on_screen_w < CARD_MIN_DRAW_PX) continue;
			bool simple_lod = !is_focused && on_screen_w < CARD_LOD_MIN_PX;
			bool title_lod  = !is_focused && !simple_lod && on_screen_w < CARD_DETAIL_MIN_PX && (int)i != self.selected
				&& (int)i != self.hover_card;
			if (simple_lod)
			{
				card.draw_lod(camera.zoom);
			}
			else if (title_lod)
			{
				card.draw_lod_title(font, camera.zoom, image_selected);
			}
			else
			{
				card.draw(is_focused, image_selected, camera, mouse_world, self.focus_card >= 0, git_status);
			}
			if (!is_focused && (int)i == self.selected)
			{
				Rect selected_rect = card.effective_rect();
				float radius       = camera.zoom > 0.0f
					? ui::style_card_radius() / camera.zoom
					: ui::style_card_radius();
				ui::selection_ring(selected_rect, radius, camera.zoom);
			}
			else if (!is_focused && self.selected != (int)i && (int)i == self.hover_card)
			{
				RLColor base  = theme::current().card_focus;
				RLColor hover = { base[0], base[1], base[2], (char)140 };
				ui::rounded_rect_lines(
					card.effective_rect(),
					camera.zoom > 0.0f ? ui::corner_radius() / camera.zoom : ui::corner_radius(),
					card::screen_thickness(1.0f, camera.zoom),
					hover
				);
			}
			if (!card.open || simple_lod || title_lod) continue;

			if (card.preview && markdown::is_markdown_path((String)card.path))
			{
				editor::ensure_buffer(card, self.allocator);
				Rect area = editor::inner_rect(card.rect, metrics);
				if (skin::show_image(image_selected))
				{
					skin::draw_world(skin::SurfaceId.CARD_EDITOR, area, camera.zoom, 0.0f);
				}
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
				if (skin::show_image(image_selected))
				{
					skin::draw_world(skin::SurfaceId.CARD_EDITOR, area, camera.zoom, 0.0f);
				}
				editor::draw_placeholder(area, metrics, camera, ui::style_editor_placeholder());
				continue;
			}

			usz line_count = card.buffer.line_count();
			if (skin::show_image(image_selected))
			{
				skin::draw_world(
					skin::SurfaceId.CARD_EDITOR,
					editor::inner_rect(card.rect, metrics),
					camera.zoom,
					0.0f
				);
			}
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
				ui::style_editor_gutter_text(),
				ui::style_editor_gutter_bg()
			);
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
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, null);
			if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
		}
	};
	self.draw_snap_guides(camera);
}
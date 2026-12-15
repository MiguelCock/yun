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
import yun::theme;
import yun::ui;

fn void Project.draw_cluster(&self, int index, float zoom)
{
	self.draw_cluster_at(index, self.cluster_visual_bounds(index), zoom);
}

fn void Project.draw_cluster_at(&self, int index, Rect bounds, float zoom)
{
	FolderCluster cluster = self.folders[index];
	float radius          = zoom > 0.0f ? ui::corner_radius() / zoom : ui::corner_radius();
	bool tray             = skin::folder_style() == skin::FolderStyle.TRAY;
	bool explorer         = skin::folder_style() == skin::FolderStyle.EXPLORER || tray;
	bool image_selected   = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images           = skin::show_image(
		image_selected
	) && (skin::has_image(skin::SurfaceId.FOLDER) || skin::has_image(skin::SurfaceId.FOLDER_TITLE));
	if (tray)
	{
		float off = zoom > 0.0f ? 5.0f / zoom : 5.0f;
		ui::rounded_rect(
			{ .x = bounds.x + off, .y = bounds.y + off, .width = bounds.width, .height = bounds.height },
			radius,
			{ 0, 0, 0, 35 }
		);
		ui::rounded_top(
			{
				.x = bounds.x + off,
				.y = bounds.y + off,
				.width = bounds.width,
				.height = ui::pxf(CLUSTER_TITLE_HEIGHT)
			},
			radius,
			theme::current()
			.cluster_title);
	}
	if (explorer)
	{
		float offset = zoom > 0.0f ? 2.0f / zoom : 2.0f;
		ui::rounded_rect(
			{ .x = bounds.x + offset, .y = bounds.y + offset, .width = bounds.width, .height = bounds.height },
			radius,
			{ 0, 0, 0, 40 }
		);
	}
	RLColor folder_body = theme::current().cluster_body;
	if (images) folder_body.a = 255;
	ui::rounded_rect(bounds, radius, folder_body);
	if (skin::show_image(image_selected))
	{
		skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, ui::corner_radius());
	}
	Rect title = {
		.x = bounds.x,
		.y = bounds.y,
		.width = bounds.width,
		.height = ui::pxf(CLUSTER_TITLE_HEIGHT),
	};
	Rect tab = title;
	if (explorer)
	{
		tab.width = math::min(bounds.width - (float)ui::px(16), (float)ui::px(220));
		if (tab.width < (float)ui::px(60)) tab.width = bounds.width;
	}
	RLColor folder_title = theme::current().cluster_title;
	if (images) folder_title.a = 255;
	ui::rounded_top(tab, radius, folder_title);
	if (skin::show_image(image_selected))
	{
		skin::draw_world(skin::SurfaceId.FOLDER_TITLE, tab, zoom, ui::corner_radius());
	}
	ui::rounded_rect_lines(bounds, radius, card::screen_thickness(1.0f, zoom), theme::current().cluster_border);
	if ((int)index == self.current_folder)
	{
		ui::rounded_rect_lines(tab, radius, card::screen_thickness(1.0f, zoom), theme::current().card_focus);
	}
	if ((int)index == self.selected_cluster)
	{
		float thickness = card::screen_thickness(self.grabbing ? 3.0f : 2.0f, zoom);
		ui::rounded_rect_lines(bounds, radius, thickness, theme::current().card_focus);
	}
	if (cluster.collapsed && bounds.height > title.height)
	{
		float body_top = bounds.y + title.height;
		RLColor rule   = theme::current().cluster_border;
		rule.a = 70;
		float line_x = bounds.x + (float)ui::px(12);
		float line_w = bounds.width - (float)ui::px(24);
		for (int line = 0; line < 3; line++)
		{
			float y = body_top + (float)ui::px(14 + line * 16);
			if (y > bounds.y + bounds.height - (float)ui::px(28)) break;
			rl::draw_line_ex(
				{ line_x, y },
				{ line_x + line_w * (line == 2 ? 0.55f : 0.9f), y },
				1.0f / (zoom > 0.0f ? zoom : 1.0f),
				rule
			);
		}
		if (zoom >= CLUSTER_TEXT_MIN_ZOOM)
		{
			@pool()
			{
				String count = string::format(
					tmem,
					"%d %s",
					cluster.card_count,
					cluster.card_count == 1 ? "file" : "files"
				);
				rl::draw_text_ex(
					ui::font(),
					count.zstr_tcopy(),
					{ bounds.x + (float)ui::px(12), bounds.y + bounds.height - (float)ui::px(22) },
					(float)ui::tpx(13),
					0.0f,
					theme::current()
					.cluster_text);
			};
		}
	}
	if (zoom < CLUSTER_TEXT_MIN_ZOOM) return;
	float icon_size = (float)ui::px(18);
	bool has_icon = icons::draw_folder(
		!cluster.collapsed,
		{
			.x = bounds.x + (float)ui::px(8),
			.y = title.y + (title.height - icon_size) * 0.5f,
			.width = icon_size,
			.height = icon_size,
		},
		rl::WHITE
	);
	String name  = rl::get_file_name((ZString)cluster.path.ptr).str_view();
	float name_x = bounds.x + (float)ui::px(10);
	if (has_icon) name_x += icon_size + (float)ui::px(4);
	@pool()
	{
		rl::draw_text_ex(
			ui::font(),
			name.zstr_tcopy(),
			{ name_x, bounds.y + (float)ui::px(6) },
			(float)ui::tpx(18),
			0.0f,
			theme::current()
			.cluster_text);
	};
	rl::draw_text_ex(
		ui::font(),
		cluster.collapsed ? "+" : "-",
		{ bounds.x + bounds.width - (float)ui::px(22), bounds.y + (float)ui::px(6) },
		(float)ui::tpx(18),
		0.0f,
		theme::current()
		.cluster_text);
}

fn void Project.draw_folders(&self, RLCamera2D camera)
{
	Rect visible = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	for (sz i = 0; i < self.folders.len(); i++)
	{
		if ((int)i == self.selected_cluster) continue;
		if (!self.cluster_visible((int)i)) continue;
		if (!rect_intersects(self.cluster_visual_bounds((int)i), visible)) continue;
		self.draw_cluster((int)i, camera.zoom);
	}
	int selected = self.selected_cluster;
	if (selected < 0 || selected >= (int)self.folders.len()) return;
	if (!self.cluster_visible(selected)) return;
	if (!rect_intersects(self.cluster_visual_bounds(selected), visible)) return;
	self.draw_cluster(selected, camera.zoom);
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
	double elapsed = rl::get_time() - self.last_input_time;
	int blink_ms   = editor::settings().caret_blink_ms;
	bool caret_on  = true;
	if (blink_ms > 0)
	{
		float period = (float)blink_ms / 1000.0f;
		float phase  = (float)elapsed - math::floor((float)elapsed / period) * period;
		caret_on = phase < period * 0.5f;
	}
	Rect visible          = expand_rect(visible_world_rect(camera), DRAW_CULL_MARGIN);
	RLVector2 mouse_world = canvas::screen_to_world_camera(camera, rl::get_mouse_position());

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
		sz draw_count = draw_list.len();
		if (only_card < 0)
		{
			bool stack      = self.card_layout != CardLayout.GRID;
			bool focus_live = editing || self.focus_card >= 0;
			int[4] raised = {
				stack ? (self.grabbing ? self.selected : -1) : self.selected,
				focus_live ? self.focused : -1,
				self.drag_card ? self.drag_index : -1,
				self.resizing ? self.resize_card : -1,
			};
			for (sz c = 0; c < draw_list.len(); c++)
			{
				int index = draw_list[c];
				bool skip = false;
				for (int r = 0; r < 4; r++)
				{
					if (raised[r] == index)
					{
						skip = true;
						break;
					}
				}
				if (!skip) ordered.push(index);
			}
			for (int r = 0; r < 4; r++)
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
			if (!is_focused && on_screen_w < CARD_MIN_DRAW_PX) continue;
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
				ui::rounded_rect_lines(
					card.effective_rect(),
					camera.zoom > 0.0f ? ui::corner_radius() / camera.zoom : ui::corner_radius(),
					card::screen_thickness(2.0f, camera.zoom),
					theme::current()
					.card_focus);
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
					editor::draw_scrollbar(area, area.height + max, card.preview_scroll, camera, theme::current()
						.editor_scrollbar);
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
				editor::draw_placeholder(area, metrics, camera, theme::current().editor_placeholder);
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

			if (self.jump_path.len > 0 && self.jump_path.compare_to((String)card.path) == 0)
			{
				double now = rl::get_time();
				if (now < self.jump_until)
				{
					float fade    = jump_fade(now, self.jump_until, self.jump_highlight_seconds);
					RLColor base  = theme::current().card_focus;
					RLColor color = { base[0], base[1], base[2], (char)(fade * (float)JUMP_HIGHLIGHT_ALPHA) };
					Rect line_rect = {
						.x = text.x,
						.y = text.y + editor::line_y(self.jump_line, card.scroll, metrics),
						.width = text.width,
						.height = metrics.line_height,
					};
					rl::draw_rectangle_rec(line_rect, color);
				}
				else
				{
					self.clear_jump();
				}
			}

			if (is_editing) editor::draw_current_line(
				card.buffer,
				text,
				card.scroll,
				metrics,
				camera,
				card.cursor,
				theme::current()
				.editor_current_line);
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
					theme::current()
					.editor_selection);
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
				theme::current()
				.editor_gutter_text, theme::current().editor_gutter_bg);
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
				theme::current()
				.editor_text);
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
					theme::current()
					.editor_caret);
			}
			float content_height = (float)line_count * metrics.line_height + metrics.padding_y * 2.0f;
			editor::draw_scrollbar(text, content_height, card.scroll, camera, theme::current().editor_scrollbar);
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, null);
			if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
		}
	};
	self.draw_snap_guides(camera);
}
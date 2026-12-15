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
	FolderCluster cluster      = self.folders[index];
	skin::StyleProfile profile = skin::style_profile();
	skin::FolderStyle style    = skin::folder_style();
	Theme* t                   = theme::current();
	bool paper                 = profile == skin::StyleProfile.PAPER;
	bool glass                 = profile == skin::StyleProfile.GLASS;
	bool blueprint             = profile == skin::StyleProfile.BLUEPRINT || style == skin::FolderStyle.BOX;
	bool boxy                  = style != skin::FolderStyle.CLASSIC || profile != skin::StyleProfile.MINIMAL;
	float base_radius          = blueprint ? 0.0f : ui::style_card_radius();
	float radius               = zoom > 0.0f ? base_radius / zoom : base_radius;
	bool image_selected        = (int)index == self.selected_cluster || (int)index == self.current_folder;
	bool images                = skin::show_image(
		image_selected
	) && (skin::has_image(skin::SurfaceId.FOLDER) || skin::has_image(skin::SurfaceId.FOLDER_TITLE));
	RLColor folder_body        = t.cluster_body;
	RLColor folder_title       = t.cluster_title;
	RLColor folder_border      = t.cluster_border;
	if (paper)
	{
		folder_body = theme::mix(t.cluster_body, t.card_paper_body, 0.55f);
		folder_body.a = 255;
		folder_title = theme::mix(t.cluster_title, t.card_paper_title, 0.55f);
		folder_border = theme::mix(t.cluster_border, t.card_focus, 0.12f);
	}
	else if (glass)
	{
		folder_body = t.cluster_body;
		folder_body.a = 120;
		folder_title = theme::mix(t.cluster_title, t.card_focus, 0.16f);
		folder_title.a = 145;
		folder_border = ui::style_chrome_border(t.cluster_border);
	}
	else if (blueprint)
	{
		folder_body = theme::mix(t.cluster_body, t.card_focus, 0.10f);
		folder_body.a = 255;
		folder_title = theme::mix(t.cluster_title, t.card_focus, 0.20f);
		folder_border = ui::style_chrome_border(t.cluster_border);
	}
	if (images)
	{
		folder_body.a = 255;
		folder_title.a = 255;
	}
	float title_h = ui::pxf(CLUSTER_TITLE_HEIGHT);
	Rect tab      = { .x = bounds.x, .y = bounds.y, .width = bounds.width, .height = title_h };
	if (boxy || blueprint)
	{
		tab.width = math::min(bounds.width - (float)ui::px(16), (float)ui::px(220));
		if (tab.width < (float)ui::px(60)) tab.width = bounds.width;
	}
	Rect body = bounds;
	body.y = bounds.y + title_h * 0.42f;
	body.height = bounds.height - title_h * 0.42f;
	if (paper || glass || style == skin::FolderStyle.TRAY || blueprint)
	{
		float off   = zoom > 0.0f ? (float)ui::px(5) / zoom : (float)ui::px(5);
		RLColor shd = { 0, 0, 0, (char)(paper ? 75 : (glass ? 45 : 35)) };
		ui::rounded_rect(
			{ .x = bounds.x + off, .y = bounds.y + off, .width = bounds.width, .height = bounds.height },
			radius,
			shd
		);
	}
	ui::rounded_rect(body, radius, folder_body);
	RLColor outline = folder_border;
	float border_w  = blueprint ? 1.5f : 1.0f;
	ui::rounded_rect_lines(body, radius, card::screen_thickness(border_w, zoom), outline);
	if (skin::show_image(image_selected))
	{
		skin::draw_world(skin::SurfaceId.FOLDER, bounds, zoom, ui::corner_radius());
	}
	if (paper)
	{
		RLColor lip = theme::with_alpha(t.card_border, 130);
		float lip_y = body.y + (float)ui::px(5);
		rl::draw_rectangle_rec(
			{ .x = body.x + radius, .y = lip_y, .width = body.width - radius * 2.0f, .height = 1.0f },
			lip
		);
	}
	if (glass)
	{
		RLColor hi = theme::with_alpha(t.editor_text, 80);
		rl::draw_rectangle_rec(
			{
				.x = body.x + radius + 1.0f,
				.y = body.y + 1.0f,
				.width = body.width - radius * 2.0f - 2.0f,
				.height = 1.0f,
			},
			hi
		);
	}
	if (blueprint)
	{
		float inset = (zoom > 0.0f ? (float)ui::px(4) / zoom : (float)ui::px(4));
		ui::rounded_rect_lines(
			{
				.x = body.x + inset,
				.y = body.y + inset,
				.width = body.width - inset * 2.0f,
				.height = body.height - inset * 2.0f,
			},
			0.0f,
			card::screen_thickness(1.0f, zoom),
			theme::with_alpha(outline, 130)
		);
		RLColor tick = t.card_focus;
		float len    = zoom > 0.0f ? (float)ui::px(9) / zoom : (float)ui::px(9);
		float thick  = card::screen_thickness(2.0f, zoom);
		float off    = zoom > 0.0f ? (float)ui::px(7) / zoom : (float)ui::px(7);
		rl::draw_rectangle_rec({ .x = bounds.x + off, .y = bounds.y + off, .width = len, .height = thick }, tick);
		rl::draw_rectangle_rec({ .x = bounds.x + off, .y = bounds.y + off, .width = thick, .height = len }, tick);
		rl::draw_rectangle_rec(
			{ .x = bounds.x + bounds.width - off - len, .y = bounds.y + off, .width = len, .height = thick },
			tick
		);
		rl::draw_rectangle_rec(
			{ .x = bounds.x + bounds.width - off - thick, .y = bounds.y + off, .width = thick, .height = len },
			tick
		);
	}
	ui::rounded_top(tab, radius, folder_title);
	ui::rounded_rect_lines(tab, radius, card::screen_thickness(border_w, zoom), outline);
	if (skin::show_image(image_selected))
	{
		skin::draw_world(skin::SurfaceId.FOLDER_TITLE, tab, zoom, ui::corner_radius());
	}
	if (blueprint)
	{
		rl::draw_rectangle_rec(
			{
				.x = tab.x + (float)ui::px(6),
				.y = tab.y + tab.height - (float)ui::px(5),
				.width = tab.width - (float)ui::px(12),
				.height = 1.0f
			},
			theme::with_alpha(t.card_focus, 160)
		);
	}
	if ((int)index == self.current_folder)
	{
		ui::rounded_rect_lines(tab, radius, card::screen_thickness(1.0f, zoom), t.card_focus);
	}
	if ((int)index == self.selected_cluster)
	{
		float thickness = card::screen_thickness(self.grabbing ? 3.0f : 2.0f, zoom);
		ui::rounded_rect_lines(tab, radius, thickness, t.card_focus);
		ui::rounded_rect_lines(bounds, radius, thickness, t.card_focus);
	}
	if (cluster.collapsed && bounds.height > title_h)
	{
		float body_top = body.y;
		RLColor rule   = t.cluster_border;
		rule.a = paper ? 120 : 70;
		float line_x = bounds.x + (float)ui::px(12);
		float line_w = bounds.width - (float)ui::px(24);
		for (int line = 0; line < 3; line++)
		{
			float y = body_top + (float)ui::px(18 + line * 16);
			if (y > bounds.y + bounds.height - (float)ui::px(26)) break;
			rl::draw_line_ex(
				{ line_x, y },
				{ line_x + line_w * (line == 2 ? 0.55f : 0.9f), y },
				1.0f / (zoom > 0.0f ? zoom : 1.0f),
				rule
			);
		}
		if (glass || blueprint)
		{
			float peek_w = (float)ui::px(22);
			float peek_h = (float)ui::px(10);
			for (int peek = 0; peek < 2; peek++)
			{
				Rect sheet = {
					.x = bounds.x + bounds.width - (float)ui::px(16) - (float)(peek + 1) * peek_w,
					.y = bounds.y + bounds.height - (float)ui::px(28) - (float)peek * (float)ui::px(3),
					.width = peek_w,
					.height = peek_h,
				};
				rl::draw_rectangle_lines_ex(
					sheet,
					1.0f / (zoom > 0.0f ? zoom : 1.0f),
					theme::with_alpha(folder_title[3] ? t.cluster_text : t.cluster_text, 110)
				);
			}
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
					t.cluster_text
				);
			};
		}
	}
	if (zoom < CLUSTER_TEXT_MIN_ZOOM) return;
	float icon_size = (float)ui::px(18);
	icons::draw_folder(
		!cluster.collapsed,
		{
			.x = bounds.x + (float)ui::px(8),
			.y = tab.y + (tab.height - icon_size) * 0.5f,
			.width = icon_size,
			.height = icon_size,
		},
		t.cluster_text
	);
	String name    = rl::get_file_name((ZString)cluster.path.ptr).str_view();
	float name_x   = bounds.x + (float)ui::px(10) + icon_size + (float)ui::px(4);
	float name_max = math::max(0.0f, tab.x + tab.width - name_x - (float)ui::px(26));
	@pool()
	{
		String shown = ui::elide_text(ui::font(), name, (float)ui::tpx(18), name_max);
		if (shown.len > 0)
		{
			rl::draw_text_ex(
				ui::font(),
				shown.zstr_tcopy(),
				{ name_x, bounds.y + (float)ui::px(6) },
				(float)ui::tpx(18),
				0.0f,
				t.cluster_text
			);
		}
	};
	rl::draw_text_ex(
		ui::font(),
		cluster.collapsed ? "+" : "-",
		{ bounds.x + bounds.width - (float)ui::px(22), bounds.y + (float)ui::px(6) },
		(float)ui::tpx(18),
		0.0f,
		t.cluster_text
	);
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
					theme::current().card_focus
				);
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

			if (is_editing) editor::draw_current_line(
				card.buffer,
				text,
				card.scroll,
				metrics,
				camera,
				card.cursor,
				theme::current().editor_current_line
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
					theme::current().editor_selection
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
				theme::current().editor_gutter_text,
				theme::current().editor_gutter_bg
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
				theme::current().editor_text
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
					theme::current().editor_caret
				);
			}
			float content_height = (float)line_count * metrics.line_height + metrics.padding_y * 2.0f;
			editor::draw_scrollbar(text, content_height, card.scroll, camera, theme::current().editor_scrollbar);
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, null);
			if (is_focused && self.focus_card < 0) card.draw_handles(camera, theme::current().editor_handle);
		}
	};
	self.draw_snap_guides(camera);
}
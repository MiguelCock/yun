module yun::project;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::editor;
import yun::findbar;
import yun::git;
import yun::lsp;
import yun::markdown;
import yun::style;
import yun::theme;
import yun::ui;
import yun::vim;
import yun::vim_bar;
import yun::vim_command;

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

const int OCCLUSION_TILE_PX   = 8;
const int OCCLUSION_MIN_CARDS = 24;

fn bool point_inside_rounded_rect(Rect r, float radius, float x, float y)
{
	if (x < r.x || y < r.y || x > r.x + r.width || y > r.y + r.height) return false;
	float rad = math::min(radius, math::min(r.width, r.height) * 0.5f);
	if (rad <= 0.0f) return true;
	float cx = math::clamp(x, r.x + rad, r.x + r.width - rad);
	float cy = math::clamp(y, r.y + rad, r.y + r.height - rad);
	float dx = x - cx;
	float dy = y - cy;
	return dx * dx + dy * dy <= rad * rad + 0.01f;
}

fn bool tile_inside_rounded_rect(Rect r, float radius, float x0, float y0, float x1, float y1)
{
	if (x0 < r.x || y0 < r.y || x1 > r.x + r.width || y1 > r.y + r.height) return false;
	float rad = math::min(radius, math::min(r.width, r.height) * 0.5f);
	if (rad <= 0.0f) return true;
	if (x0 >= r.x + rad && x1 <= r.x + r.width - rad && y0 >= r.y + rad && y1 <= r.y + r.height - rad)
	{
		return true;
	}
	return point_inside_rounded_rect(
		r,
		rad,
		x0,
		y0
	) && point_inside_rounded_rect(
		r,
		rad,
		x1,
		y0
	) && point_inside_rounded_rect(r, rad, x0, y1) && point_inside_rounded_rect(r, rad, x1, y1);
}

fn Rect world_rect_to_screen(Rect r, RLCamera2D camera)
{
	RLVector2 tl = rl::get_world_to_screen2d({ r.x, r.y }, camera);
	RLVector2 br = rl::get_world_to_screen2d({ r.x + r.width, r.y + r.height }, camera);
	return { .x = tl[0], .y = tl[1], .width = br[0] - tl[0], .height = br[1] - tl[1] };
}

fn void mark_occlusion_rect(Rect sr, float radius, int gw, int gh, bool[] covered)
{
	float tile = (float)OCCLUSION_TILE_PX;
	int gx0    = math::max(0, (int)math::floor(sr.x / tile));
	int gx1    = math::min(gw - 1, (int)math::floor((sr.x + sr.width - 0.001f) / tile));
	int gy0    = math::max(0, (int)math::floor(sr.y / tile));
	int gy1    = math::min(gh - 1, (int)math::floor((sr.y + sr.height - 0.001f) / tile));
	for (int gy = gy0; gy <= gy1; gy++)
	{
		float y0 = (float)gy * tile;
		float y1 = y0 + tile;
		for (int gx = gx0; gx <= gx1; gx++)
		{
			if (covered[gy * gw + gx]) continue;
			float x0 = (float)gx * tile;
			float x1 = x0 + tile;
			if (tile_inside_rounded_rect(sr, radius, x0, y0, x1, y1)) covered[gy * gw + gx] = true;
		}
	}
}

fn bool rect_fully_covered(Rect sr, float pad, int sw, int sh, int gw, int gh, bool[] covered)
{
	float tile = (float)OCCLUSION_TILE_PX;
	float x0   = math::max(sr.x - pad, 0.0f);
	float y0   = math::max(sr.y - pad, 0.0f);
	float x1   = math::min(sr.x + sr.width + pad, (float)sw);
	float y1   = math::min(sr.y + sr.height + pad, (float)sh);
	if (x1 <= x0 || y1 <= y0) return true;
	int gx0 = math::max(0, (int)math::floor(x0 / tile));
	int gx1 = math::min(gw - 1, (int)math::floor((x1 - 0.001f) / tile));
	int gy0 = math::max(0, (int)math::floor(y0 / tile));
	int gy1 = math::min(gh - 1, (int)math::floor((y1 - 0.001f) / tile));
	for (int gy = gy0; gy <= gy1; gy++)
	{
		for (int gx = gx0; gx <= gx1; gx++)
		{
			if (!covered[gy * gw + gx]) return false;
		}
	}
	return true;
}

fn void Project.compute_occluded_cards(
	&self,
	List{int}* order,
	sz draw_count,
	Rect visible,
	bool editing,
	RLCamera2D camera,
	bool[] skip
)
{
	if (camera.rotation != 0.0f || camera.zoom <= 0.0f) return;
	int sw = rl::get_screen_width();
	int sh = rl::get_screen_height();
	if (sw <= 0 || sh <= 0) return;
	style::CardLook look = style::card_look();
	if (((int)look.body[3] & 0xFF) != 255) return;
	int gw          = (sw + OCCLUSION_TILE_PX - 1) / OCCLUSION_TILE_PX;
	int gh          = (sh + OCCLUSION_TILE_PX - 1) / OCCLUSION_TILE_PX;
	bool[] covered  = alloc::new_array(tmem, bool, (sz)(gw * gh));
	float radius    = ui::style_card_radius();
	float pad       = look.has_shadow ? look.shadow_offset * 2.0f * ui::scale() + 2.0f : 2.0f;
	bool stack      = self.card_layout != CardLayout.GRID;
	bool focus_live = editing || self.focus_card >= 0;
	for (sz c = draw_count; c > 0; c--)
	{
		int index = (*order)[c - 1];
		if (index < 0 || index >= (int)self.cards.len()) continue;
		if (!self.card_visible(index)) continue;
		FileCard* card   = &self.cards[index];
		bool is_focused  = index == self.focused && (!stack || focus_live);
		bool is_selected = self.is_card_selected(index);
		bool is_hovered  = index == self.hover_card;
		bool preserve    = is_focused || is_selected || is_hovered;
		if (!preserve && !rect_intersects(card.rect, visible)) continue;
		float on_screen_w = card.rect.width * camera.zoom;
		if (!is_focused && !is_selected && !is_hovered && on_screen_w < CARD_MIN_DRAW_PX) continue;
		Rect sr = world_rect_to_screen(card.effective_rect(), camera);
		if (sr.width <= 0.0f || sr.height <= 0.0f) continue;
		if (sr.x >= (float)sw || sr.y >= (float)sh || sr.x + sr.width <= 0.0f || sr.y + sr.height <= 0.0f)
		{
			continue;
		}
		if (rect_fully_covered(sr, pad, sw, sh, gw, gh, covered))
		{
			skip[(sz)(c - 1)] = true;
			continue;
		}
		if (card::card_surface_plan(card.open, is_selected).active) continue;
		mark_occlusion_rect(sr, radius, gw, gh, covered);
	}
}

fn void Project.draw_cards(
	&self,
	RLCamera2D camera,
	RLFont font,
	RLFont editor_font,
	EditorMetrics metrics,
	findbar::FindBar* find_bar,
	vim_command::CommandLine* vim_cmd,
	int only_card,
	bool editing,
	git::GitStatus* git_status,
	editor::InlineGhostView ghost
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
		bool[] skip_draw = alloc::new_array(tmem, bool, draw_count > 0 ? draw_count : 1);
		if (only_card < 0 && draw_count >= OCCLUSION_MIN_CARDS)
		{
			self.compute_occluded_cards(order, draw_count, visible, editing, camera, skip_draw);
		}
		for (sz c = 0; c < draw_count; c++)
		{
			if (skip_draw[c]) continue;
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

			editor::fold_sync_card(card, self.allocator);
			usz line_count = card.buffer.line_count();
			card::draw_editor_surface(editor::inner_rect(card.rect, metrics), camera.zoom, card.open, image_selected);
			bool show_vim_bar    = is_editing && self.vim_bar_visible_for((int)i);
			float bottom_reserve = self.editor_bottom_reserve((int)i, metrics, is_editing);
			Rect gutter          = editor::gutter_rect(card.rect, metrics, line_count, bottom_reserve);
			Rect text            = editor::text_rect(card.rect, metrics, line_count, bottom_reserve);
			usz visible_count    = card.folds ? card.folds.visible_count(line_count) : line_count;
			float content_height = (float)visible_count * metrics.line_height + metrics.padding_y * 2.0f;
			float max_scroll_y   = editor::max_scroll(line_count, metrics, text.height, card.folds);
			if (card.scroll > max_scroll_y) card.scroll = max_scroll_y;
			if (card.scroll < 0.0f) card.scroll = 0.0f;

			if (is_editing) editor::draw_current_line(
				card.buffer,
				text,
				card.scroll,
				metrics,
				camera,
				card.cursor,
				ui::style_editor_current_line(),
				card.folds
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
					ui::style_editor_selection(),
					card.folds
				);
			}
			if (is_editing && find_bar) find_bar.draw_matches(
				card.rect,
				card.buffer,
				card.scroll,
				card.scroll_x,
				metrics,
				camera,
				inlay_hints,
				bottom_reserve,
				card.folds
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
				card.folds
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
					editor::draw_line_highlight(
						text,
						self.jump_line,
						card.scroll,
						metrics,
						camera,
						color,
						card.folds,
						line_count
					);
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
				ui::style_editor_text(),
				card.folds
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
						diags,
						card.folds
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
					ui::style_editor_caret(),
					card.folds
				);
			}
			if (is_editing && ghost.visible && (int)i == self.focused && ghost.cursor == card.cursor)
			{
				editor::draw_inline_ghost(
					card.buffer,
					text,
					card.scroll,
					card.scroll_x,
					metrics,
					camera,
					editor_font,
					metrics.font_size,
					ghost.cursor,
					ghost.text,
					inlay_hints,
					ui::style_editor_ghost(),
					card.folds
				);
			}
			editor::draw_scrollbar(text, content_height, card.scroll, camera, ui::style_editor_scrollbar());
			if (is_editing && find_bar) find_bar.draw(card.rect, metrics, font, camera);
			if (show_vim_bar)
			{
				vim_bar::draw(font, card.rect, metrics, camera, &self.vim_state, vim_cmd, find_bar);
			}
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
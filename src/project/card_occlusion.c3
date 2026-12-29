module yun::project;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::math::geometry;
import yun::card;
import yun::editor;
import yun::style;
import yun::ui;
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
		Rect sr = editor::world_rect_to_screen(card.effective_rect(), camera);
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
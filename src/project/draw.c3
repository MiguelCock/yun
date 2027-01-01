module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
import yun::render;
import yun::theme;
import yun::ui;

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
	render::render_workspace_line({ r.x, view.y }, { r.x, view.y + view.height }, thickness, guide);
	render::render_workspace_line({ r.x + r.width, view.y }, { r.x + r.width, view.y + view.height }, thickness, guide);
	render::render_workspace_line({ view.x, r.y }, { view.x + view.width, r.y }, thickness, guide);
	render::render_workspace_line(
		{ view.x, r.y + r.height },
		{ view.x + view.width, r.y + r.height },
		thickness,
		guide
	);
}

fn void Project.draw_drop_target(&self, RLCamera2D camera)
{
	if (!self.drag_card || self.drag_drop_target < 0 || self.drag_drop_target >= (int)self.folders.len()) return;
	if (self.drag_drop_target >= (int)self.drag_drop_bounds.len()) return;
	Rect r = self.drag_drop_bounds[(sz)self.drag_drop_target];
	if (r.width <= 0.0f || r.height <= 0.0f) return;
	float zoom     = camera.zoom > 0.0f ? camera.zoom : 1.0f;
	float radius   = ui::style_card_radius() / zoom;
	RLColor accent = theme::current().card_focus;
	ui::rounded_rect(r, radius, theme::with_alpha(accent, 40));
	ui::rounded_rect_lines(r, radius, card::screen_thickness(2.0f, zoom), accent);
}

fn void Project.draw_drop_target_label(&self, RLCamera2D camera, RLFont font)
{
	if (!self.drag_card) return;
	String text = "Move to project root";
	if (self.drag_drop_target >= 0 && self.drag_drop_target < (int)self.folders.len())
	{
		String path = (String)self.folders[self.drag_drop_target].path;
		String name = rl::get_file_name((ZString)path.ptr).str_view();
		if (name.len > 0) text = string::format(tmem, "Move to %s", name);
	}
	float size       = (float)ui::tpx(12);
	float pad        = ui::pxf(7.0f);
	float w          = ui::measure_text(font, text, size);
	RLVector2 screen = rl::get_world_to_screen2d(self.drag_world, camera);
	float x          = screen[0] + ui::pxf(14.0f);
	float y          = screen[1] + ui::pxf(18.0f);
	float sw         = (float)rl::get_screen_width();
	float sh         = (float)rl::get_screen_height();
	if (x + w + pad * 2.0f > sw) x = sw - w - pad * 2.0f;
	if (y + size + pad * 2.0f > sh) y = sh - size - pad * 2.0f;
	Rect bg  = { .x = x, .y = y, .width = w + pad * 2.0f, .height = size + pad * 2.0f };
	Theme* t = theme::current();
	ui::rounded_rect(bg, ui::row_radius(), t.panel_bg_alt);
	ui::rounded_rect_lines(bg, ui::row_radius(), 1.0f, t.panel_border);
	ui::text_draw(font, text, x + pad, y + pad, size, t.panel_text);
}

fn void Project.draw_marquee(&self, RLCamera2D camera)
{
	if (!self.marquee_active || !self.marquee_dragging) return;
	Rect box = self.marquee_rect();
	if (box.width <= 0.0f && box.height <= 0.0f) return;
	float radius     = camera.zoom > 0.0f ? ui::style_card_radius() / camera.zoom : ui::style_card_radius();
	float max_radius = math::min(box.width, box.height) * 0.5f;
	radius = math::min(radius, max_radius);
	ui::rounded_rect(box, radius, theme::with_alpha(theme::current().selection, 90));
	float thickness = card::screen_thickness(1.5f, camera.zoom);
	ui::rounded_rect_lines(box, radius, thickness, theme::current().focus_ring);
}
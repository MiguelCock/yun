module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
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
	rl::draw_line_ex({ r.x, view.y }, { r.x, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ r.x + r.width, view.y }, { r.x + r.width, view.y + view.height }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y }, { view.x + view.width, r.y }, thickness, guide);
	rl::draw_line_ex({ view.x, r.y + r.height }, { view.x + view.width, r.y + r.height }, thickness, guide);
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
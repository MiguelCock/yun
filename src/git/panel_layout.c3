module yun::git;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::canvas;
import yun::topbar;
import yun::ui;
fn float Panel.width(&self, Canvas* canvas)
{
	float limit = (float)rl::get_screen_width() * 0.6f;
	return math::max(ui::pxf(180.0f), math::min(ui::pxf(PANEL_WIDTH), limit));
}

fn Rect Panel.rect(&self, Canvas* canvas)
{
	float width  = self.width(canvas);
	float height = math::max(0.0f, (float)rl::get_screen_height() - canvas.top_inset - self.bottom_inset);
	float x      = topbar::position() == topbar::TopBarPosition.LEFT
		? topbar::thickness_for(topbar::TopBarPosition.LEFT)
		: 0.0f;
	return { .x = x, .y = canvas.top_inset, .width = width, .height = height };
}

fn bool Panel.contains_screen(&self, Canvas* canvas, RLVector2 point)
{
	return self.visible && ui::pointer_in(self.rect(canvas), point);
}

fn Rect Panel.branch_rect(&self, Canvas* canvas)
{
	Rect header = self.header_rect(canvas);
	return {
		.x = header.x,
		.y = header.y + header.height,
		.width = header.width,
		.height = ui::pxf(BRANCH_H),
	};
}

fn Rect Panel.remote_rect(&self, Canvas* canvas)
{
	Rect branch = self.branch_rect(canvas);
	return {
		.x = branch.x,
		.y = branch.y + branch.height,
		.width = branch.width,
		.height = ui::pxf(REMOTE_H),
	};
}

fn Rect Panel.header_rect(&self, Canvas* canvas)
{
	Rect panel = self.rect(canvas);
	return { .x = panel.x, .y = panel.y, .width = panel.width, .height = ui::pxf(HEADER_H) };
}

fn Rect Panel.commit_rect(&self, Canvas* canvas)
{
	Rect panel = self.rect(canvas);
	float h    = math::min(ui::pxf(COMMIT_H), panel.height);
	return { .x = panel.x, .y = panel.y + panel.height - h, .width = panel.width, .height = h };
}

fn Rect Panel.list_rect(&self, Canvas* canvas)
{
	Rect panel   = self.rect(canvas);
	Rect commit  = self.commit_rect(canvas);
	float top    = panel.y + ui::pxf(HEADER_H) + ui::pxf(BRANCH_H) + ui::pxf(REMOTE_H);
	float bottom = math::max(commit.y, top);
	return { .x = panel.x, .y = top, .width = panel.width, .height = bottom - top };
}

fn bool rect_contains(Rect rect, RLVector2 point)
{
	return ui::pointer_in(rect, point);
}

fn ui::ScrollList git_scroll_list(Rect bounds, int row_count, int scroll)
{
	float row_height = ui::pxf(ROW_H);
	bounds.height = math::max(bounds.height, row_height);
	return {
		.bounds = bounds,
		.row_height = row_height,
		.row_count = row_count,
		.scroll = scroll,
	};
}

fn Rect Panel.branch_modal_rect(&self, Canvas* canvas)
{
	Rect panel   = self.rect(canvas);
	float width  = panel.width - ui::pxf(24.0f);
	float height = math::clamp(panel.height - ui::pxf(80.0f), ui::pxf(180.0f), ui::pxf(380.0f));
	return {
		.x = panel.x + (panel.width - width) / 2.0f,
		.y = panel.y + (panel.height - height) / 2.0f,
		.width = width,
		.height = height,
	};
}

fn Rect Panel.branch_list_rect(&self, Canvas* canvas)
{
	Rect modal   = self.branch_modal_rect(canvas);
	float list_y = modal.y + ui::pxf(38.0f);
	float list_h = modal.height - ui::pxf(92.0f);
	return { .x = modal.x, .y = list_y, .width = modal.width, .height = list_h };
}

fn ui::ScrollList Panel.branch_scroll_list(&self, State* git, Canvas* canvas)
{
	return git_scroll_list(self.branch_list_rect(canvas), (int)git.branches.len(), self.branch_scroll);
}

fn int Panel.branch_visible_rows(&self, Canvas* canvas)
{
	return git_scroll_list(self.branch_list_rect(canvas), 0, 0).visible_rows();
}

fn void Panel.ensure_branch_visible(&self, State* git, Canvas* canvas)
{
	if (self.branch_selected < 0) return;
	ui::ScrollList list = self.branch_scroll_list(git, canvas);
	list.ensure_visible(self.branch_selected);
	self.branch_scroll = list.scroll;
}
module yun::git;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::canvas;
import yun::topbar;
import yun::ui;

fn float git_screen_width()
{
	float width = (float)rl::get_screen_width();
	return width > 0.0f ? width : 1280.0f;
}

fn float git_screen_height()
{
	float height = (float)rl::get_screen_height();
	return height > 0.0f ? height : 720.0f;
}

fn Rect git_overlay_rect()
{
	float screen_w = git_screen_width();
	float screen_h = git_screen_height();
	float width    = screen_w * 0.94f;
	float height   = screen_h * 0.9f;
	return {
		.x = (screen_w - width) / 2.0f,
		.y = (screen_h - height) / 2.0f,
		.width = width,
		.height = height,
	};
}

fn float Panel.width(&self, Canvas* canvas)
{
	(void)canvas;
	float limit = git_screen_width() * 0.6f;
	return math::max(ui::pxf(180.0f), math::min(ui::pxf(PANEL_WIDTH), limit));
}

fn Rect Panel.rect(&self, Canvas* canvas)
{
	float width  = self.width(canvas);
	float height = math::max(0.0f, git_screen_height() - canvas.top_inset - self.bottom_inset);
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

fn Rect git_refresh_button_rect(Rect header)
{
	return {
		.x = header.x + header.width - ui::pxf(64.0f),
		.y = header.y + ui::pxf(5.0f),
		.width = ui::pxf(56.0f),
		.height = ui::pxf(20.0f),
	};
}

fn Rect git_remote_button_rect(Rect remote, int index)
{
	float gap      = ui::pxf(4.0f);
	float button_w = (remote.width - ui::pxf(PAD) * 2.0f - gap * 3.0f) / 4.0f;
	float x        = remote.x + ui::pxf(PAD) + (float)index * (button_w + gap);
	return {
		.x = x,
		.y = remote.y + ui::pxf(2.0f),
		.width = button_w,
		.height = ui::pxf(21.0f),
	};
}

fn Rect git_commit_message_rect(Rect commit)
{
	return {
		.x = commit.x + ui::pxf(PAD),
		.y = commit.y + ui::pxf(6.0f),
		.width = commit.width - ui::pxf(PAD * 2.0f),
		.height = ui::pxf(46.0f),
	};
}

fn Rect git_commit_button_rect(Rect commit)
{
	float button_y = commit.y + ui::pxf(58.0f);
	float button_w = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(6.0f)) / 2.0f;
	return {
		.x = commit.x + ui::pxf(PAD),
		.y = button_y,
		.width = button_w,
		.height = ui::pxf(22.0f),
	};
}

fn Rect git_amend_button_rect(Rect commit)
{
	Rect button = git_commit_button_rect(commit);
	return {
		.x = button.x + button.width + ui::pxf(6.0f),
		.y = button.y,
		.width = button.width,
		.height = button.height,
	};
}

fn Rect git_stage_all_rect(Rect commit)
{
	float button_y = commit.y + ui::pxf(58.0f);
	float row2_y   = button_y + ui::pxf(28.0f);
	float third    = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(12.0f)) / 3.0f;
	return {
		.x = commit.x + ui::pxf(PAD),
		.y = row2_y,
		.width = third,
		.height = ui::pxf(22.0f),
	};
}

fn Rect git_unstage_all_rect(Rect commit)
{
	Rect stage = git_stage_all_rect(commit);
	return {
		.x = stage.x + stage.width + ui::pxf(6.0f),
		.y = stage.y,
		.width = stage.width,
		.height = stage.height,
	};
}

fn Rect git_commit_refresh_rect(Rect commit)
{
	Rect unstage = git_unstage_all_rect(commit);
	return {
		.x = unstage.x + unstage.width + ui::pxf(6.0f),
		.y = unstage.y,
		.width = unstage.width,
		.height = unstage.height,
	};
}

fn Rect git_error_banner_rect(Rect list)
{
	return {
		.x = list.x,
		.y = list.y + list.height - ui::pxf(20.0f),
		.width = list.width,
		.height = ui::pxf(20.0f),
	};
}

fn Rect git_confirm_modal_rect(Rect panel)
{
	return {
		.x = panel.x + panel.width / 2.0f - ui::pxf(150.0f),
		.y = panel.y + panel.height / 2.0f - ui::pxf(50.0f),
		.width = ui::pxf(300.0f),
		.height = ui::pxf(100.0f),
	};
}

fn Rect git_confirm_discard_rect(Rect modal)
{
	return {
		.x = modal.x + ui::pxf(16.0f),
		.y = modal.y + modal.height - ui::pxf(36.0f),
		.width = ui::pxf(110.0f),
		.height = ui::pxf(24.0f),
	};
}

fn Rect git_confirm_cancel_rect(Rect modal)
{
	Rect discard = git_confirm_discard_rect(modal);
	return {
		.x = modal.x + modal.width - ui::pxf(126.0f),
		.y = discard.y,
		.width = ui::pxf(110.0f),
		.height = ui::pxf(24.0f),
	};
}

fn Rect git_error_modal_rect(Rect panel)
{
	return {
		.x = panel.x + panel.width / 2.0f - ui::pxf(170.0f),
		.y = panel.y + panel.height / 2.0f - ui::pxf(90.0f),
		.width = ui::pxf(340.0f),
		.height = ui::pxf(180.0f),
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

fn Rect git_branch_create_rect(Rect modal)
{
	return {
		.x = modal.x + ui::pxf(14.0f),
		.y = modal.y + modal.height - ui::pxf(34.0f),
		.width = (modal.width - ui::pxf(36.0f)) / 2.0f,
		.height = ui::pxf(24.0f),
	};
}

fn Rect git_branch_cancel_rect(Rect modal)
{
	Rect create = git_branch_create_rect(modal);
	return {
		.x = create.x + create.width + ui::pxf(8.0f),
		.y = create.y,
		.width = create.width,
		.height = create.height,
	};
}

fn Rect git_branch_switch_rect(Rect modal)
{
	return git_branch_create_rect(modal);
}

fn Rect git_branch_new_rect(Rect modal)
{
	return git_branch_cancel_rect(modal);
}

fn Rect git_branch_field_rect(Rect modal)
{
	return {
		.x = modal.x + ui::pxf(14.0f),
		.y = modal.y + ui::pxf(54.0f),
		.width = modal.width - ui::pxf(28.0f),
		.height = ui::pxf(28.0f),
	};
}

fn Rect git_conflict_button_rect(Rect panel, int index)
{
	float button_y = panel.y + panel.height - ui::pxf(64.0f);
	float button_w = (panel.width - ui::pxf(48.0f)) / 3.0f;
	float x        = panel.x + ui::pxf(16.0f) + (float)index * (button_w + ui::pxf(8.0f));
	return { .x = x, .y = button_y, .width = button_w, .height = ui::pxf(26.0f) };
}

fn Rect git_conflict_abort_modal_rect(Rect panel)
{
	return {
		.x = panel.x + panel.width / 2.0f - ui::pxf(170.0f),
		.y = panel.y + panel.height / 2.0f - ui::pxf(55.0f),
		.width = ui::pxf(340.0f),
		.height = ui::pxf(110.0f),
	};
}
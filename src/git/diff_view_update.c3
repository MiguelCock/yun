module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::input;
import yun::ui;

fn bool DiffView.sync(&self, State* git)
{
	if (git.diff_revision == self.diff_seen) return false;
	self.diff_seen = git.diff_revision;
	if (!git.diff.valid) return false;
	if (git.diff.exit_code != 0 && git.diff.output.len == 0)
	{
		self.diff.destroy();
		self.diff.init(self.allocator);
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = git.diff.error.len > 0
			? git.diff.error.copy(self.allocator)
			: "Could not load diff.".copy(self.allocator);
		self.rows.clear();
		self.open = true;
		if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
		self.scroll = 0;
		self.h_scroll = 0.0f;
		if (self.path.len > 0) self.path.free(self.allocator);
		if (self.orig_path.len > 0) self.orig_path.free(self.allocator);
		self.path = git.diff.path.len > 0 ? git.diff.path.copy(self.allocator) : "";
		self.orig_path = "";
		if (self.rev.len > 0) self.rev.free(self.allocator);
		self.rev = git.diff.rev.len > 0 ? git.diff.rev.copy(self.allocator) : "";
		self.staged = git.diff.staged;
		return true;
	}
	self.diff.destroy();
	self.diff.init(self.allocator);
	self.diff.parse(git.diff.output);
	self.diff.truncated = git.diff.truncated;
	if (self.error.len > 0) self.error.free(self.allocator);
	self.error = "";
	if (self.path.len > 0) self.path.free(self.allocator);
	if (self.orig_path.len > 0) self.orig_path.free(self.allocator);
	if (self.rev.len > 0) self.rev.free(self.allocator);
	self.path = git.diff.path.len > 0 ? git.diff.path.copy(self.allocator) : "";
	self.orig_path = git.diff.orig_path.len > 0 ? git.diff.orig_path.copy(self.allocator) : "";
	self.rev = git.diff.rev.len > 0 ? git.diff.rev.copy(self.allocator) : "";
	self.staged = git.diff.staged;
	self.untracked = git.diff.untracked;
	self.selected_hunk = 0;
	self.open = true;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	self.scroll = 0;
	self.h_scroll = 0.0f;
	self.rebuild();
	return true;
}

fn Rect DiffView.rect(&self, Canvas* canvas)
{
	(void)canvas;
	return git_overlay_rect();
}

fn float DiffView.line_height(&self)
{
	return ui::tpxf(18.0f);
}

fn Rect DiffView.body_rect(&self, Canvas* canvas)
{
	Rect panel   = self.rect(canvas);
	float header = ui::pxf(38.0f);
	float footer = ui::pxf(38.0f);
	Rect body = {
		.x = panel.x,
		.y = panel.y + header,
		.width = panel.width,
		.height = panel.height - header - footer,
	};
	float line_h = self.line_height();
	if (body.height < line_h) body.height = line_h;
	return body;
}

fn int DiffView.visible_rows(&self, Canvas* canvas)
{
	return math::max(1, (int)(self.body_rect(canvas).height / self.line_height()));
}

fn void DiffView.ensure_visible(&self, Canvas* canvas)
{
	int visible = self.visible_rows(canvas);
	int max     = (int)self.rows.len() - visible;
	if (max < 0) max = 0;
	if (self.scroll > max) self.scroll = max;
	if (self.scroll < 0) self.scroll = 0;
}

fn int DiffView.hunk_row(&self, int hunk_index)
{
	for (sz i = 0; i < self.rows.len(); i++)
	{
		if (self.rows[i].header && self.rows[i].hunk_index == hunk_index) return (int)i;
	}
	return -1;
}

fn void DiffView.scroll_to_hunk(&self, Canvas* canvas)
{
	int row = self.hunk_row(self.selected_hunk);
	if (row < 0) return;
	int visible = self.visible_rows(canvas);
	if (row < self.scroll) self.scroll = row;
	if (row >= self.scroll + visible) self.scroll = row - visible / 2;
	self.ensure_visible(canvas);
}

fn void DiffView.request_patch(&self, State* git)
{
	if (self.patch_pending || self.untracked || self.rev.len > 0 || self.diff.hunks.len() == 0
		|| git.busy_or_refreshing()) return;
	if (self.selected_hunk < 0 || self.selected_hunk >= (int)self.diff.hunks.len()) return;
	String patch = build_hunk_patch(self.allocator, &self.diff, self.selected_hunk, self.path);
	if (patch.len == 0) return;
	self.patch_action_seen = git.action_revision;
	if (!git.apply_patch(patch, self.staged))
	{
		patch.free(self.allocator);
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = "Could not apply the hunk. Refresh the diff and retry.".copy(self.allocator);
		return;
	}
	patch.free(self.allocator);
	self.patch_pending = true;
}

fn void DiffView.sync_patch(&self, State* git)
{
	if (!self.patch_pending) return;
	if (git.action_revision == self.patch_action_seen) return;
	self.patch_pending = false;
	if (!git.action.success)
	{
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = git.action.error.len > 0
			? git.action.error.copy(self.allocator)
			: "Could not apply the hunk.".copy(self.allocator);
		return;
	}
	if (self.error.len > 0)
	{
		self.error.free(self.allocator);
		self.error = "";
	}
	if (!git.request_diff(self.path, self.orig_path, self.staged, self.untracked))
	{
		self.error = "Hunk applied. Reopen the diff to refresh.".copy(self.allocator);
	}
}

fn void DiffView.register_targets(&self, Canvas* canvas)
{
	ui::interaction_unregister_target_prefix("git.diff");
	Rect panel = self.rect(canvas);
	Rect body  = self.body_rect(canvas);
	ui::interaction_register_target(git_diff_panel_widget(), "git.diff", panel);
	ui::interaction_register_target(git_diff_body_widget(), "git.diff.body", body);
	if (self.rows.len() == 0) return;
	int visible  = self.visible_rows(canvas);
	int last     = math::min(self.scroll + visible, (int)self.rows.len());
	float line_h = self.line_height();
	for (int i = self.scroll; i < last; i++)
	{
		Rect row = {
			.x = body.x,
			.y = body.y + (float)(i - self.scroll) * line_h,
			.width = body.width,
			.height = line_h,
		};
		ui::interaction_register_target_indexed(git_diff_row_widget(i), "git.diff.row.", i, row);
	}
}

fn void DiffView.update(&self, State* git, Canvas* canvas, double now)
{
	(void)now;
	if (!self.open) return;
	self.close_requested = false;
	self.sync_patch(git);
	ui::interaction_push_layer(git_diff_panel_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close();
		git.clear_diff();
		git_consume_pointer_press();
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.mode = self.mode == DiffMode.INLINE ? DiffMode.SIDE_BY_SIDE : DiffMode.INLINE;
		self.rebuild();
	}
	if (input::key_pressed(rl::RLKeyboardKey.LEFT_BRACKET))
	{
		self.selected_hunk--;
		if (self.selected_hunk < 0) self.selected_hunk = 0;
		self.scroll_to_hunk(canvas);
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT_BRACKET))
	{
		self.selected_hunk++;
		if (self.selected_hunk >= (int)self.diff.hunks.len())
		{
			self.selected_hunk = (int)self.diff.hunks.len() - 1;
		}
		if (self.selected_hunk < 0) self.selected_hunk = 0;
		self.scroll_to_hunk(canvas);
	}
	if (input::key_pressed(rl::RLKeyboardKey.S) && !self.staged) self.request_patch(git);
	if (input::key_pressed(rl::RLKeyboardKey.U) && self.staged) self.request_patch(git);
	int visible = self.visible_rows(canvas);
	if (input::key_pressed(rl::RLKeyboardKey.UP)) self.scroll--;
	if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.scroll++;
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP)) self.scroll -= visible;
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN)) self.scroll += visible;
	if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.scroll = 0;
	if (input::key_pressed(rl::RLKeyboardKey.END)) self.scroll = (int)self.rows.len() - visible;
	if (input::key_pressed(rl::RLKeyboardKey.LEFT)) self.h_scroll -= ui::pxf(40.0f);
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT)) self.h_scroll += ui::pxf(40.0f);
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	bool consumed          = false;
	if (pointer_available)
	{
		Rect body   = self.body_rect(canvas);
		float wheel = ui::interaction_wheel_move();
		if (wheel != 0.0f)
		{
			ui::interaction_push_clip(body);
			if (ui::interaction_pointer_over(body))
			{
				if (input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT))
				{
					self.h_scroll -= wheel * ui::pxf(40.0f);
				}
				else
				{
					self.scroll -= (int)wheel * 3;
				}
				consumed = true;
			}
			ui::interaction_pop_clip();
		}
		if (ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT)) consumed = true;
		if (consumed && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
	}
	if (self.h_scroll < 0.0f) self.h_scroll = 0.0f;
	float char_w     = ui::measure_text_ex(ui::font(), "M", (float)ui::tpx(ui::TYPE_LABEL), 0.0f)[0];
	float max_scroll = (float)self.max_columns * char_w;
	if (self.h_scroll > max_scroll) self.h_scroll = max_scroll;
	self.ensure_visible(canvas);
	self.register_targets(canvas);
}
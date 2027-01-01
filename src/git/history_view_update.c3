module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::input;
import yun::ui;

fn void HistoryView.release_focus_targets(&self)
{
	git_release_focus_scope(&self.focus_capture);
	ui::interaction_unregister_target_prefix("git.history");
}

fn void HistoryView.close_view(&self)
{
	self.open = false;
	self.close_requested = true;
	self.release_focus_targets();
}

fn Rect HistoryView.list_rect(&self, Canvas* canvas)
{
	Rect panel   = self.rect(canvas);
	Rect header  = ui::panel_header_rect(panel, ui::pxf(42.0f));
	float list_w = panel.width * 0.46f;
	float body_y = panel.y + header.height;
	float body_h = panel.height - header.height - ui::pxf(34.0f);
	return { .x = panel.x, .y = body_y, .width = list_w, .height = body_h };
}

fn Rect HistoryView.details_rect(&self, Canvas* canvas)
{
	Rect panel = self.rect(canvas);
	Rect list  = self.list_rect(canvas);
	return {
		.x = list.x + list.width,
		.y = list.y,
		.width = panel.width - list.width,
		.height = list.height,
	};
}

fn Rect HistoryView.files_rect(&self, Canvas* canvas)
{
	Rect details  = self.details_rect(canvas);
	float files_y = details.y + ui::pxf(54.0f) + ui::pxf(20.0f);
	return {
		.x = details.x,
		.y = files_y,
		.width = details.width,
		.height = details.y + details.height - files_y,
	};
}

fn Rect HistoryView.commit_row_rect(&self, Canvas* canvas, int row)
{
	Rect list   = self.list_rect(canvas);
	float row_h = ui::pxf(34.0f);
	return {
		.x = list.x,
		.y = list.y + (float)(row - self.scroll) * row_h,
		.width = list.width,
		.height = row_h,
	};
}

fn Rect HistoryView.file_row_rect(&self, Canvas* canvas, int row)
{
	Rect files  = self.files_rect(canvas);
	float row_h = ui::pxf(21.0f);
	return {
		.x = files.x,
		.y = files.y + (float)(row - self.file_scroll) * row_h,
		.width = files.width,
		.height = row_h,
	};
}

fn void HistoryView.register_targets(&self, Canvas* canvas, State* git)
{
	ui::interaction_unregister_target_prefix("git.history");
	if (!self.open) return;
	Rect panel   = self.rect(canvas);
	Rect list    = self.list_rect(canvas);
	Rect details = self.details_rect(canvas);
	ui::interaction_register_target(git_history_panel_widget(), "git.history", panel);
	ui::interaction_register_target(git_history_commits_widget(), "git.history.commits", list);
	int visible = self.visible_commits(canvas);
	int last    = math::min(self.scroll + visible, (int)git.commits.len());
	for (int i = self.scroll; i < last; i++)
	{
		ui::interaction_register_target_indexed(
			git_history_commit_row_widget(i),
			"git.history.commit.",
			i,
			self.commit_row_rect(canvas, i)
		);
	}
	if (self.selected < 0 || self.selected >= (int)git.commits.len()) return;
	Rect files = self.files_rect(canvas);
	ui::interaction_register_target(git_history_files_widget(), "git.history.files", files);
	int visible_files = self.visible_files(canvas);
	int file_last     = math::min(self.file_scroll + visible_files, (int)git.commit_files.len());
	for (int i = self.file_scroll; i < file_last; i++)
	{
		ui::interaction_register_target_indexed(
			git_history_file_row_widget(i),
			"git.history.file.",
			i,
			self.file_row_rect(canvas, i)
		);
	}
}

fn int HistoryView.commit_slot_at(&self, Canvas* canvas, RLVector2 point)
{
	Rect list = self.list_rect(canvas);
	if (!ui::interaction_pointer_over(list) || !ui::interaction_point_in_clip(point)) return -1;
	float row_h = ui::pxf(34.0f);
	if (row_h <= 0.0f) return -1;
	int slot = (int)((point[1] - list.y) / row_h);
	if (slot < 0 || slot >= self.visible_commits(canvas)) return -1;
	return self.scroll + slot;
}

fn int HistoryView.file_slot_at(&self, Canvas* canvas, RLVector2 point)
{
	Rect files = self.files_rect(canvas);
	if (!ui::interaction_pointer_over(files) || !ui::interaction_point_in_clip(point)) return -1;
	float row_h = ui::pxf(21.0f);
	if (row_h <= 0.0f) return -1;
	int slot = (int)((point[1] - files.y) / row_h);
	if (slot < 0 || slot >= self.visible_files(canvas)) return -1;
	return self.file_scroll + slot;
}

fn void HistoryView.update(&self, State* git, Canvas* canvas, double now)
{
	if (!self.open) return;
	self.close_requested = false;
	self.sync(git);
	ui::interaction_push_layer(git_history_panel_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.close_view();
		git_consume_pointer_press();
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB)) self.file_focus = !self.file_focus;
	if (input::key_pressed(rl::RLKeyboardKey.R))
	{
		git.request_history(self.path);
		self.register_targets(canvas, git);
		return;
	}
	if (self.file_focus)
	{
		if (input::key_pressed(rl::RLKeyboardKey.UP)) self.file_selected--;
		if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.file_selected++;
		if (self.file_selected < 0) self.file_selected = 0;
		if (self.file_selected >= (int)git.commit_files.len())
		{
			self.file_selected = (int)git.commit_files.len() - 1;
		}
		int visible_files = self.visible_files(canvas);
		if (self.file_selected < self.file_scroll) self.file_scroll = self.file_selected;
		if (self.file_selected >= self.file_scroll + visible_files)
		{
			self.file_scroll = self.file_selected - visible_files + 1;
		}
		self.file_scroll = math::max(self.file_scroll, 0);
		if ((input::key_pressed(
			rl::RLKeyboardKey.ENTER
		) || input::key_pressed(
			rl::RLKeyboardKey.KP_ENTER
		)) && self.selected >= 0 && self.selected < (int)git.commits.len() && self.file_selected >= 0 && self.file_selected < (int)git.commit_files.len())
		{
			GitCommit* commit   = git.commits.get_ref(self.selected);
			GitCommitFile* file = git.commit_files.get_ref((sz)self.file_selected);
			(void)git.request_commit_diff(commit.hash, file.path, file.orig_path);
		}
	}
	else
	{
		if (input::key_pressed(rl::RLKeyboardKey.UP)) self.selected--;
		if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.selected++;
		if (self.selected < 0) self.selected = 0;
		if (self.selected >= (int)git.commits.len()) self.selected = (int)git.commits.len() - 1;
		if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP)) self.selected -= 10;
		if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN)) self.selected += 10;
		if (self.selected < 0) self.selected = 0;
		if (self.selected >= (int)git.commits.len()) self.selected = (int)git.commits.len() - 1;
		if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.selected = 0;
		if (input::key_pressed(rl::RLKeyboardKey.END)) self.selected = (int)git.commits.len() - 1;
		self.request_selected_files(git);
		int visible = self.visible_commits(canvas);
		if (self.selected < self.scroll) self.scroll = self.selected;
		if (self.selected >= self.scroll + visible) self.scroll = self.selected - visible + 1;
		self.scroll = math::max(self.scroll, 0);
	}
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	bool handled           = false;
	if (pointer_available)
	{
		RLVector2 mouse = ui::interaction_pointer();
		bool left       = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
		Rect list       = self.list_rect(canvas);
		Rect files      = self.files_rect(canvas);
		bool scrolled   = false;
		float wheel     = ui::interaction_wheel_move();
		if (wheel != 0.0f && ui::interaction_pointer_over(list))
		{
			ui::interaction_push_clip(list);
			if (ui::interaction_pointer_over(list))
			{
				int notches = (int)wheel;
				if (notches != 0)
				{
					self.scroll -= notches * 3;
					int visible = self.visible_commits(canvas);
					int max     = (int)git.commits.len() - visible;
					if (max < 0) max = 0;
					if (self.scroll < 0) self.scroll = 0;
					if (self.scroll > max) self.scroll = max;
					scrolled = true;
				}
			}
			ui::interaction_pop_clip();
		}
		if (!scrolled && wheel != 0.0f && self.selected >= 0 && self.selected < (int)git.commits.len()
			&& ui::interaction_pointer_over(
			files
		))
		{
			ui::interaction_push_clip(files);
			if (ui::interaction_pointer_over(files))
			{
				int notches = (int)wheel;
				if (notches != 0)
				{
					self.file_scroll -= notches * 3;
					int visible = self.visible_files(canvas);
					int max     = (int)git.commit_files.len() - visible;
					if (max < 0) max = 0;
					if (self.file_scroll < 0) self.file_scroll = 0;
					if (self.file_scroll > max) self.file_scroll = max;
					scrolled = true;
				}
			}
			ui::interaction_pop_clip();
		}
		ui::interaction_push_clip(list);
		int commit_hover = self.commit_slot_at(canvas, mouse);
		if (commit_hover >= 0 && commit_hover < (int)git.commits.len())
		{
			ui::interaction_hover_cursor(
				git_history_commit_row_widget(commit_hover),
				self.commit_row_rect(canvas, commit_hover),
				rl::RLMouseCursor.POINTING_HAND,
				5
			);
			if (left && ui::interaction_press(
				git_history_commit_row_widget(commit_hover),
				self.commit_row_rect(canvas, commit_hover)
			))
			{
				self.selected = commit_hover;
				self.file_focus = false;
				self.request_selected_files(git);
				handled = true;
			}
		}
		ui::interaction_pop_clip();
		if (!handled && self.selected >= 0 && self.selected < (int)git.commits.len())
		{
			ui::interaction_push_clip(files);
			int file_hover = self.file_slot_at(canvas, mouse);
			if (file_hover >= 0 && file_hover < (int)git.commit_files.len())
			{
				ui::interaction_hover_cursor(
					git_history_file_row_widget(file_hover),
					self.file_row_rect(canvas, file_hover),
					rl::RLMouseCursor.POINTING_HAND,
					5
				);
				if (left && ui::interaction_press(
					git_history_file_row_widget(file_hover),
					self.file_row_rect(canvas, file_hover)
				))
				{
					self.file_selected = file_hover;
					self.file_focus = true;
					int clicks = ui::interaction_click_count(git_history_file_row_widget(file_hover), mouse, now);
					if (clicks >= 2)
					{
						GitCommit* commit   = git.commits.get_ref(self.selected);
						GitCommitFile* file = git.commit_files.get_ref((sz)file_hover);
						(void)git.request_commit_diff(commit.hash, file.path, file.orig_path);
					}
					handled = true;
				}
			}
			ui::interaction_pop_clip();
		}
		if ((scrolled || handled || left) && !ui::interaction_pointer_consumed())
		{
			ui::interaction_consume_pointer();
		}
	}
	self.register_targets(canvas, git);
}
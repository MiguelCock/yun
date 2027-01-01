module yun::git;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::input;
import yun::ui;
fn bool Panel.update(&self, State* git, Canvas* canvas, double now, bool focused, bool editors_dirty)
{
	if (!self.visible) return false;
	self.focused = focused;
	self.editors_dirty = editors_dirty;
	self.focus_requested = false;
	self.leave_requested = false;
	self.sync_actions(git);
	if (self.rows_revision != git.status_revision)
	{
		self.rebuild(git);
		self.ensure_visible(canvas);
	}

	Rect panel      = self.rect(canvas);
	RLVector2 mouse = input::mouse_position();
	bool inside     = ui::pointer_in(panel, mouse);
	bool consumed   = inside;

	if (self.branch_open)
	{
		if (focused) self.handle_branch_key(git, canvas, now);
		if (self.branch_selected >= (int)git.branches.len())
		{
			self.branch_selected = (int)git.branches.len() - 1;
		}
		if (self.branch_selected < 0 && git.branches.len() > 0) self.branch_selected = 0;
		ui::ScrollList list_scroll = self.branch_scroll_list(git, canvas);
		list_scroll.clamp();
		self.branch_scroll = list_scroll.scroll;
		Rect modal = self.branch_modal_rect(canvas);
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			if (!ui::pointer_in(modal, mouse))
			{
				self.branch_open = false;
				self.branch_create = false;
				return true;
			}
			if (self.branch_create)
			{
				Rect create = {
					.x = modal.x + ui::pxf(14.0f),
					.y = modal.y + modal.height - ui::pxf(34.0f),
					.width = (modal.width - ui::pxf(36.0f)) / 2.0f,
					.height = ui::pxf(24.0f),
				};
				Rect cancel = {
					.x = create.x + create.width + ui::pxf(8.0f),
					.y = create.y,
					.width = create.width,
					.height = create.height,
				};
				if (ui::pointer_in(create, mouse)) self.create_branch_from_input(git);
				if (ui::pointer_in(cancel, mouse))
				{
					self.branch_create = false;
					self.branch_input_clear();
				}
				return true;
			}
			Rect list = self.branch_list_rect(canvas);
			if (ui::pointer_in(list, mouse))
			{
				int row = list_scroll.row_at(mouse);
				if (row >= 0) self.branch_selected = row;
				return true;
			}
			Rect switch_button = {
				.x = modal.x + ui::pxf(14.0f),
				.y = modal.y + modal.height - ui::pxf(34.0f),
				.width = (modal.width - ui::pxf(36.0f)) / 2.0f,
				.height = ui::pxf(24.0f),
			};
			Rect new_button = {
				.x = switch_button.x + switch_button.width + ui::pxf(8.0f),
				.y = switch_button.y,
				.width = switch_button.width,
				.height = switch_button.height,
			};
			if (ui::pointer_in(switch_button, mouse)) self.switch_selected_branch(git);
			if (ui::pointer_in(new_button, mouse))
			{
				self.branch_create = true;
				self.branch_input_clear();
			}
			return true;
		}
		return true;
	}

	if (self.error_open)
	{
		if (focused && rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE)) self.error_open = false;
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			Rect modal = {
				.x = panel.x + panel.width / 2.0f - ui::pxf(170.0f),
				.y = panel.y + panel.height / 2.0f - ui::pxf(90.0f),
				.width = ui::pxf(340.0f),
				.height = ui::pxf(180.0f),
			};
			if (!ui::pointer_in(modal, mouse)) self.error_open = false;
		}
		return true;
	}

	if (self.confirm_open)
	{
		if (focused) self.handle_confirm_key(git, now);
		if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
		{
			Rect modal = {
				.x = panel.x + panel.width / 2.0f - ui::pxf(150.0f),
				.y = panel.y + panel.height / 2.0f - ui::pxf(50.0f),
				.width = ui::pxf(300.0f),
				.height = ui::pxf(100.0f),
			};
			Rect discard = {
				.x = modal.x + ui::pxf(16.0f),
				.y = modal.y + modal.height - ui::pxf(36.0f),
				.width = ui::pxf(110.0f),
				.height = ui::pxf(24.0f),
			};
			Rect cancel = {
				.x = modal.x + modal.width - ui::pxf(126.0f),
				.y = discard.y,
				.width = ui::pxf(110.0f),
				.height = ui::pxf(24.0f),
			};
			if (ui::pointer_in(discard, mouse))
			{
				self.confirm_discard(git, now);
				return true;
			}
			if (ui::pointer_in(cancel, mouse))
			{
				self.confirm_open = false;
				self.confirm_row = -1;
				return true;
			}
		}
		return consumed;
	}

	if (focused)
	{
		if (self.commit_focus)
		{
			self.handle_commit_key(git);
			self.ensure_visible(canvas);
			return true;
		}
		self.handle_list_key(git, canvas, now);
		self.ensure_visible(canvas);
		if (self.leave_requested) return true;
	}

	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		self.focus_requested = true;
		Rect header = self.header_rect(canvas);
		Rect refresh = {
			.x = header.x + header.width - ui::pxf(64.0f),
			.y = header.y + ui::pxf(5.0f),
			.width = ui::pxf(56.0f),
			.height = ui::pxf(20.0f),
		};
		if (ui::pointer_in(refresh, mouse))
		{
			git.refresh_now(now);
			return true;
		}
		Rect branch = self.branch_rect(canvas);
		if (ui::pointer_in(branch, mouse))
		{
			self.open_branch_picker(git);
			return true;
		}
		Rect remote = self.remote_rect(canvas);
		if (ui::pointer_in(remote, mouse))
		{
			float gap         = ui::pxf(4.0f);
			float button_w    = (remote.width - ui::pxf(PAD) * 2.0f - gap * 3.0f) / 4.0f;
			float x           = remote.x + ui::pxf(PAD);
			Rect fetch_button = { .x = x, .y = remote.y + ui::pxf(2.0f), .width = button_w, .height = ui::pxf(21.0f) };
			x += button_w + gap;
			Rect pull_button = { .x = x, .y = fetch_button.y, .width = button_w, .height = fetch_button.height };
			x += button_w + gap;
			Rect push_button = { .x = x, .y = fetch_button.y, .width = button_w, .height = fetch_button.height };
			x += button_w + gap;
			Rect sync_button = { .x = x, .y = fetch_button.y, .width = button_w, .height = fetch_button.height };
			if (self.can_remote(git) && ui::pointer_in(fetch_button, mouse)) (void)git.fetch();
			if (self.can_pull(git) && ui::pointer_in(pull_button, mouse)) (void)git.pull();
			if (self.can_push(git) && ui::pointer_in(push_button, mouse))
			{
				(void)git.push(self.needs_publish(git));
			}
			if (self.can_pull(git) && ui::pointer_in(sync_button, mouse)) self.start_sync(git);
			return true;
		}
		Rect commit = self.commit_rect(canvas);
		Rect message = {
			.x = commit.x + ui::pxf(PAD),
			.y = commit.y + ui::pxf(6.0f),
			.width = commit.width - ui::pxf(PAD * 2.0f),
			.height = ui::pxf(46.0f),
		};
		if (ui::pointer_in(message, mouse))
		{
			self.commit_focus = true;
			return true;
		}
		float button_y = commit.y + ui::pxf(58.0f);
		float button_w = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(6.0f)) / 2.0f;
		Rect commit_button = {
			.x = commit.x + ui::pxf(PAD),
			.y = button_y,
			.width = button_w,
			.height = ui::pxf(22.0f),
		};
		Rect amend_button = {
			.x = commit_button.x + button_w + ui::pxf(6.0f),
			.y = button_y,
			.width = button_w,
			.height = ui::pxf(22.0f),
		};
		float row2_y = button_y + ui::pxf(28.0f);
		float third  = (commit.width - ui::pxf(PAD * 2.0f) - ui::pxf(12.0f)) / 3.0f;
		Rect stage_all = {
			.x = commit.x + ui::pxf(PAD),
			.y = row2_y,
			.width = third,
			.height = ui::pxf(22.0f),
		};
		Rect unstage_all = {
			.x = stage_all.x + third + ui::pxf(6.0f),
			.y = row2_y,
			.width = third,
			.height = ui::pxf(22.0f),
		};
		Rect refresh_button = {
			.x = unstage_all.x + third + ui::pxf(6.0f),
			.y = row2_y,
			.width = third,
			.height = ui::pxf(22.0f),
		};
		if (ui::pointer_in(commit_button, mouse))
		{
			self.commit(git);
			return true;
		}
		if (ui::pointer_in(amend_button, mouse))
		{
			self.amend(git);
			return true;
		}
		if (ui::pointer_in(stage_all, mouse))
		{
			self.stage_all(git, now, false);
			return true;
		}
		if (ui::pointer_in(unstage_all, mouse))
		{
			self.stage_all(git, now, true);
			return true;
		}
		if (ui::pointer_in(refresh_button, mouse))
		{
			git.refresh_now(now);
			return true;
		}

		Rect list = self.list_rect(canvas);
		if (git.error.kind != GitErrorKind.NONE && ui::pointer_in(
			{ .x = list.x, .y = list.y + list.height - ui::pxf(20.0f), .width = list.width, .height = ui::pxf(20.0f) },
			mouse
		))
		{
			self.error_open = true;
			return true;
		}
		if (ui::pointer_in(list, mouse))
		{
			int row = self.list_scroll(canvas).row_at(mouse);
			if (row >= 0 && row_is_file(self.rows[row].kind))
			{
				self.selected = row;
				self.commit_focus = false;
			}
			return true;
		}
		return true;
	}

	float wheel = input::mouse_wheel_move();
	if (inside && wheel != 0.0f)
	{
		Rect list = self.list_rect(canvas);
		if (ui::pointer_in(list, mouse))
		{
			ui::ScrollList list_scroll = self.list_scroll(canvas);
			(void)list_scroll.handle_wheel(mouse, wheel, SCROLL_LINES);
			self.scroll = list_scroll.scroll;
			return true;
		}
	}
	return consumed;
}
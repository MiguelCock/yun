module yun::git;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::input;
import yun::ui;

fn int git_scroll_row_at(ui::ScrollList list, RLVector2 point)
{
	if (!ui::interaction_point_in_clip(point)) return -1;
	return list.row_at(point);
}

fn bool git_hover_enabled(ui::WidgetId id, Rect rect, bool enabled)
{
	if (!enabled) return false;
	return ui::interaction_hover_cursor(id, rect, rl::RLMouseCursor.POINTING_HAND, 5);
}

fn bool git_hover_field(ui::WidgetId id, Rect rect)
{
	return ui::interaction_hover_cursor(id, rect, rl::RLMouseCursor.IBEAM, 4);
}

fn void git_consume_pointer_press()
{
	if (!ui::interaction_pointer_valid() || !ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT)) return;
	if (ui::interaction_pointer_consumed()) return;
	ui::interaction_consume_pointer();
}

fn void Panel.update_branch_modal(&self, State* git, Canvas* canvas, double now, bool focused)
{
	ui::interaction_push_layer(git_branch_modal_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	bool escaped = focused && input::key_pressed(rl::RLKeyboardKey.ESCAPE);
	if (focused) self.handle_branch_key(git, canvas, now);
	if (escaped)
	{
		git_consume_pointer_press();
		return;
	}
	if (!self.branch_open) return;
	if (self.consume_modal_semantic_actions(git, now)) return;
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	RLVector2 mouse        = ui::interaction_pointer();
	bool left_pressed      = pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (self.branch_selected >= (int)git.branches.len())
	{
		self.branch_selected = (int)git.branches.len() - 1;
	}
	if (self.branch_selected < 0 && git.branches.len() > 0) self.branch_selected = 0;
	ui::ScrollList list_scroll = self.branch_scroll_list(git, canvas);
	list_scroll.clamp();
	self.branch_scroll = list_scroll.scroll;
	Rect modal = self.branch_modal_rect(canvas);
	if (self.branch_create)
	{
		Rect field      = git_branch_field_rect(modal);
		Rect create     = git_branch_create_rect(modal);
		Rect cancel     = git_branch_cancel_rect(modal);
		bool can_create = self.branch_input_len > 0 && !git.busy_or_refreshing();
		if (!pointer_available) return;
		git_hover_field(git_branch_field_widget(), field);
		if (can_create) git_hover_enabled(git_branch_create_widget(), create, true);
		git_hover_enabled(git_branch_cancel_widget(), cancel, true);
		if (!left_pressed || ui::interaction_pointer_consumed()) return;
		if (!ui::interaction_pointer_over(modal))
		{
			ui::interaction_consume_pointer();
			self.close_branch_modal();
			self.branch_input_clear();
			return;
		}
		if (ui::interaction_press(git_branch_cancel_widget(), cancel))
		{
			self.branch_create = false;
			self.branch_input_clear();
			ui::interaction_focus_set(git_branch_modal_widget());
		}
		else if (can_create && ui::interaction_press(git_branch_create_widget(), create))
		{
			self.create_branch_from_input(git);
		}
		ui::interaction_consume_pointer();
		return;
	}
	if (!pointer_available) return;
	Rect list_rect     = self.branch_list_rect(canvas);
	Rect switch_button = git_branch_switch_rect(modal);
	Rect new_button    = git_branch_new_rect(modal);
	bool can_switch    = self.branch_selected >= 0 && self.branch_selected < (int)git.branches.len()
		&& !git.branches[self.branch_selected].current
		&& !git.busy;
	bool can_new       = !git.busy_or_refreshing();
	if (can_switch) git_hover_enabled(git_branch_switch_widget(), switch_button, true);
	if (can_new) git_hover_enabled(git_branch_new_widget(), new_button, true);
	ui::interaction_push_clip(list_rect);
	int hover_row = git_scroll_row_at(list_scroll, mouse);
	if (hover_row >= 0)
	{
		ui::interaction_hover_cursor(
			git_branch_row_widget(hover_row),
			list_scroll.row_rect(hover_row),
			rl::RLMouseCursor.POINTING_HAND,
			5
		);
	}
	ui::interaction_pop_clip();
	bool scrolled = false;
	float wheel   = ui::interaction_wheel_move();
	if (wheel != 0.0f)
	{
		ui::interaction_push_clip(list_rect);
		if (ui::interaction_pointer_over(list_rect))
		{
			int notches = (int)wheel;
			if (notches != 0)
			{
				list_scroll.scroll_by(-notches * SCROLL_LINES);
				self.branch_scroll = list_scroll.scroll;
				scrolled = true;
			}
		}
		ui::interaction_pop_clip();
		if (scrolled)
		{
			list_scroll = self.branch_scroll_list(git, canvas);
			list_scroll.clamp();
			self.branch_scroll = list_scroll.scroll;
			ui::interaction_push_clip(list_rect);
			hover_row = git_scroll_row_at(list_scroll, mouse);
			if (hover_row >= 0)
			{
				ui::interaction_hover_cursor(
					git_branch_row_widget(hover_row),
					list_scroll.row_rect(hover_row),
					rl::RLMouseCursor.POINTING_HAND,
					5
				);
			}
			ui::interaction_pop_clip();
		}
	}
	if (!left_pressed || ui::interaction_pointer_consumed())
	{
		if (scrolled && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
		return;
	}
	if (!ui::interaction_pointer_over(modal))
	{
		ui::interaction_consume_pointer();
		self.close_branch_modal();
		self.branch_input_clear();
		return;
	}
	ui::interaction_push_clip(list_rect);
	int row          = git_scroll_row_at(list_scroll, mouse);
	bool row_pressed = row >= 0 && ui::interaction_press(git_branch_row_widget(row), list_scroll.row_rect(row));
	ui::interaction_pop_clip();
	if (row_pressed)
	{
		self.branch_selected = row;
	}
	else if (can_switch && ui::interaction_press(git_branch_switch_widget(), switch_button))
	{
		self.switch_selected_branch(git);
	}
	else if (can_new && ui::interaction_press(git_branch_new_widget(), new_button))
	{
		self.branch_create = true;
		self.branch_input_clear();
		ui::interaction_focus_set(git_branch_field_widget());
	}
	ui::interaction_consume_pointer();
}

fn void Panel.update_error_modal(&self, State* git, Canvas* canvas, bool focused)
{
	ui::interaction_push_layer(git_error_modal_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	bool escaped = focused && input::key_pressed(rl::RLKeyboardKey.ESCAPE);
	if (escaped) self.close_error_modal();
	if (!self.error_open)
	{
		if (escaped) git_consume_pointer_press();
		return;
	}
	if (self.consume_error_semantic_action(git.error.message))
	{
		self.close_error_modal();
		return;
	}
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	if (!pointer_available) return;
	bool left_pressed = ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (!left_pressed || ui::interaction_pointer_consumed()) return;
	Rect panel = self.rect(canvas);
	Rect modal = git_error_modal_rect(panel);
	if (!ui::interaction_pointer_over(modal))
	{
		ui::interaction_consume_pointer();
		self.close_error_modal();
		return;
	}
	ui::interaction_consume_pointer();
}

fn void Panel.update_confirm_modal(&self, State* git, Canvas* canvas, double now, bool focused)
{
	ui::interaction_push_layer(git_confirm_modal_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	if (self.consume_modal_semantic_actions(git, now)) return;
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	bool left_pressed      = pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);
	if (focused) self.handle_confirm_key(git, now);
	if (!self.confirm_open)
	{
		git_consume_pointer_press();
		return;
	}
	if (!pointer_available) return;
	Rect panel   = self.rect(canvas);
	Rect modal   = git_confirm_modal_rect(panel);
	Rect discard = git_confirm_discard_rect(modal);
	Rect cancel  = git_confirm_cancel_rect(modal);
	git_hover_enabled(git_confirm_discard_widget(), discard, true);
	git_hover_enabled(git_confirm_cancel_widget(), cancel, true);
	if (!left_pressed || ui::interaction_pointer_consumed()) return;
	if (ui::interaction_press(git_confirm_discard_widget(), discard))
	{
		ui::interaction_consume_pointer();
		self.confirm_discard(git, now);
		return;
	}
	if (ui::interaction_press(git_confirm_cancel_widget(), cancel))
	{
		ui::interaction_consume_pointer();
		self.close_confirm_modal();
		self.confirm_row = -1;
		return;
	}
	ui::interaction_consume_pointer();
}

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
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	ui::interaction_push_layer(git_panel_widget(), (int)ui::InteractionLayer.DOCK);
	defer ui::interaction_pop_layer();
	if (self.branch_open)
	{
		self.update_branch_modal(git, canvas, now, focused);
		self.register_targets(git, canvas);
		return true;
	}
	if (self.error_open)
	{
		self.update_error_modal(git, canvas, focused);
		self.register_targets(git, canvas);
		return true;
	}
	if (self.confirm_open)
	{
		self.update_confirm_modal(git, canvas, now, focused);
		self.register_targets(git, canvas);
		return true;
	}
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	RLVector2 mouse        = ui::interaction_pointer();
	bool left_pressed      = pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT);

	Rect panel  = self.rect(canvas);
	bool inside = pointer_available && ui::interaction_pointer_over(panel);

	if (focused)
	{
		if (self.commit_focus)
		{
			self.handle_commit_key(git);
			self.ensure_visible(canvas);
			self.register_targets(git, canvas);
			return true;
		}
		self.handle_list_key(git, canvas, now);
		self.ensure_visible(canvas);
		if (self.leave_requested)
		{
			self.register_targets(git, canvas);
			return true;
		}
	}

	bool scrolled = false;
	bool handled  = false;
	if (pointer_available)
	{
		Rect header      = self.header_rect(canvas);
		Rect refresh     = git_refresh_button_rect(header);
		Rect branch      = self.branch_rect(canvas);
		Rect remote      = self.remote_rect(canvas);
		bool can_remote  = self.can_remote(git);
		bool can_pull    = self.can_pull(git);
		bool can_push    = self.can_push(git);
		Rect commit      = self.commit_rect(canvas);
		Rect message     = git_commit_message_rect(commit);
		Rect commit_b    = git_commit_button_rect(commit);
		Rect amend_b     = git_amend_button_rect(commit);
		Rect stage_all   = git_stage_all_rect(commit);
		Rect unstage_all = git_unstage_all_rect(commit);
		Rect refresh_b   = git_commit_refresh_rect(commit);
		bool can_commit  = self.can_commit(git);
		bool can_amend   = can_commit && git.has_status && !git.status.initial;
		bool can_stage   = count_paths(git, false) > 0;
		bool can_unstage = count_paths(git, true) > 0;
		Rect list        = self.list_rect(canvas);

		git_hover_enabled(git_header_refresh_widget(), refresh, true);
		git_hover_enabled(git_branch_widget(), branch, true);
		if (git.is_repo)
		{
			if (can_remote) git_hover_enabled(git_remote_button_widget(0), git_remote_button_rect(remote, 0), true);
			if (can_pull) git_hover_enabled(git_remote_button_widget(1), git_remote_button_rect(remote, 1), true);
			if (can_push) git_hover_enabled(git_remote_button_widget(2), git_remote_button_rect(remote, 2), true);
			if (can_pull) git_hover_enabled(git_remote_button_widget(3), git_remote_button_rect(remote, 3), true);
		}
		git_hover_field(git_commit_message_widget(), message);
		git_hover_enabled(git_commit_button_widget(), commit_b, can_commit);
		git_hover_enabled(git_amend_button_widget(), amend_b, can_amend);
		git_hover_enabled(git_stage_all_widget(), stage_all, can_stage);
		git_hover_enabled(git_unstage_all_widget(), unstage_all, can_unstage);
		git_hover_enabled(git_commit_refresh_widget(), refresh_b, true);

		float wheel = ui::interaction_wheel_move();
		if (wheel != 0.0f)
		{
			ui::interaction_push_clip(list);
			if (ui::interaction_pointer_over(list))
			{
				int notches = (int)wheel;
				if (notches != 0)
				{
					ui::ScrollList scroll = self.list_scroll(canvas);
					scroll.scroll_by(-notches * SCROLL_LINES);
					self.scroll = scroll.scroll;
					scrolled = true;
				}
			}
			ui::interaction_pop_clip();
		}
		ui::interaction_push_clip(list);
		ui::ScrollList list_scroll = self.list_scroll(canvas);
		int hover_row              = git_scroll_row_at(list_scroll, mouse);
		if (hover_row >= 0 && row_is_file(self.rows[hover_row].kind))
		{
			ui::interaction_hover_cursor(
				git_row_widget(hover_row),
				list_scroll.row_rect(hover_row),
				rl::RLMouseCursor.POINTING_HAND,
				5
			);
		}
		ui::interaction_pop_clip();

		if (left_pressed && !ui::interaction_pointer_consumed())
		{
			if (inside) self.focus_requested = true;
			if (ui::interaction_press(git_header_refresh_widget(), refresh))
			{
				git.refresh_now(now);
				handled = true;
			}
			else if (ui::interaction_press(git_branch_widget(), branch))
			{
				self.open_branch_picker(git);
				handled = true;
			}
			else if (git.is_repo && ui::interaction_pointer_over(remote))
			{
				if (can_remote && ui::interaction_press(git_remote_button_widget(0), git_remote_button_rect(remote, 0)))
				{
					(void)git.fetch();
					handled = true;
				}
				else if (can_pull && ui::interaction_press(
					git_remote_button_widget(1),
					git_remote_button_rect(remote, 1)
				))
				{
					(void)git.pull();
					handled = true;
				}
				else if (can_push && ui::interaction_press(
					git_remote_button_widget(2),
					git_remote_button_rect(remote, 2)
				))
				{
					(void)git.push(self.needs_publish(git));
					handled = true;
				}
				else if (can_pull && ui::interaction_press(
					git_remote_button_widget(3),
					git_remote_button_rect(remote, 3)
				))
				{
					self.start_sync(git);
					handled = true;
				}
			}
			else if (ui::interaction_press(git_commit_message_widget(), message))
			{
				self.commit_focus = true;
				ui::interaction_focus_set(git_commit_message_widget());
				handled = true;
			}
			else if (can_commit && ui::interaction_press(git_commit_button_widget(), commit_b))
			{
				self.commit(git);
				handled = true;
			}
			else if (can_amend && ui::interaction_press(git_amend_button_widget(), amend_b))
			{
				self.amend(git);
				handled = true;
			}
			else if (can_stage && ui::interaction_press(git_stage_all_widget(), stage_all))
			{
				self.stage_all(git, now, false);
				handled = true;
			}
			else if (can_unstage && ui::interaction_press(git_unstage_all_widget(), unstage_all))
			{
				self.stage_all(git, now, true);
				handled = true;
			}
			else if (ui::interaction_press(git_commit_refresh_widget(), refresh_b))
			{
				git.refresh_now(now);
				handled = true;
			}
			else if (git.error.kind != GitErrorKind.NONE && ui::interaction_press(
				git_error_banner_widget(),
				git_error_banner_rect(list)
			))
			{
				self.open_error_modal();
				handled = true;
			}
			else
			{
				ui::interaction_push_clip(list);
				ui::ScrollList scroll = self.list_scroll(canvas);
				int hit               = git_scroll_row_at(scroll, mouse);
				bool row_pressed      = false;
				if (hit >= 0 && row_is_file(self.rows[hit].kind))
				{
					row_pressed = ui::interaction_press(git_row_widget(hit), scroll.row_rect(hit));
				}
				ui::interaction_pop_clip();
				if (row_pressed)
				{
					self.selected = hit;
					self.commit_focus = false;
					ui::interaction_focus_set(git_row_widget(hit));
					handled = true;
				}
			}
			if (inside && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
		}
		if ((scrolled || handled) && !ui::interaction_pointer_consumed()) ui::interaction_consume_pointer();
	}
	self.register_targets(git, canvas);
	return inside || scrolled || handled;
}
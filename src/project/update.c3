module yun::project;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::card;
import yun::commands;
import yun::completion;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::lsp;
import yun::markdown;
import yun::ui;

fn void Project.update(
	&self,
	Canvas* canvas,
	keymap::Keymap* keymap,
	bool suppress_input,
	EditorMetrics metrics,
	bool pointer_blocked,
	bool* out_changed
)
{
	RLVector2 mouse = input::mouse_position();
	RLVector2 world = canvas.screen_to_world(mouse);
	if (!self.content_bounds_valid) self.ensure_folder_bounds();
	canvas.block_zoom = false;
	self.hover_card = pointer_blocked || self.marquee_active ? -1 : self.hit_test(world);

	float wheel = input::mouse_wheel_move();
	if (wheel != 0.0f && !pointer_blocked)
	{
		int wheel_hit = self.hit_test(world);
		if (wheel_hit >= 0 && self.cards[wheel_hit].open)
		{
			int index = wheel_hit;
			if (self.editing)
			{
				index = self.focus(wheel_hit);
			}
			else
			{
				self.select_card(wheel_hit);
			}
			editor::ensure_buffer(&self.cards[index], self.allocator);
			if (self.cards[index].preview && markdown::is_markdown_path((String)self.cards[index].path))
			{
				Rect area = editor::inner_rect(self.cards[index].rect, metrics);
				float height = markdown::view_content_height(
					self.cards[index].view,
					self.cards[index].buffer,
					area.width,
					metrics.char_width,
					metrics.font_size,
					metrics.line_height
				);
				float max = height - area.height;
				if (max < 0.0f) max = 0.0f;
				float value = self.cards[index].preview_scroll
					- wheel * metrics.line_height * (float)editor::settings().wheel_scroll_lines;
				if (value < 0.0f) value = 0.0f;
				if (value > max) value = max;
				self.cards[index].preview_scroll = value;
			}
			else if (self.cards[index].buffer)
			{
				editor::fold_sync_card(&self.cards[index], self.allocator);
				usz line_count = self.cards[index].buffer.line_count();
				Rect text = editor::text_rect(
					self.cards[index].rect,
					metrics,
					line_count,
					self.editor_bottom_reserve(index, metrics, self.editing)
				);
				float max   = editor::max_scroll(line_count, metrics, text.height, self.cards[index].folds);
				float value = self.cards[index].scroll
					- wheel * metrics.line_height * (float)editor::settings().wheel_scroll_lines;
				if (value < 0.0f) value = 0.0f;
				if (value > max) value = max;
				self.cards[index].scroll = value;
			}
			canvas.block_zoom = true;
		}
	}

	bool fold_gutter_clicked = false;
	if (input::mouse_button_pressed(
		rl::RLMouseButton.LEFT
	) && !pointer_blocked && self.editing && self.focused >= 0 && self.focused < (int)self.cards.len())
	{
		FileCard* focused = &self.cards[self.focused];
		if (focused.buffer && focused.open && !focused.preview)
		{
			editor::fold_sync_card(focused, self.allocator);
			float reserve = self.editor_bottom_reserve(self.focused, metrics, self.editing);
			if (editor::fold_toggle_gutter_point(focused, focused.rect, metrics, world, reserve))
			{
				fold_gutter_clicked = true;
				self.last_input_time = rl::get_time();
			}
		}
	}

	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT) && !pointer_blocked && !fold_gutter_clicked)
	{
		completion::completion_close();
		int card_hit        = self.hit_test(world);
		bool modifier_click = !self.editing && (shift_down() || ctrl_down());
		if (card_hit >= 0 && modifier_click)
		{
			self.selection_toggle(card_hit);
		}
		else if (card_hit >= 0)
		{
			int click_count    = self.register_click(rl::get_time(), world);
			bool double_click  = click_count >= 2;
			bool title_buttons = self.card_lod_at(card_hit, canvas.camera.zoom) == CardLodMode.DETAIL;
			editor::CardRegion region = editor::region_at(
				&self.cards[card_hit],
				world,
				metrics,
				canvas.camera,
				title_buttons
			);
			if (self.focus_card >= 0 && region != editor::CardRegion.BODY && region != editor::CardRegion.MAXIMIZE
				&& region != editor::CardRegion.PREVIEW)
			{
				region = editor::CardRegion.NONE;
			}
			if (region == editor::CardRegion.HANDLE)
			{
				int handle = self.cards[card_hit].resize_handle_at(world, canvas.camera);
				self.resizing = true;
				canvas.unfollow();
				if (self.editing)
				{
					self.resize_card = self.focus(card_hit);
				}
				else
				{
					self.select_card(card_hit);
					self.resize_card = card_hit;
				}
				self.resize_handle = handle;
				self.drag_world = world;
				self.resize_origin_world = world;
				self.resize_origin_rect = self.cards[self.resize_card].rect;
			}
			else if (region == editor::CardRegion.MAXIMIZE)
			{
				self.focus(card_hit);
				self.focus_toggle_requested = true;
			}
			else if (region == editor::CardRegion.MINIMIZE)
			{
				self.set_card_open(card_hit, !self.cards[card_hit].open);
			}
			else if (region == editor::CardRegion.PREVIEW)
			{
				self.toggle_preview(card_hit);
			}
			else if (region == editor::CardRegion.BODY && !self.editing)
			{
				self.select_card(card_hit);
			}
			else if (region == editor::CardRegion.BODY)
			{
				int previous_focused  = self.focused;
				bool extend_selection = shift_down() && card_hit == previous_focused;
				usz saved_anchor      = 0;
				if (extend_selection) saved_anchor = self.cards[card_hit].selection_anchor;
				int index      = self.focus(card_hit);
				FileCard* card = &self.cards[index];
				editor::ensure_buffer(card, self.allocator);
				editor::fold_sync_card(card, self.allocator);
				if (card.preview)
				{
					if (card.buffer && card.view)
					{
						Rect area     = editor::inner_rect(card.rect, metrics);
						float local_y = world[1] - area.y + card.preview_scroll;
						usz offset    = markdown::view_block_offset_at(card.view, local_y);
						if (offset > card.buffer.length()) offset = card.buffer.length();
						card.preview = false;
						card.cursor = offset;
						card.selection_anchor = offset;
						usz line = card.buffer.line_of(card.cursor);
						card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
						Rect text = editor::text_rect(
							card.rect,
							metrics,
							card.buffer.line_count(),
							self.editor_bottom_reserve(index, metrics, self.editing)
						);
						card.scroll = editor::scroll_to_reveal(
							card.buffer,
							metrics,
							text.height,
							card.cursor,
							card.scroll,
							card.folds
						);
						card.scroll_x = editor::scroll_x_to_reveal(
							card.buffer,
							metrics,
							text.width,
							card.cursor,
							card.scroll_x,
							lsp::lsp_inlay_hints_for((String)card.path)
						);
						if (card.history) card.history.break_coalescing();
						self.last_input_time = rl::get_time();
					}
					else
					{
						card.preview = false;
					}
				}
				else if (card.buffer)
				{
					Rect text = editor::text_rect(
						card.rect,
						metrics,
						card.buffer.line_count(),
						self.editor_bottom_reserve(index, metrics, self.editing)
					);
					if (!self.vim_bar_contains(index, metrics, world, self.editing))
					{
						RLVector2 local = {
							world[0] - text.x + metrics.padding_x,
							world[1] - text.y + metrics.padding_y,
						};
						usz offset = editor::offset_for_point(
							card.buffer,
							local[0],
							local[1],
							card.scroll,
							card.scroll_x,
							metrics,
							lsp::lsp_inlay_hints_for((String)card.path),
							card.folds
						);
						if (click_count >= 3)
						{
							self.select_editor_line(card, offset);
						}
						else if (click_count == 2)
						{
							self.select_editor_word(card, offset);
						}
						else if (extend_selection && index == previous_focused)
						{
							card.selection_anchor = saved_anchor;
							self.set_editor_caret(card, offset, true);
						}
						else
						{
							self.set_editor_caret(card, offset, false);
						}
						if (ctrl_down())
						{
							lsp::lsp_request_definition((String)card.path, card.buffer, offset);
						}
						if (!ctrl_down() && click_count == 1) self.selecting = true;
					}
				}
				else
				{
					if (!ctrl_down()) self.selecting = true;
				}
			}
			else if (region == editor::CardRegion.TITLE)
			{
				int index                = card_hit;
				bool collapse_on_release = false;
				if (self.editing)
				{
					index = self.focus(card_hit);
				}
				else if (!self.is_card_selected(card_hit))
				{
					self.select_card(card_hit);
				}
				else if (self.selection_count() > 1)
				{
					collapse_on_release = true;
				}
				FileCard* card = &self.cards[index];
				if (double_click) self.set_card_open(index, !card.open);
				self.begin_card_drag(index, world);
				self.drag_collapse_on_release = collapse_on_release;
				canvas.unfollow();
			}
		}
		else
		{
			int cluster_hit = self.cluster_hit(world);
			if (cluster_hit >= 0)
			{
				self.drag_cluster = true;
				self.drag_cluster_index = cluster_hit;
				canvas.unfollow();
				self.drag_cluster_title = self.cluster_title_hit(cluster_hit, world);
				self.cluster_moved = false;
				self.drag_world = world;
				self.drag_origin_world = world;
				self.drag_cluster_origin_bounds = self.cluster_visual_bounds(cluster_hit);
			}
			else if (!self.editing)
			{
				self.clear_selection_explicit();
			}
		}
	}

	if (self.selecting)
	{
		if (!self.editing || !input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			self.selecting = false;
		}
		else
		{
			FileCard* card = self.focused_card();
			if (card && card.buffer)
			{
				float dt = math::min(rl::get_frame_time(), canvas::MAX_FRAME_DT);
				if (dt <= 0.0f) dt = 1.0f / 60.0f;
				self.drag_editor_selection(card, metrics, world, dt);
			}
		}
	}

	if (self.drag_card)
	{
		if (!input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			self.finish_card_drag();
		}
		else
		{
			float step = self.grid_snap_step(canvas);
			self.update_card_drag(world, step);
		}
	}

	if (self.drag_cluster)
	{
		if (!input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			if (!self.cluster_moved)
			{
				self.select_folder(self.drag_cluster_index);
				if (self.drag_cluster_title) self.toggle_collapse(self.drag_cluster_index);
			}
			self.drag_cluster = false;
		}
		else
		{
			RLVector2 delta = { world[0] - self.drag_world[0], world[1] - self.drag_world[1] };
			if (math::abs(delta[0]) > 0.01f || math::abs(delta[1]) > 0.01f) self.cluster_moved = true;
			if (self.cluster_moved)
			{
				float step = self.grid_snap_step(canvas);
				if (step > 0.0f)
				{
					RLVector2 total = {
						world[0] - self.drag_origin_world[0],
						world[1] - self.drag_origin_world[1],
					};
					float target_x = canvas::snap_value(self.drag_cluster_origin_bounds.x + total[0], step);
					float target_y = canvas::snap_value(self.drag_cluster_origin_bounds.y + total[1], step);
					Rect current   = self.cluster_visual_bounds(self.drag_cluster_index);
					self.move_cluster(self.drag_cluster_index, { target_x - current.x, target_y - current.y });
				}
				else
				{
					self.move_cluster(self.drag_cluster_index, delta);
				}
				self.drag_world = world;
			}
		}
	}

	self.edge_pan_during_drag(canvas);

	if (self.resizing)
	{
		if (!input::mouse_button_down(rl::RLMouseButton.LEFT))
		{
			self.resizing = false;
		}
		else
		{
			Rect old_rect = self.cards[self.resize_card].rect;
			float min_w   = editor::min_card_width(metrics);
			float min_h   = editor::min_card_height(metrics);
			float step    = self.grid_snap_step(canvas);
			if (step > 0.0f)
			{
				RLVector2 total = {
					world[0] - self.resize_origin_world[0],
					world[1] - self.resize_origin_world[1],
				};
				self.cards[self.resize_card].rect = self.resize_origin_rect;
				self.cards[self.resize_card].resize_from(self.resize_handle, total, min_w, min_h);
				self.cards[self.resize_card].rect = card::snap_resize_rect(
					self.cards[self.resize_card].rect,
					self.resize_handle,
					step,
					min_w,
					min_h
				);
			}
			else
			{
				RLVector2 delta = { world[0] - self.drag_world[0], world[1] - self.drag_world[1] };
				self.cards[self.resize_card].resize_from(self.resize_handle, delta, min_w, min_h);
			}
			self.invalidate_bounds_after_geometry(self.resize_card, old_rect);
			self.drag_world = world;
		}
	}

	if (!pointer_blocked && !self.resizing && !self.marquee_active && !input::mouse_button_down(rl::RLMouseButton.LEFT))
	{
		int hover  = self.hit_test(world);
		int handle = self.focus_card < 0 && hover >= 0 ? self.cards[hover].resize_handle_at(world, canvas.camera) : -1;
		if (handle >= 0)
		{
			ui::request_cursor(cursor_for_handle(handle), 10);
		}
		else if (hover >= 0)
		{
			FileCard* card     = &self.cards[hover];
			bool title_buttons = self.card_lod_at(hover, canvas.camera.zoom) == CardLodMode.DETAIL;
			if (card.maximize_marker_hit(world, canvas.camera.zoom, title_buttons))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
				ui::tooltip_shortcut(
					self.focus_card >= 0 ? "Exit focus mode" : "Focus card",
					commands::command_def(commands::CommandId.TOGGLE_FOCUS_MODE).shortcut
				);
			}
			else if (card.preview_marker_hit(
				world,
				canvas.camera.zoom,
				title_buttons
			) && markdown::is_markdown_path((String)card.path))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
				ui::tooltip_shortcut(
					"Toggle Markdown preview",
					commands::command_def(commands::CommandId.TOGGLE_PREVIEW).shortcut
				);
			}
			else if (self.focus_card < 0 && card.minimize_marker_hit(world, canvas.camera.zoom, title_buttons))
			{
				ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
				ui::tooltip_shortcut(
					card.open ? "Collapse card" : "Expand card",
					commands::command_def(commands::CommandId.MINIMIZE_CARD).shortcut
				);
			}
		}
	}

	self.refresh_sleep(expand_rect(visible_world_rect(canvas.camera), DRAW_CULL_MARGIN), canvas.camera.zoom);
	self.poll_external(rl::get_time());
	self.handle_keyboard(keymap, suppress_input, metrics, out_changed);
	if (!self.content_bounds_valid) self.ensure_folder_bounds();
}

fn RLMouseCursor cursor_for_handle(int handle)
{
	if (handle == 0 || handle == 4) return rl::RLMouseCursor.RESIZE_NWSE;
	if (handle == 2 || handle == 6) return rl::RLMouseCursor.RESIZE_NESW;
	if (handle == 1 || handle == 5) return rl::RLMouseCursor.RESIZE_NS;
	if (handle == 3 || handle == 7) return rl::RLMouseCursor.RESIZE_EW;
	return rl::RLMouseCursor.DEFAULT;
}

fn void Project.refresh_sleep(&self, Rect visible, float zoom)
{
	int awake         = 0;
	int asleep        = 0;
	int visible_cards = 0;
	int hidden_cards  = 0;
	int culled_cards  = 0;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		bool in_area  = rect_intersects(self.cards[i].rect, visible);
		bool in_scope = self.card_visible((int)i);
		if (in_area)
		{
			if (in_scope)
			{
				visible_cards++;
			}
			else
			{
				hidden_cards++;
			}
		}
		else
		{
			culled_cards++;
		}
		if (!self.sleep_editors)
		{
			self.cards[i].sleeping = false;
			awake++;
			continue;
		}
		bool is_focused = (int)i == self.focused || (int)i == self.focus_card;
		bool big_enough = self.cards[i].rect.width * zoom >= CARD_MIN_DRAW_PX;
		bool on_screen  = in_scope && self.cards[i].open && big_enough && in_area;
		bool wake       = is_focused || on_screen;
		self.cards[i].sleeping = !wake;
		if (wake)
		{
			if (self.cards[i].buffer_unloaded)
			{
				self.cards[i].buffer_unloaded = false;
				if (self.cards[i].open && !self.cards[i].missing)
				{
					editor::ensure_buffer(&self.cards[i], self.allocator);
				}
			}
			awake++;
		}
		else
		{
			if (self.cards[i].buffer && !self.cards[i].dirty && !is_focused)
			{
				if (editor::unload_buffer(&self.cards[i], self.allocator))
				{
					self.cards[i].buffer_unloaded = true;
				}
			}
			asleep++;
		}
	}
	self.awake_count = awake;
	self.asleep_count = asleep;
	self.stat_visible_cards = visible_cards;
	self.stat_hidden_cards = hidden_cards;
	self.stat_culled_cards = culled_cards;
}

fn void Project.poll_external(&self, double now)
{
	if (!self.external_reload) return;
	if (self.pending_reload >= 0) return;
	if (now - self.last_poll < self.poll_seconds) return;
	self.last_poll = now;
	for (sz i = 0; i < self.cards.len(); i++)
	{
		FileCard* card = &self.cards[i];
		if (!card.buffer || card.missing || card.sleeping) continue;
		if (editor::file_changed(card))
		{
			self.pending_reload = (int)i;
			return;
		}
	}
}
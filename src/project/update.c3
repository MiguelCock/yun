module yun::project;

import raylib6::rl;
import std::collections::list;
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

const float MARQUEE_DRAG_THRESHOLD_PX = 4.0f;

fn bool is_double_click(double now, RLVector2 pos, double last_time, RLVector2 last_pos)
{
	double delta = now - last_time;
	if (delta < 0.0 || delta > DOUBLE_CLICK_SECONDS) return false;
	float dx = pos[0] - last_pos[0];
	float dy = pos[1] - last_pos[1];
	return dx * dx + dy * dy <= DOUBLE_CLICK_DIST * DOUBLE_CLICK_DIST;
}

fn bool Project.register_click(&self, double now, RLVector2 pos)
{
	bool double_click = is_double_click(now, pos, self.last_click_time, self.last_click_pos);
	self.last_click_time = now;
	self.last_click_pos = pos;
	return double_click;
}

fn int Project.hit_test(&self, RLVector2 world)
{
	if (self.focus_card >= 0)
	{
		int index = self.focus_card;
		if (index >= (int)self.cards.len()) return -1;
		return self.cards[index].contains(world) ? index : -1;
	}
	self.ensure_grid();
	bool stack      =  self.card_layout != CardLayout.GRID;
	bool focus_live =  self.editing || self.focus_card >= 0 || self.grabbing;
	int best        = -1;
	int best_rank   = -1;
	@pool()
	{
		List{int} candidates;
		candidates.init(tmem);
		self.grid.query_point(world, &candidates);
		for (sz i = 0; i < candidates.len(); i++)
		{
			int index = candidates[i];
			if (!self.card_visible(index)) continue;
			if (!self.cards[index].contains(world)) continue;
			int rank = 0;
			if (!stack && self.is_card_selected(index)) rank = 1;
			if (focus_live && index == self.focused) rank = 2;
			if (stack && self.grabbing && index == self.selected) rank = 3;
			if (self.drag_card && index == self.drag_index) rank = 4;
			if (self.resizing && index == self.resize_card) rank = 5;
			if (rank > best_rank || (rank == best_rank && index > best))
			{
				best = index;
				best_rank = rank;
			}
		}
	};
	return best;
}

fn void Project.begin_marquee(&self, RLVector2 world, float zoom)
{
	float z = zoom > 0.0f ? zoom : 1.0f;
	self.marquee_active = true;
	self.marquee_dragging = false;
	self.marquee_holding = true;
	self.marquee_start_world = world;
	self.marquee_end_world = world;
	self.marquee_threshold = MARQUEE_DRAG_THRESHOLD_PX / z;
}

fn void Project.update_marquee(&self, RLVector2 world)
{
	if (!self.marquee_active) return;
	self.marquee_end_world = world;
	if (self.marquee_dragging) return;
	float dx = world[0] - self.marquee_start_world[0];
	float dy = world[1] - self.marquee_start_world[1];
	if (dx * dx + dy * dy >= self.marquee_threshold * self.marquee_threshold) self.marquee_dragging = true;
}

fn Rect Project.marquee_rect(&self)
{
	float x1 = math::min(self.marquee_start_world[0], self.marquee_end_world[0]);
	float y1 = math::min(self.marquee_start_world[1], self.marquee_end_world[1]);
	float x2 = math::max(self.marquee_start_world[0], self.marquee_end_world[0]);
	float y2 = math::max(self.marquee_start_world[1], self.marquee_end_world[1]);
	return { .x = x1, .y = y1, .width = x2 - x1, .height = y2 - y1 };
}

fn void Project.cancel_marquee(&self)
{
	self.marquee_active = false;
	self.marquee_dragging = false;
	self.marquee_holding = false;
	self.marquee_start_world = { 0.0f, 0.0f };
	self.marquee_end_world = { 0.0f, 0.0f };
	self.marquee_threshold = 0.0f;
}

fn bool Project.finish_marquee(&self)
{
	if (!self.marquee_active) return false;
	bool dragged = self.marquee_dragging;
	Rect box     = self.marquee_rect();
	self.cancel_marquee();
	if (dragged) (void)self.select_cards_in_rect(box);
	return dragged;
}

fn void Project.begin_card_drag(&self, int index, RLVector2 world)
{
	if (index < 0 || index >= (int)self.cards.len()) return;
	self.drag_index = index;
	self.drag_card = true;
	self.drag_world = world;
	self.drag_origin_world = world;
	self.drag_origin_rect = self.cards[index].rect;
	self.drag_card_moved = false;
	self.drag_group.clear();
	if (self.selected >= 0 && self.selected < (int)self.cards.len())
	{
		self.drag_group.push({ .index = self.selected, .rect = self.cards[self.selected].rect });
	}
	for (sz i = 0; i < self.selection_group.len(); i++)
	{
		int other = self.selection_group[i];
		if (other < 0 || other >= (int)self.cards.len() || other == self.selected) continue;
		self.drag_group.push({ .index = other, .rect = self.cards[other].rect });
	}
	bool has_anchor = false;
	for (sz i = 0; i < self.drag_group.len(); i++)
	{
		if (self.drag_group[i].index == index)
		{
			has_anchor = true;
			break;
		}
	}
	if (!has_anchor) self.drag_group.push({ .index = index, .rect = self.cards[index].rect });
}

fn void Project.update_card_drag(&self, RLVector2 world, float step)
{
	if (self.drag_index < 0 || self.drag_index >= (int)self.cards.len())
	{
		self.drag_card = false;
		return;
	}
	if (self.drag_group.len() == 0)
	{
		self.drag_group.push({ .index = self.drag_index, .rect = self.drag_origin_rect });
	}
	if (step > 0.0f)
	{
		RLVector2 total = { world[0] - self.drag_origin_world[0], world[1] - self.drag_origin_world[1] };
		float target_x  = canvas::snap_value(self.drag_origin_rect.x + total[0], step);
		float target_y  = canvas::snap_value(self.drag_origin_rect.y + total[1], step);
		float delta_x   = target_x - self.drag_origin_rect.x;
		float delta_y   = target_y - self.drag_origin_rect.y;
		for (sz i = 0; i < self.drag_group.len(); i++)
		{
			int index = self.drag_group[i].index;
			if (index < 0 || index >= (int)self.cards.len()) continue;
			Rect origin   = self.drag_group[i].rect;
			Rect old_rect = self.cards[index].rect;
			float next_x  = origin.x + delta_x;
			float next_y  = origin.y + delta_y;
			if (next_x == old_rect.x && next_y == old_rect.y) continue;
			self.cards[index].rect.x = next_x;
			self.cards[index].rect.y = next_y;
			self.drag_card_moved = true;
			self.invalidate_bounds_after_geometry(index, old_rect);
		}
	}
	else
	{
		RLVector2 delta = { world[0] - self.drag_world[0], world[1] - self.drag_world[1] };
		if (delta[0] != 0.0f || delta[1] != 0.0f)
		{
			for (sz i = 0; i < self.drag_group.len(); i++)
			{
				int index = self.drag_group[i].index;
				if (index < 0 || index >= (int)self.cards.len()) continue;
				Rect old_rect = self.cards[index].rect;
				self.cards[index].move_by(delta);
				self.drag_card_moved = true;
				self.invalidate_bounds_after_geometry(index, old_rect);
			}
		}
	}
	self.drag_world = world;
}

fn bool Project.drop_active_selection(&self, int anchor)
{
	if (anchor < 0 || anchor >= (int)self.cards.len())
	{
		self.drop_failed = true;
		return false;
	}
	bool moved = true;
	if (self.drag_group.len() > 1)
	{
		int target = self.folder_at(self.cards[anchor].center());
		moved = self.move_selection_to_folder(target);
	}
	else
	{
		int current = self.folder_for((String)self.cards[anchor].path);
		int target  = self.folder_at(self.cards[anchor].center());
		if (target != current) moved = self.move_card_to_folder(anchor, target);
	}
	if (!moved) self.drop_failed = true;
	return moved;
}

fn bool Project.take_drop_failure(&self)
{
	bool failed = self.drop_failed;
	self.drop_failed = false;
	return failed;
}

fn void Project.end_card_drag(&self, bool moved)
{
	self.drag_card = false;
	int anchor = self.drag_index;
	if (moved) (void)self.drop_active_selection(anchor);
	self.drag_group.clear();
	self.drag_card_moved = false;
	self.drag_collapse_on_release = false;
}

fn void Project.finish_card_drag(&self)
{
	if (!self.drag_card) return;
	int anchor    = self.drag_index;
	bool moved    = self.drag_card_moved;
	bool collapse = self.drag_collapse_on_release;
	self.end_card_drag(moved);
	if (!moved && collapse && anchor >= 0 && anchor < (int)self.cards.len()) self.select_card(anchor);
}

fn void Project.edge_pan_during_drag(&self, Canvas* canvas)
{
	if (!self.drag_card && !self.drag_cluster) return;
	float dt = math::min(rl::get_frame_time(), canvas::MAX_FRAME_DT);
	RLVector2 delta = canvas::edge_pan_delta(
		input::mouse_position(),
		(float)rl::get_screen_width(),
		(float)rl::get_screen_height(),
		canvas.top_inset,
		canvas::EDGE_PAN_MARGIN,
		canvas::EDGE_PAN_SPEED,
		canvas.camera.zoom,
		dt,
		canvas.bottom_inset,
		canvas.left_inset,
		canvas.right_inset
	);
	canvas.target.target[0] += delta[0];
	canvas.target.target[1] += delta[1];
}

fn bool Project.pointer_over_ui(&self, RLVector2 world)
{
	return self.drag_card || self.drag_cluster || self.hit_test(world) >= 0 || self.cluster_hit(world) >= 0;
}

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
				usz line_count = self.cards[index].buffer.line_count();
				Rect text      = editor::text_rect(self.cards[index].rect, metrics, line_count);
				float max      = editor::max_scroll(line_count, metrics, text.height);
				float value    = self.cards[index].scroll
					- wheel * metrics.line_height * (float)editor::settings().wheel_scroll_lines;
				if (value < 0.0f) value = 0.0f;
				if (value > max) value = max;
				self.cards[index].scroll = value;
			}
			canvas.block_zoom = true;
		}
	}

	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT) && !pointer_blocked)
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
			bool double_click  = self.register_click(rl::get_time(), world);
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
				int index      = self.focus(card_hit);
				FileCard* card = &self.cards[index];
				editor::ensure_buffer(card, self.allocator);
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
						Rect text = editor::text_rect(card.rect, metrics, card.buffer.line_count());
						card.scroll = editor::scroll_to_reveal(
							card.buffer,
							metrics,
							text.height,
							card.cursor,
							card.scroll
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
					Rect text       = editor::text_rect(card.rect, metrics, card.buffer.line_count());
					RLVector2 local = { world[0] - text.x, world[1] - text.y };
					usz offset = editor::offset_for_point(
						card.buffer,
						local[0],
						local[1],
						card.scroll,
						card.scroll_x,
						metrics,
						lsp::lsp_inlay_hints_for((String)card.path)
					);
					if (double_click)
					{
						usz start = 0;
						usz end   = 0;
						editor::word_range(card.buffer, offset, &start, &end);
						card.selection_anchor = start;
						card.cursor = end;
					}
					else
					{
						card.cursor = offset;
						card.selection_anchor = offset;
					}
					usz line = card.buffer.line_of(card.cursor);
					card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
					if (card.history) card.history.break_coalescing();
					self.last_input_time = rl::get_time();
					if (ctrl_down())
					{
						lsp::lsp_request_definition((String)card.path, card.buffer, offset);
					}
					if (!ctrl_down()) self.selecting = true;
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
				Rect text       = editor::text_rect(card.rect, metrics, card.buffer.line_count());
				RLVector2 local = { world[0] - text.x, world[1] - text.y };
				card.cursor = editor::offset_for_point(
					card.buffer,
					local[0],
					local[1],
					card.scroll,
					card.scroll_x,
					metrics,
					lsp::lsp_inlay_hints_for((String)card.path)
				);
				usz line = card.buffer.line_of(card.cursor);
				card.preferred_column = editor::column_for_offset(card.buffer, line, card.cursor);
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
module yun::palette;

import std::collections::list;
import yun::commands;
import yun::mods;
import yun::ui;

const int QUERY_MAX        = 64;
const int ROW_HEIGHT       = 26;
const int PADDING          = 10;
const int PANEL_WIDTH      = 560;
const int MAX_VISIBLE_ROWS = 10;
const int TOP_MARGIN       = 24;

struct Palette
{
	bool open;
	char[QUERY_MAX + 1] query;
	int query_len;
	List{int} results;
	List{commands::CommandId} recent;
	Allocator allocator;
	int selected;
	int scroll;
	bool consumed;
	ui::HoldRepeat hold;
	ui::Motion motion;
	mods::Mods* mods;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn ui::WidgetId palette_field_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 1);
}

fn ui::WidgetId palette_row_widget(int index)
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 2000u + (uint)index);
}

fn void Palette.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.results.init(allocator);
	self.recent.init(allocator);
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.hold = ui::hold_repeat();
	self.mods = null;
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 2);
	self.focus_capture = 0;
}

fn void Palette.destroy(&self)
{
	if (self.open || self.focus_capture != 0) self.close();
	self.results.free();
	self.recent.free();
}

fn void Palette.show(&self)
{
	self.open = true;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll = 0;
	self.hold.stop();
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
}

fn void Palette.close(&self)
{
	self.open = false;
	self.hold.stop();
	ui::interaction_unregister_target_prefix("palette");
	if (self.focus_capture != 0)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
}

fn String Palette.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn bool Palette.append_codepoint(&self, int codepoint)
{
	return ui::field_text_append(&self.query[0], &self.query_len, QUERY_MAX, codepoint);
}

fn void Palette.backspace(&self)
{
	ui::field_text_backspace(&self.query[0], &self.query_len);
}

fn bool Palette.paste_text(&self, String text)
{
	return ui::field_text_paste(&self.query[0], &self.query_len, QUERY_MAX, text) > 0;
}

fn bool Palette.contains_result(&self, int id)
{
	return self.results.contains(id);
}

fn String Palette.label_of(&self, int id)
{
	if (id < 0)
	{
		int index = mods::palette_index(id);
		return self.mods != null ? self.mods.palette_label(index) : "";
	}
	return commands::command_def((commands::CommandId)id).label;
}

fn bool Palette.enabled_of(&self, int id, bool has_project, bool has_buffer)
{
	if (id < 0) return self.mods != null && self.mods.palette_available(mods::palette_index(id));
	return commands::command_enabled((commands::CommandId)id, has_project, has_buffer);
}

fn int Palette.score_of(&self, int id, String query)
{
	usz[QUERY_MAX] positions;
	return commands::fuzzy_match(self.label_of(id), query, positions[0:QUERY_MAX]);
}

fn void Palette.clamp_scroll(&self)
{
	ui::ScrollList list = {
		.bounds = { .height = (float)MAX_VISIBLE_ROWS },
		.row_height = 1.0f,
		.row_count = (int)self.results.len(),
		.scroll = self.scroll,
	};
	list.ensure_visible(self.selected);
	self.scroll = list.scroll;
}

fn void Palette.filter(&self)
{
	self.results.clear();
	String query = self.query_view();

	if (query.len == 0)
	{
		for (sz i = 0; i < self.recent.len(); i++)
		{
			self.results.push((int)self.recent[i]);
		}
		for (usz i = 0; i < commands::command_count(); i++)
		{
			int id = (int)i;
			if (!self.contains_result(id)) self.results.push(id);
		}
		if (self.mods != null)
		{
			for (int i = 0; i < self.mods.palette_count(); i++)
			{
				if (!self.mods.palette_available(i)) continue;
				self.results.push(mods::palette_encoded(i));
			}
		}
	}
	else
	{
		for (usz i = 0; i < commands::command_count(); i++)
		{
			int id    = (int)i;
			int score = self.score_of(id, query);
			if (score < 0) continue;
			sz insert = (sz)self.results.len();
			for (sz j = 0; j < self.results.len(); j++)
			{
				if (score > self.score_of(self.results[j], query))
				{
					insert = j;
					break;
				}
			}
			self.results.insert_at(insert, id);
		}
		if (self.mods != null)
		{
			for (int i = 0; i < self.mods.palette_count(); i++)
			{
				if (!self.mods.palette_available(i)) continue;
				int id    = mods::palette_encoded(i);
				int score = self.score_of(id, query);
				if (score < 0) continue;
				sz insert = (sz)self.results.len();
				for (sz j = 0; j < self.results.len(); j++)
				{
					if (score > self.score_of(self.results[j], query))
					{
						insert = j;
						break;
					}
				}
				self.results.insert_at(insert, id);
			}
		}
	}

	if (self.selected >= (int)self.results.len()) self.selected = (int)self.results.len() - 1;
	if (self.selected < 0) self.selected = 0;
	self.clamp_scroll();
}

fn void Palette.move_selection(&self, int delta)
{
	int rows = (int)self.results.len();
	if (rows == 0) return;
	self.selected += delta;
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= rows) self.selected = rows - 1;
	self.clamp_scroll();
}

fn int Palette.selected_command(&self)
{
	if (self.selected < 0 || self.selected >= (int)self.results.len()) return -1;
	return (int)self.results[self.selected];
}

fn void Palette.record(&self, commands::CommandId id)
{
	for (sz i = 0; i < self.recent.len(); i++)
	{
		if (self.recent[i] == id)
		{
			self.recent.remove_at(i);
			break;
		}
	}
	self.recent.insert_at(0, id);
	while (self.recent.len() > (sz)commands::command_count())
	{
		self.recent.remove_at(self.recent.len() - 1);
	}
}
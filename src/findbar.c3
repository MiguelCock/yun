module yun::findbar;

import raylib6::rl;
import std::collections::list;
import std::math;
import yun::card;
import yun::commands;
import yun::editor;
import yun::lsp;
import yun::find;
import yun::input;
import yun::keymap;
import yun::text;
import yun::theme;
import yun::ui;
import yun::vim;

const int FIELD_MAX  = 64;
const int BAR_HEIGHT = 34;
const int ROW_HEIGHT = 24;
const int PADDING    = 6;

struct FindBar
{
	bool open;
	char[FIELD_MAX + 1] query;
	int query_len;
	char[FIELD_MAX + 1] replacement;
	int replace_len;
	find::FindField field;
	bool case_sensitive;
	bool whole_word;
	int current;
	int total;
	bool capped;
	bool needs_search;
	bool backward;
	bool vim_search;
	List{usz} starts;
	Allocator allocator;
	bool consumed;
	usz origin;
	char[FIELD_MAX + 1] saved_query;
	int saved_query_len;
	bool saved_backward;
}

fn void FindBar.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.starts.init(allocator);
	self.open = false;
	self.query_len = 0;
	self.query[0] = 0;
	self.replace_len = 0;
	self.replacement[0] = 0;
	self.field = find::FindField.QUERY;
	self.case_sensitive = false;
	self.whole_word = false;
	self.current = 0;
	self.total = 0;
	self.capped = false;
	self.needs_search = false;
	self.backward = false;
	self.vim_search = false;
	self.consumed = false;
	self.origin = 0;
	self.saved_query_len = 0;
	self.saved_query[0] = 0;
	self.saved_backward = false;
}

fn void FindBar.destroy(&self)
{
	self.starts.free();
}

fn void FindBar.open_for(&self, find::FindField field)
{
	self.open = true;
	self.field = field;
	self.needs_search = true;
	self.backward = false;
	self.vim_search = false;
}

fn void FindBar.open_for_direction(&self, find::FindField field, bool backward)
{
	self.saved_query_len = self.query_len;
	for (int i = 0; i <= self.query_len; i++) self.saved_query[i] = self.query[i];
	self.saved_backward = self.backward;
	self.open = true;
	self.field = field;
	self.needs_search = true;
	self.backward = backward;
	self.vim_search = true;
}

fn void FindBar.cancel_vim_search(&self)
{
	for (int i = 0; i < self.saved_query_len; i++) self.query[i] = self.saved_query[i];
	self.query_len = self.saved_query_len;
	self.query[self.query_len] = 0;
	self.backward = self.saved_backward;
	self.close();
}

fn void FindBar.close(&self)
{
	self.open = false;
	self.starts.clear();
	self.total = 0;
	self.current = 0;
}

fn String FindBar.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn String FindBar.replace_view(&self)
{
	return (String)self.replacement[0:self.replace_len];
}

fn bool FindBar.append_codepoint(&self, int codepoint)
{
	if (self.field == find::FindField.QUERY)
	{
		if (!ui::field_text_append(&self.query[0], &self.query_len, FIELD_MAX, codepoint)) return false;
		self.needs_search = true;
	}
	else
	{
		if (!ui::field_text_append(&self.replacement[0], &self.replace_len, FIELD_MAX, codepoint)) return false;
	}
	return true;
}

fn void FindBar.backspace(&self)
{
	if (self.field == find::FindField.QUERY)
	{
		int before = self.query_len;
		ui::field_text_backspace(&self.query[0], &self.query_len);
		if (self.query_len != before) self.needs_search = true;
	}
	else
	{
		ui::field_text_backspace(&self.replacement[0], &self.replace_len);
	}
}

fn bool FindBar.paste_text(&self, String text)
{
	if (self.field == find::FindField.QUERY)
	{
		int before = self.query_len;
		(void)ui::field_text_paste(&self.query[0], &self.query_len, FIELD_MAX, text);
		if (self.query_len == before) return false;
		self.needs_search = true;
		return true;
	}
	int before = self.replace_len;
	(void)ui::field_text_paste(&self.replacement[0], &self.replace_len, FIELD_MAX, text);
	return self.replace_len != before;
}

fn void FindBar.cycle_field(&self)
{
	self.field = self.field == find::FindField.QUERY ? find::FindField.REPLACE : find::FindField.QUERY;
}

fn void FindBar.research(&self, PieceTable* table)
{
	usz count = find::collect_matches(
		table,
		self.query_view(),
		self.case_sensitive,
		self.whole_word,
		find::MATCH_COUNT_CAP,
		&self.starts
	);
	self.total = (int)count;
	self.capped = count >= find::MATCH_COUNT_CAP;
	self.current = self.backward && self.total > 0 ? self.total - 1 : 0;
	if (self.vim_search && self.total > 0)
	{
		if (self.backward)
		{
			for (int i = self.total - 1; i >= 0; i--)
			{
				if (self.starts[(sz)i] < self.origin)
				{
					self.current = i;
					break;
				}
			}
		}
		else
		{
			for (int i = 0; i < self.total; i++)
			{
				if (self.starts[(sz)i] >= self.origin)
				{
					self.current = i;
					break;
				}
			}
		}
	}
	self.needs_search = false;
}

fn bool FindBar.repeat(&self, PieceTable* table, usz cursor, bool opposite, usz* out_start)
{
	if (self.query_len == 0) return false;
	bool backward = self.backward ^ opposite;
	usz start     = 0;
	if (backward)
	{
		if (!find::prev_match(table, cursor, self.query_view(), self.case_sensitive, self.whole_word, &start))
		{
			return false;
		}
	}
	else
	{
		usz from = cursor < table.length() ? cursor + 1 : cursor;
		if (!find::next_match(table, from, self.query_view(), self.case_sensitive, self.whole_word, &start))
		{
			return false;
		}
	}
	*out_start = start;
	return true;
}

fn usz FindBar.current_start(&self)
{
	if (self.current < 0 || self.current >= (int)self.starts.len()) return 0;
	return self.starts[self.current];
}

fn bool FindBar.move_next(&self)
{
	if (self.total == 0) return false;
	self.current++;
	if (self.current >= self.total) self.current = 0;
	return true;
}

fn bool FindBar.move_prev(&self)
{
	if (self.total == 0) return false;
	self.current--;
	if (self.current < 0) self.current = self.total - 1;
	return true;
}

fn void FindBar.mark_dirty(&self)
{
	self.needs_search = true;
}

fn void remap_find_position(usz* position, usz start, usz old_len, usz new_len)
{
	usz pos = *position;
	if (pos <= start) return;
	if (pos < start + old_len)
	{
		*position = start + new_len;
		return;
	}
	*position = pos - old_len + new_len;
}

fn bool FindBar.replace_current(
	&self,
	PieceTable* table,
	History* history,
	double now,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null
)
{
	if (self.total == 0 || self.needs_search) return false;
	usz start       =  self.current_start();
	usz query_len   =  self.query_view().len;
	usz replace_len =  self.replace_view().len;
	sz history_mark = -1;
	if (vim_state) history_mark = vim_state.begin_external_history_edit(history);
	find::replace_at(table, history, start, query_len, self.replace_view(), now);
	if (vim_state) vim_state.end_external_history_edit(history, history_mark);
	if (cursor) remap_find_position(cursor, start, query_len, replace_len);
	if (selection_anchor) remap_find_position(selection_anchor, start, query_len, replace_len);
	self.needs_search = true;
	return true;
}

fn usz FindBar.replace_all(
	&self,
	PieceTable* table,
	History* history,
	double now,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null
)
{
	if (self.query_len == 0) return 0;
	List{usz} matches;
	matches.init(self.allocator);
	defer matches.free();
	(void)find::collect_matches(
		table,
		self.query_view(),
		self.case_sensitive,
		self.whole_word,
		find::MATCH_COUNT_CAP,
		&matches
	);
	usz query_len   =  self.query_view().len;
	usz replace_len =  self.replace_view().len;
	sz history_mark = -1;
	if (vim_state && matches.len() > 0) history_mark = vim_state.begin_external_history_edit(history);
	history.break_coalescing();
	for (sz i = matches.len(); i > 0; i--)
	{
		usz start = matches[i - 1];
		(void)history.replace(table, start, query_len, self.replace_view(), now);
		if (cursor) remap_find_position(cursor, start, query_len, replace_len);
		if (selection_anchor) remap_find_position(selection_anchor, start, query_len, replace_len);
	}
	if (vim_state && matches.len() > 0) vim_state.end_external_history_edit(history, history_mark);
	self.needs_search = true;
	return (usz)matches.len();
}

fn Rect FindBar.bar_rect(&self, Rect card_rect, EditorMetrics metrics)
{
	(void)metrics;
	return {
		.x = card_rect.x + 1.0f,
		.y = card_rect.y + 1.0f,
		.width = card_rect.width - 2.0f,
		.height = (float)ui::px(BAR_HEIGHT),
	};
}

fn int FindBar.update(
	&self,
	keymap::Keymap* keymap,
	PieceTable* table,
	History* history,
	bool content_changed,
	usz* out_reveal,
	bool* out_replaced,
	bool* out_jumped,
	usz* cursor = null,
	usz* selection_anchor = null,
	vim::State* vim_state = null
)
{
	*out_reveal = 0;
	*out_replaced = false;
	*out_jumped = false;
	if (!self.open) return 0;
	self.consumed = false;
	if (content_changed) self.needs_search = true;

	bool ctrl  = input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
	double now = rl::get_time();

	if (keymap.pressed((int)commands::CommandId.OVERLAY_CLOSE, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.vim_search)
		{
			self.cancel_vim_search();
		}
		else
		{
			self.close();
		}
		return -1;
	}
	if (self.vim_search && (input::key_pressed(
		rl::RLKeyboardKey.ENTER
	) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER)))
	{
		self.consumed = true;
		if (self.needs_search) self.research(table);
		if (self.query_len > 0 && self.total > 0)
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
		self.close();
		return 1;
	}
	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_CYCLE_FIELD, commands::CTX_FIND))
	{
		self.consumed = true;
		self.cycle_field();
	}

	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_REPLACE, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.replace_current(table, history, now, cursor, selection_anchor, vim_state))
		{
			self.needs_search = true;
			*out_replaced = true;
		}
	}
	if (!self.vim_search && keymap.pressed((int)commands::CommandId.FIND_REPLACE_ALL, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.replace_all(table, history, now, cursor, selection_anchor, vim_state) > 0) *out_replaced = true;
	}
	if (keymap.pressed((int)commands::CommandId.FIND_PREV, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.move_prev())
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
	}
	if (keymap.pressed((int)commands::CommandId.FIND_NEXT, commands::CTX_FIND))
	{
		self.consumed = true;
		if (self.move_next())
		{
			*out_reveal = self.current_start();
			*out_jumped = true;
		}
	}

	if (input::key_pressed(rl::RLKeyboardKey.BACKSPACE) || input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE))
	{
		self.backspace();
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		self.consumed = true;
		ZString clip = rl::get_clipboard_text();
		if (clip) (void)self.paste_text(clip.str_view());
		while (input::char_pressed() != 0)
		{
		}
	}
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			self.append_codepoint(codepoint);
			codepoint = input::char_pressed();
		}
	}

	if (self.needs_search) self.research(table);
	if (*out_reveal == 0 && self.total > 0) *out_reveal = self.current_start();
	return 1;
}

fn void draw_field(RLFont font, Rect field, String text, bool active, RLCamera2D* camera)
{
	ui::TextFieldStyle style = ui::text_field_style();
	style.padding_x = (float)ui::px(4);
	style.padding_y = (float)ui::px(3);
	ui::text_field_draw(
		font,
		field,
		{
			.text = text,
			.placeholder = "",
			.caret = text.len,
			.scroll = 0.0f,
			.active = active,
		},
		(float)ui::tpx(15),
		ui::control_state_from({ .focused = active }),
		style,
		camera
	);
}

fn void draw_chip(RLFont font, Rect chip, String label, bool toggled)
{
	ui::ChipStyle style = ui::chip_style();
	style.padding_x = 0.0f;
	ui::chip_draw(font, chip, label, (float)ui::tpx(13), ui::control_state_from({ .toggled = toggled }), style);
}

fn void FindBar.draw_matches(
	&self,
	Rect card_rect,
	PieceTable* table,
	float scroll_y,
	float scroll_x,
	EditorMetrics metrics,
	RLCamera2D camera,
	lsp::InlayHint[] hints,
	float bottom_reserve = 0.0f,
	FoldSet* folds = null
)
{
	if (!self.open || self.total == 0) return;
	Rect text = editor::text_rect(card_rect, metrics, table.line_count(), bottom_reserve);
	editor::draw_matches(
		table,
		text,
		scroll_y,
		scroll_x,
		metrics,
		camera,
		self.starts.entries[0:self.starts.len()],
		(usz)self.total,
		self.query_view().len,
		(usz)self.current,
		hints,
		theme::current().editor_match,
		theme::current().editor_match_current,
		folds
	);
}

fn void FindBar.draw(&self, Rect card_rect, EditorMetrics metrics, RLFont font, RLCamera2D camera)
{
	if (!self.open) return;
	if (self.vim_search) return;

	Rect bar                 = self.bar_rect(card_rect, metrics);
	ui::PanelStyle bar_style = ui::panel_style();
	bar_style.radius = 0.0f;
	ui::panel_header_draw(font, bar, "", (float)ui::tpx(13), bar_style);

	float x      = bar.x + (float)ui::px(PADDING);
	float y      = bar.y + (float)ui::px(PADDING) - (float)ui::px(2);
	float height = (float)ui::px(ROW_HEIGHT);

	Rect query_field = { .x = x, .y = y, .width = (float)ui::px(150), .height = height };
	draw_field(font, query_field, self.query_view(), self.field == find::FindField.QUERY, &camera);
	x += query_field.width + (float)ui::px(6);

	Rect replace_field = { .x = x, .y = y, .width = (float)ui::px(150), .height = height };
	draw_field(font, replace_field, self.replace_view(), self.field == find::FindField.REPLACE, &camera);
	x += replace_field.width + (float)ui::px(8);

	Rect word_chip = { .x = x, .y = y, .width = (float)ui::px(52), .height = height };
	draw_chip(font, word_chip, "Word", self.whole_word);
	x += word_chip.width + (float)ui::px(4);

	Rect case_chip = { .x = x, .y = y, .width = (float)ui::px(44), .height = height };
	draw_chip(font, case_chip, "Case", self.case_sensitive);
	x += case_chip.width + (float)ui::px(8);

	@pool()
	{
		String count = self.total > 0
			? string::format(tmem, "%d/%d%s", self.current + 1, self.total, self.capped ? "+" : "")
			: "0/0";
		ui::text_draw_ex(
			font,
			(ZString)count.ptr,
			{ x, y + (float)ui::px(4) },
			(float)ui::tpx(14),
			0.0f,
			theme::current().panel_dim
		);
	};
}
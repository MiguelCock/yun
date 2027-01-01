module yun::findbar;

import std::collections::list;
import yun::find;
import yun::ui;

const int FIELD_MAX               = 64;
const int BAR_HEIGHT              = 34;
const int ROW_HEIGHT              = 24;
const int PADDING                 = 6;
const uint FINDBAR_PANEL_WIDGET   = 14000;
const uint FINDBAR_QUERY_WIDGET   = 14100;
const uint FINDBAR_REPLACE_WIDGET = 14101;
const uint FINDBAR_WORD_WIDGET    = 14200;
const uint FINDBAR_CASE_WIDGET    = 14201;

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
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn ui::WidgetId FindBar.query_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, FINDBAR_QUERY_WIDGET);
}

fn ui::WidgetId FindBar.replace_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, FINDBAR_REPLACE_WIDGET);
}

fn ui::WidgetId FindBar.word_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, FINDBAR_WORD_WIDGET);
}

fn ui::WidgetId FindBar.case_widget(&self)
{
	(void)self;
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, FINDBAR_CASE_WIDGET);
}

fn void FindBar.release_focus(&self)
{
	if (self.focus_capture == 0) return;
	ui::InteractionScope top = ui::interaction_focus_scope();
	if (top == 0)
	{
		self.focus_capture = 0;
		return;
	}
	if (top == self.focus_capture)
	{
		ui::interaction_focus_release(self.focus_capture);
		self.focus_capture = 0;
	}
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
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, FINDBAR_PANEL_WIDGET);
	self.focus_capture = 0;
}

fn void FindBar.destroy(&self)
{
	if (self.open || self.focus_capture != 0) self.close();
	self.starts.free();
}

fn void FindBar.capture_focus(&self)
{
	self.release_focus();
	if (self.focus_capture == 0)
	{
		self.focus_capture = ui::interaction_focus_capture_overlay();
	}
}

fn void FindBar.open_for(&self, find::FindField field)
{
	self.open = true;
	self.field = field;
	self.needs_search = true;
	self.backward = false;
	self.vim_search = false;
	self.capture_focus();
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
	self.capture_focus();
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
	self.release_focus();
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
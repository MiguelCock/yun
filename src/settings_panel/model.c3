module yun::settings_panel;

import raylib6::rl;
import std::collections::list;
import std::core::dstring;
import std::math;
import yun::commands;
import yun::config;
import yun::image_picker;
import yun::input;
import yun::keymap;
import yun::settings;
import yun::skin;
import yun::ui;

const int PANEL_WIDTH            = 1000;
const int ROW_HEIGHT             = 46;
const int HEADER_HEIGHT          = 44;
const int SECTION_DIVIDER_HEIGHT = 14;
const int SCROLL_WHEEL_ROWS      = 3;
const int PADDING                = 12;
const int FIELD_HEIGHT           = 36;
const int FOOTER_HEIGHT          = 64;
const int QUERY_MAX              = 64;
const int EDIT_MAX               = 128;
const int SIDEBAR_WIDTH          = 190;
const int CARD_HEIGHT            = 76;
const int CARD_GAP               = 8;
const int CARD_MIN_WIDTH         = 280;
const int KEY_FILTER_HEIGHT      = 30;
const int KEY_FILTER_GAP         = 6;
const int KEY_ACTION_HEIGHT      = 38;
const int KEY_CHIP_HEIGHT        = 22;
const int SKIN_EDIT_MAX          = 512;
const float SKIN_CLOSED_STEP     = 4.0f;
const float SKIN_OPACITY_STEP    = 0.05f;
const float SKIN_SPEED_STEP      = 0.1f;
const float SKIN_FPS_STEP        = 1.0f;
const int DROPDOWN_ROW_HEIGHT    = 28;
const int DROPDOWN_MAX_VISIBLE   = 9;
const int DROPDOWN_PADDING       = 4;
const int DROPDOWN_WIDTH         = 280;

enum RowKind : int
{
	HEADER,
	SETTING,
	COMMAND,
	ACTION,
	PAGE_RESET,
	SKIN,
}

enum SkinItem : int
{
	PRESET,
	CARD_STYLE,
	FOLDER_STYLE,
	CLOSED_HEIGHT,
	LANGUAGE_COLORS,
	IMAGE_SCOPE,
	CARD_LAYOUT,
	SURFACE,
	IMAGE,
	BROWSE,
	FIT,
	OPACITY,
	TINT,
	SCRIM,
	SPEED,
	FPS,
	RELOAD,
	RESET,
	COUNT,
}

const SkinItem[] SKIN_STYLE_ITEMS = {
	SkinItem.PRESET,
	SkinItem.CARD_STYLE,
	SkinItem.FOLDER_STYLE,
	SkinItem.CLOSED_HEIGHT,
	SkinItem.LANGUAGE_COLORS,
	SkinItem.IMAGE_SCOPE,
	SkinItem.CARD_LAYOUT,
};

const SkinItem[] SKIN_SURFACE_ITEMS = {
	SkinItem.SURFACE,
	SkinItem.IMAGE,
	SkinItem.BROWSE,
	SkinItem.FIT,
	SkinItem.OPACITY,
	SkinItem.TINT,
	SkinItem.SCRIM,
	SkinItem.SPEED,
	SkinItem.FPS,
};

const SkinItem[] SKIN_ACTION_ITEMS = {
	SkinItem.RELOAD,
	SkinItem.RESET,
};

enum KeyFilter : int
{
	ALL,
	CONFLICTS,
	MODIFIED,
	UNBOUND,
	COUNT,
}

const String[] KEY_FILTER_LABELS = {
	"All",
	"Conflicts",
	"Modified",
	"Unbound",
};

struct Row
{
	RowKind kind;
	settings::SettingId setting;
	commands::CommandId command;
	SkinItem skin;
	String section;
	settings::SettingPage page;
	int grid_col;
	float grid_y;
	float divider_y;
	bool section_end;
}

struct Panel
{
	bool open;
	settings::SettingLayer scope;
	char[QUERY_MAX + 1] query;
	int query_len;
	List{Row} rows;
	Allocator allocator;
	int selected;
	float scroll_px;
	float content_height;
	bool editing;
	char[EDIT_MAX + 1] edit_buf;
	int edit_len;
	settings::SettingId edit_id;
	bool capturing;
	commands::CommandId capture_id;
	bool consumed;
	settings::SettingPage page;
	KeyFilter key_filter;
	int key_columns;
	keymap::Keymap* keymap;
	config::Config* config;
	skin::SurfaceId skin_surface;
	bool skin_editing;
	char[SKIN_EDIT_MAX + 1] skin_edit_buf;
	int skin_edit_len;
	SkinItem skin_edit_item;
	image_picker::ImagePicker image_picker;
	bool dropdown_open;
	settings::SettingId dropdown_id;
	int dropdown_selected;
	int dropdown_scroll;
	float dropdown_wheel_accum;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
	ui::InteractionScope dropdown_focus_capture;
}

fn bool matches(String section, String label, String key, String description, String query)
{
	if (query.len == 0) return true;
	usz[QUERY_MAX] positions;
	if (commands::fuzzy_match(label, query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(key, query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(section, query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(description, query, positions[0:QUERY_MAX]) >= 0) return true;
	return false;
}

fn long step_int(settings::SettingSpec s, long value, int dir)
{
	long step = (long)s.step;
	if (step <= 0) step = 1;
	long next = value + (long)dir * step;
	return math::clamp(next, (long)s.min, (long)s.max);
}

fn double step_float(settings::SettingSpec s, double value, int dir)
{
	double step = s.step;
	if (step <= 0.0) step = 1.0;
	double next = value + (double)dir * step;
	return math::clamp(next, s.min, s.max);
}

fn String enum_next(String[] options, String current, int dir)
{
	usz count = options.len;
	if (count == 0) return current;
	usz index  = 0;
	bool found = false;
	for (usz i = 0; i < count; i++)
	{
		if (options[i].compare_to(current) == 0)
		{
			index = i;
			found = true;
			break;
		}
	}
	if (!found) return dir > 0 ? options[0] : options[count - 1];
	if (dir < 0)
	{
		index = (index + count - 1) % count;
	}
	else
	{
		index = (index + 1) % count;
	}
	return options[index];
}

fn void append_value(DString* out, settings::SettingValue value, settings::SettingKind kind)
{
	switch (kind)
	{
		case settings::SettingKind.INT:
			(void)out.appendf("%d", value.i);
		case settings::SettingKind.FLOAT:
			(void)out.appendf("%.1f", value.f);
		case settings::SettingKind.BOOL:
			out.append_string(value.b ? "On" : "Off");
		case settings::SettingKind.STRING:
		case settings::SettingKind.ENUM:
			out.append_string(value.s);
	}
}

fn void Panel.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.rows.init(allocator);
	self.open = false;
	self.scope = settings::SettingLayer.GLOBAL;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll_px = 0.0f;
	self.content_height = 0.0f;
	self.editing = false;
	self.edit_len = 0;
	self.edit_buf[0] = 0;
	self.edit_id = settings::SettingId.APP_THEME;
	self.capturing = false;
	self.capture_id = (commands::CommandId)0;
	self.consumed = false;
	self.page = settings::SettingPage.GENERAL;
	self.key_filter = KeyFilter.ALL;
	self.key_columns = 1;
	self.keymap = null;
	self.config = null;
	self.skin_surface = skin::SurfaceId.APP;
	self.skin_editing = false;
	self.skin_edit_len = 0;
	self.skin_edit_buf[0] = 0;
	self.skin_edit_item = SkinItem.PRESET;
	self.image_picker.init(allocator);
	self.dropdown_open = false;
	self.dropdown_id = settings::SettingId.APP_THEME;
	self.dropdown_selected = 0;
	self.dropdown_scroll = 0;
	self.dropdown_wheel_accum = 0.0f;
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 1);
	self.focus_capture = 0;
	self.dropdown_focus_capture = 0;
}

fn void Panel.destroy(&self)
{
	if (self.open || self.focus_capture != 0 || self.dropdown_focus_capture != 0
		|| self.image_picker.focus_capture != 0)
	{
		self.close();
	}
	self.close_dropdown();
	self.image_picker.destroy();
	self.rows.free();
}

fn void Panel.show_page(&self, settings::SettingPage page)
{
	self.show();
	self.page = page;
	self.rebuild();
	if (self.selected_row() < 0) self.move_selection(1);
}

fn void Panel.show(&self)
{
	self.open = true;
	self.scope = settings::SettingLayer.GLOBAL;
	self.query_len = 0;
	self.query[0] = 0;
	self.selected = 0;
	self.scroll_px = 0.0f;
	self.content_height = 0.0f;
	self.editing = false;
	self.capturing = false;
	self.key_filter = KeyFilter.ALL;
	self.key_columns = 1;
	self.skin_editing = false;
	self.skin_edit_len = 0;
	self.skin_edit_buf[0] = 0;
	self.image_picker.cancel();
	self.close_dropdown();
	self.release_focus_scopes();
	self.dropdown_selected = 0;
	self.dropdown_scroll = 0;
	self.rebuild();
	if (self.selected_row() < 0) self.move_selection(1);
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
}

fn void Panel.set_sources(&self, keymap::Keymap* keymap, config::Config* config)
{
	self.keymap = keymap;
	self.config = config;
}

fn void Panel.release_focus_scopes(&self)
{
	while (true)
	{
		ui::InteractionScope top = ui::interaction_focus_scope();
		if (top == 0)
		{
			self.focus_capture = 0;
			self.dropdown_focus_capture = 0;
			self.image_picker.focus_capture = 0;
			break;
		}
		if (self.image_picker.focus_capture != 0 && top == self.image_picker.focus_capture)
		{
			self.image_picker.release_focus();
			continue;
		}
		if (self.dropdown_focus_capture != 0 && top == self.dropdown_focus_capture)
		{
			ui::interaction_focus_release(top);
			self.dropdown_focus_capture = 0;
			continue;
		}
		if (self.focus_capture != 0 && top == self.focus_capture)
		{
			ui::interaction_focus_release(top);
			self.focus_capture = 0;
			continue;
		}
		break;
	}
}

fn void Panel.close(&self)
{
	self.open = false;
	self.editing = false;
	self.capturing = false;
	self.skin_editing = false;
	self.image_picker.cancel();
	self.close_dropdown();
	self.release_focus_scopes();
}

fn String Panel.query_view(&self)
{
	return (String)self.query[0:self.query_len];
}

fn String Panel.edit_view(&self)
{
	return (String)self.edit_buf[0:self.edit_len];
}

fn bool ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn int skin_paste_text(char* buffer, int len, String text)
{
	if (len < 0) len = 0;
	if (len > SKIN_EDIT_MAX) len = SKIN_EDIT_MAX;
	String trimmed = text.trim();
	int out_len    = len;
	(void)ui::field_text_paste(buffer, &out_len, SKIN_EDIT_MAX, trimmed);
	return out_len;
}

fn bool Panel.append_query(&self, int codepoint)
{
	return ui::field_text_append(&self.query[0], &self.query_len, QUERY_MAX, codepoint);
}

fn void Panel.backspace_query(&self)
{
	ui::field_text_backspace(&self.query[0], &self.query_len);
}

fn bool section_visible_before(usz index, String query)
{
	String section = settings::SETTINGS[index].section;
	for (usz j = 0; j < index; j++)
	{
		settings::SettingSpec s = settings::SETTINGS[j];
		if (s.section.compare_to(section) != 0) continue;
		if (matches(s.section, s.label, s.key, s.description, query)) return true;
	}
	return false;
}

fn bool command_matches(commands::CommandId id, String query)
{
	if (query.len == 0) return true;
	usz[QUERY_MAX] positions;
	if (commands::fuzzy_match(commands::command_def(id).label, query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(commands::command_name(id), query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(commands::command_description(id), query, positions[0:QUERY_MAX]) >= 0) return true;
	if (commands::fuzzy_match(commands::command_group(id), query, positions[0:QUERY_MAX]) >= 0) return true;
	return false;
}

fn bool Panel.command_conflict(&self, commands::CommandId id)
{
	if (self.keymap == null) return false;
	return self.keymap.conflicts((int)id);
}

fn bool Panel.command_modified(&self, commands::CommandId id)
{
	if (self.config == null) return false;
	String chord;
	settings::SettingLayer layer;
	return self.config.keymap_override(commands::command_name(id), &chord, &layer);
}

fn bool Panel.command_unbound(&self, commands::CommandId id)
{
	if (self.keymap != null) return self.keymap.shortcut(id).len == 0;
	return commands::command_def(id).shortcut.len == 0;
}

fn bool Panel.key_filter_accepts(&self, commands::CommandId id)
{
	switch (self.key_filter)
	{
		case KeyFilter.ALL:
			return true;
		case KeyFilter.CONFLICTS:
			return self.command_conflict(id);
		case KeyFilter.MODIFIED:
			return self.command_modified(id);
		case KeyFilter.UNBOUND:
			return self.command_unbound(id);
		case KeyFilter.COUNT:
			return true;
	}
}

fn String key_filter_label(KeyFilter filter)
{
	if ((int)filter < 0 || (int)filter >= (int)KEY_FILTER_LABELS.len) return "All";
	return KEY_FILTER_LABELS[(int)filter];
}

fn void Panel.set_key_filter(&self, KeyFilter filter)
{
	if (filter == KeyFilter.COUNT) return;
	if (filter == self.key_filter) return;
	self.key_filter = filter;
	self.selected = 0;
	self.scroll_px = 0.0f;
	self.rebuild();
}
module yun::image_picker;

import raylib6::rl;
import std::collections::list;
import yun::ui;

const int PICKER_WIDTH  = 940;
const int PICKER_HEIGHT = 500;
const int ROW_HEIGHT    = 24;
const int VISIBLE_ROWS  = 16;
const int HEADER_HEIGHT = 28;
const int FOOTER_HEIGHT = 28;
const int PREVIEW_WIDTH = 300;
const int PREVIEW_MAX   = 320;
const int PREVIEW_GAP   = 12;

const double PREVIEW_DELAY = 0.12;
const double DOUBLE_CLICK  = 0.35;

enum PickerAction : int
{
	NONE,
	SELECTED,
	CANCELLED,
}

enum PreviewKind : int
{
	EMPTY,
	PARENT,
	FOLDER,
	LOADING,
	IMAGE,
	FAILED,
}

struct Entry
{
	String path;
	bool dir;
	bool parent;
}

struct PreviewState
{
	String path;
	RLTexture2D texture;
	int width;
	int height;
	PreviewKind kind;
	double due;
}

struct ImagePicker
{
	bool open;
	String dir;
	List{Entry} entries;
	Allocator allocator;
	int selected;
	int scroll;
	bool consumed;
	String result;
	PreviewState preview;
	ui::HoldRepeat hold;
	int last_click_row;
	double last_click_at;
	ui::WidgetId widget;
	ui::InteractionScope focus_capture;
}

fn void ImagePicker.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.entries.init(allocator);
	self.open = false;
	self.dir = "";
	self.selected = 0;
	self.scroll = 0;
	self.consumed = false;
	self.result = "";
	self.preview = { };
	self.hold = ui::hold_repeat();
	self.last_click_row = -1;
	self.last_click_at = 0.0;
	self.widget = ui::interaction_widget_id((uint)ui::InteractionLayer.OVERLAY, 1);
	self.focus_capture = 0;
}

fn void ImagePicker.preview_clear(&self)
{
	if (self.preview.texture.is_valid()) rl::unload_texture(self.preview.texture);
	if (self.preview.path.len) self.preview.path.free(self.allocator);
	self.preview = { };
}

fn void ImagePicker.destroy(&self)
{
	self.release_focus();
	self.preview_clear();
	if (self.dir.len) self.dir.free(self.allocator);
	if (self.result.len) self.result.free(self.allocator);
	self.free_entries();
	self.entries.free();
	self.dir = "";
	self.result = "";
}

fn void ImagePicker.free_entries(&self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].path.len) self.entries[i].path.free(self.allocator);
	}
	self.entries.clear();
}

fn void ImagePicker.clear_result(&self)
{
	if (self.result.len) self.result.free(self.allocator);
	self.result = "";
}
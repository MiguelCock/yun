module yun::git;

import raylib6::rl;
import std::collections::list;
import std::core::mem::alloc;
import std::io::file;
import std::math;
import yun::canvas;
import yun::input;
import yun::ui;

struct ConflictView
{
	Allocator allocator;
	bool open;
	bool close_requested;
	bool confirm_abort;
	bool stage_pending;
	bool abort_pending;
	ulong action_seen;
	String path_rel;
	String path_abs;
	String content;
	String error;
	List{ConflictBlock} blocks;
	List{ConflictChoice} choices;
	int selected;
}

fn void ConflictView.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.open = false;
	self.close_requested = false;
	self.confirm_abort = false;
	self.stage_pending = false;
	self.abort_pending = false;
	self.action_seen = 0;
	self.path_rel = "";
	self.path_abs = "";
	self.content = "";
	self.error = "";
	self.blocks.init(allocator);
	self.choices.init(allocator);
	self.selected = 0;
}

fn void ConflictView.destroy(&self)
{
	for (sz i = 0; i < self.blocks.len(); i++) self.blocks[i].destroy(self.allocator);
	self.blocks.free();
	self.choices.free();
	if (self.path_rel.len > 0) self.path_rel.free(self.allocator);
	if (self.path_abs.len > 0) self.path_abs.free(self.allocator);
	if (self.content.len > 0) self.content.free(self.allocator);
	if (self.error.len > 0) self.error.free(self.allocator);
}

fn void ConflictView.clear(&self)
{
	for (sz i = 0; i < self.blocks.len(); i++) self.blocks[i].destroy(self.allocator);
	self.blocks.clear();
	self.choices.clear();
	if (self.path_rel.len > 0) self.path_rel.free(self.allocator);
	if (self.path_abs.len > 0) self.path_abs.free(self.allocator);
	if (self.content.len > 0) self.content.free(self.allocator);
	if (self.error.len > 0) self.error.free(self.allocator);
	self.path_rel = "";
	self.path_abs = "";
	self.content = "";
	self.error = "";
	self.selected = 0;
	self.stage_pending = false;
	self.abort_pending = false;
	self.confirm_abort = false;
}

fn void ConflictView.open_file(&self, String rel, String abs)
{
	self.clear();
	self.open = true;
	self.close_requested = false;
	self.path_rel = rel.copy(self.allocator);
	self.path_abs = abs.copy(self.allocator);
	char[]? data = file::load(self.allocator, abs);
	if (catch err = data)
	{
		self.error = "Could not read the conflicted file.".copy(self.allocator);
		return;
	}
	self.content = (String)data;
	if (!parse_conflicts(self.allocator, self.content, &self.blocks))
	{
		self.error = "No conflict markers found. Open the file in the editor.".copy(self.allocator);
		return;
	}
	for (sz i = 0; i < self.blocks.len(); i++) self.choices.push(ConflictChoice.UNSET);
}

fn int ConflictView.resolved_count(&self)
{
	int count = 0;
	for (sz i = 0; i < self.choices.len(); i++)
	{
		if (self.choices.get(i) != ConflictChoice.UNSET) count++;
	}
	return count;
}

fn void ConflictView.sync_action(&self, State* git)
{
	if (git.action_revision == self.action_seen) return;
	self.action_seen = git.action_revision;
	if (self.stage_pending)
	{
		self.stage_pending = false;
		if (git.action.success)
		{
			self.open = false;
			self.close_requested = true;
		}
		else
		{
			if (self.error.len > 0) self.error.free(self.allocator);
			self.error = git.action.error.copy(self.allocator);
		}
	}
	if (self.abort_pending)
	{
		self.abort_pending = false;
		if (git.action.success)
		{
			self.open = false;
			self.close_requested = true;
		}
		else
		{
			if (self.error.len > 0) self.error.free(self.allocator);
			self.error = git.action.error.copy(self.allocator);
		}
	}
}

fn void ConflictView.choose(&self, ConflictChoice choice)
{
	if (self.blocks.len() == 0) return;
	if (self.selected < 0 || self.selected >= (int)self.blocks.len()) return;
	self.choices.set(self.selected, choice);
	if (self.selected + 1 < (int)self.blocks.len() && self.choices.get((sz)(self.selected + 1)) == ConflictChoice.UNSET)
	{
		self.selected++;
	}
}

fn void ConflictView.save(&self, State* git)
{
	if (self.stage_pending || self.abort_pending) return;
	if (self.resolved_count() != (int)self.blocks.len())
	{
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = "Choose a resolution for every conflict.".copy(self.allocator);
		return;
	}
	String resolved = "";
	if (!resolve_conflicts(self.allocator, self.content, &self.blocks, &self.choices, &resolved))
	{
		return;
	}
	if (catch err = file::save(self.path_abs, resolved))
	{
		resolved.free(self.allocator);
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = "Could not save the resolved file.".copy(self.allocator);
		return;
	}
	resolved.free(self.allocator);
	bool staged = false;
	@pool()
	{
		String[] paths = alloc::new_array(tmem, String, 1);
		paths[0] = self.path_rel;
		staged = git.stage(paths);
	};
	self.action_seen = git.action_revision;
	if (!staged)
	{
		if (self.error.len > 0) self.error.free(self.allocator);
		self.error = "Resolved file saved, but staging failed. Retry from the panel.".copy(self.allocator);
		return;
	}
	self.stage_pending = true;
}

fn void ConflictView.abort(&self, State* git)
{
	self.confirm_abort = false;
	self.action_seen = git.action_revision;
	if (git.abort_merge()) self.abort_pending = true;
}

fn void ConflictView.update(&self, State* git, Canvas* canvas, double now)
{
	if (!self.open) return;
	self.sync_action(git);
	if (rl::is_key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		if (self.confirm_abort)
		{
			self.confirm_abort = false;
		}
		else
		{
			self.open = false;
			self.close_requested = true;
		}
		return;
	}
	if (self.confirm_abort)
	{
		if (rl::is_key_pressed(rl::RLKeyboardKey.Y)) self.abort(git);
		return;
	}
	if (self.blocks.len() == 0) return;
	if (rl::is_key_pressed(rl::RLKeyboardKey.UP)) self.selected--;
	if (rl::is_key_pressed(rl::RLKeyboardKey.DOWN)) self.selected++;
	if (rl::is_key_pressed(rl::RLKeyboardKey.HOME)) self.selected = 0;
	if (rl::is_key_pressed(rl::RLKeyboardKey.END)) self.selected = (int)self.blocks.len() - 1;
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= (int)self.blocks.len()) self.selected = (int)self.blocks.len() - 1;
	if (rl::is_key_pressed(rl::RLKeyboardKey.ONE) || rl::is_key_pressed(rl::RLKeyboardKey.C))
	{
		self.choose(ConflictChoice.CURRENT);
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.TWO) || rl::is_key_pressed(rl::RLKeyboardKey.I))
	{
		self.choose(ConflictChoice.INCOMING);
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.THREE) || rl::is_key_pressed(rl::RLKeyboardKey.B))
	{
		self.choose(ConflictChoice.BOTH);
	}
	if (rl::is_key_pressed(rl::RLKeyboardKey.S)) self.save(git);
	if (rl::is_key_pressed(rl::RLKeyboardKey.A)) self.confirm_abort = true;
	RLVector2 mouse = input::mouse_position();
	if (input::mouse_button_pressed(rl::RLMouseButton.LEFT))
	{
		Rect panel     = self.panel_rect(canvas);
		float button_y = panel.y + panel.height - ui::pxf(64.0f);
		float button_w = (panel.width - ui::pxf(48.0f)) / 3.0f;
		Rect current   = { .x = panel.x + ui::pxf(16.0f), .y = button_y, .width = button_w, .height = ui::pxf(26.0f) };
		Rect incoming = {
			.x = current.x + button_w + ui::pxf(8.0f),
			.y = button_y,
			.width = button_w,
			.height = current.height
		};
		Rect both = {
			.x = incoming.x + button_w + ui::pxf(8.0f),
			.y = button_y,
			.width = button_w,
			.height = current.height
		};
		if (ui::pointer_in(current, mouse)) self.choose(ConflictChoice.CURRENT);
		if (ui::pointer_in(incoming, mouse)) self.choose(ConflictChoice.INCOMING);
		if (ui::pointer_in(both, mouse)) self.choose(ConflictChoice.BOTH);
	}
}

fn Rect ConflictView.panel_rect(&self, Canvas* canvas)
{
	float width  = (float)rl::get_screen_width() * 0.94f;
	float height = (float)rl::get_screen_height() * 0.9f;
	return {
		.x = ((float)rl::get_screen_width() - width) / 2.0f,
		.y = ((float)rl::get_screen_height() - height) / 2.0f,
		.width = width,
		.height = height,
	};
}
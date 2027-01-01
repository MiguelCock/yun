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
	ui::InteractionScope focus_capture;
	ui::InteractionScope abort_focus_capture;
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
	self.focus_capture = 0;
	self.abort_focus_capture = 0;
}

fn void ConflictView.release_focus_scopes(&self)
{
	while (true)
	{
		ui::InteractionScope top = ui::interaction_focus_scope();
		if (top == 0)
		{
			self.focus_capture = 0;
			self.abort_focus_capture = 0;
			break;
		}
		if (self.abort_focus_capture != 0 && top == self.abort_focus_capture)
		{
			ui::interaction_focus_release(top);
			self.abort_focus_capture = 0;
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

fn void ConflictView.unregister_targets(&self)
{
	(void)self;
	ui::interaction_unregister_target_prefix("git.conflict");
}

fn void ConflictView.close_view(&self)
{
	self.open = false;
	self.close_requested = true;
	self.confirm_abort = false;
	self.release_focus_scopes();
	self.unregister_targets();
}

fn void ConflictView.destroy(&self)
{
	self.release_focus_scopes();
	self.unregister_targets();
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
	git_release_focus_scope(&self.abort_focus_capture);
}

fn void ConflictView.open_file(&self, String rel, String abs)
{
	self.release_focus_scopes();
	self.clear();
	self.open = true;
	self.close_requested = false;
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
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
			self.close_view();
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
			self.close_view();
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
	git_release_focus_scope(&self.abort_focus_capture);
	self.action_seen = git.action_revision;
	if (git.abort_merge()) self.abort_pending = true;
}

fn void ConflictView.register_targets(&self, Canvas* canvas)
{
	ui::interaction_unregister_target_prefix("git.conflict");
	if (!self.open) return;
	Rect panel = self.panel_rect(canvas);
	ui::interaction_register_target(git_conflict_panel_widget(), "git.conflict", panel);
	if (self.confirm_abort)
	{
		ui::interaction_register_target(
			git_abort_modal_widget(),
			"git.conflict.abort_modal",
			git_conflict_abort_modal_rect(panel)
		);
		return;
	}
	if (self.blocks.len() == 0) return;
	ui::interaction_register_target(
		git_conflict_button_widget(0),
		"git.conflict.current",
		git_conflict_button_rect(panel, 0)
	);
	ui::interaction_register_target(
		git_conflict_button_widget(1),
		"git.conflict.incoming",
		git_conflict_button_rect(panel, 1)
	);
	ui::interaction_register_target(
		git_conflict_button_widget(2),
		"git.conflict.both",
		git_conflict_button_rect(panel, 2)
	);
}

fn void ConflictView.update(&self, State* git, Canvas* canvas, double now)
{
	(void)now;
	if (!self.open) return;
	self.sync_action(git);
	if (!self.open) return;
	ui::interaction_push_layer(git_conflict_panel_widget(), (int)ui::InteractionLayer.OVERLAY);
	defer ui::interaction_pop_layer();
	if (self.focus_capture == 0) self.focus_capture = ui::interaction_focus_capture_overlay();
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		if (self.confirm_abort)
		{
			self.confirm_abort = false;
			git_release_focus_scope(&self.abort_focus_capture);
		}
		else
		{
			self.close_view();
			return;
		}
	}
	if (self.confirm_abort)
	{
		ui::interaction_push_layer(git_abort_modal_widget(), (int)ui::InteractionLayer.POPUP);
		defer ui::interaction_pop_layer();
		if (input::key_pressed(rl::RLKeyboardKey.Y)) self.abort(git);
		bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
		if (pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
		{
			ui::interaction_consume_pointer();
		}
		self.register_targets(canvas);
		return;
	}
	if (self.blocks.len() == 0)
	{
		bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
		if (pointer_available && ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
		{
			ui::interaction_consume_pointer();
		}
		self.register_targets(canvas);
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP)) self.selected--;
	if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.selected++;
	if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.selected = 0;
	if (input::key_pressed(rl::RLKeyboardKey.END)) self.selected = (int)self.blocks.len() - 1;
	if (self.selected < 0) self.selected = 0;
	if (self.selected >= (int)self.blocks.len()) self.selected = (int)self.blocks.len() - 1;
	if (input::key_pressed(rl::RLKeyboardKey.ONE) || input::key_pressed(rl::RLKeyboardKey.C))
	{
		self.choose(ConflictChoice.CURRENT);
	}
	if (input::key_pressed(rl::RLKeyboardKey.TWO) || input::key_pressed(rl::RLKeyboardKey.I))
	{
		self.choose(ConflictChoice.INCOMING);
	}
	if (input::key_pressed(rl::RLKeyboardKey.THREE) || input::key_pressed(rl::RLKeyboardKey.B))
	{
		self.choose(ConflictChoice.BOTH);
	}
	if (input::key_pressed(rl::RLKeyboardKey.S)) self.save(git);
	if (input::key_pressed(rl::RLKeyboardKey.A))
	{
		if (!self.confirm_abort)
		{
			self.confirm_abort = true;
			if (self.abort_focus_capture == 0)
			{
				self.abort_focus_capture = ui::interaction_focus_capture_overlay();
			}
		}
	}
	bool pointer_available = ui::interaction_pointer_valid() && !ui::interaction_pointer_consumed();
	if (pointer_available)
	{
		Rect panel    = self.panel_rect(canvas);
		Rect current  = git_conflict_button_rect(panel, 0);
		Rect incoming = git_conflict_button_rect(panel, 1);
		Rect both     = git_conflict_button_rect(panel, 2);
		ui::interaction_hover_cursor(git_conflict_button_widget(0), current, rl::RLMouseCursor.POINTING_HAND, 5);
		ui::interaction_hover_cursor(git_conflict_button_widget(1), incoming, rl::RLMouseCursor.POINTING_HAND, 5);
		ui::interaction_hover_cursor(git_conflict_button_widget(2), both, rl::RLMouseCursor.POINTING_HAND, 5);
		if (ui::interaction_pointer_pressed(rl::RLMouseButton.LEFT))
		{
			if (ui::interaction_press(git_conflict_button_widget(0), current))
			{
				self.choose(ConflictChoice.CURRENT);
			}
			else if (ui::interaction_press(git_conflict_button_widget(1), incoming))
			{
				self.choose(ConflictChoice.INCOMING);
			}
			else if (ui::interaction_press(git_conflict_button_widget(2), both))
			{
				self.choose(ConflictChoice.BOTH);
			}
			ui::interaction_consume_pointer();
		}
	}
	self.register_targets(canvas);
}

fn Rect ConflictView.panel_rect(&self, Canvas* canvas)
{
	(void)canvas;
	return git_overlay_rect();
}
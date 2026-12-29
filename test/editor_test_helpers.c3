module yun::editor_test_helpers;

import raylib6::rl;
import yun::editor;
import yun::input;
import yun::keymap;
import yun::project;
import yun::test_support;

fn int open_editor_fixture(
	project::Project* project,
	test_support::TempDir* tmp,
	Allocator allocator,
	String relative,
	String content
)
{
	test_support::init_project(project, allocator, tmp.path);
	int index = test_support::project_add_file(project, tmp, relative, content);
	assert(index >= 0);
	editor::ensure_buffer(&project.cards[index], project.allocator);
	project.focus(index);
	project.editing = true;
	project.set_editor_metrics(editor::default_metrics());
	return index;
}

fn void press_editor_key(
	project::Project* project,
	keymap::Keymap* keymap,
	rl::RLKeyboardKey key,
	bool ctrl,
	bool shift,
	bool alt,
	bool* out_changed
)
{
	defer input::virtual_activate(false);
	test_support::input_press_key(key, ctrl, shift, alt);
	if (out_changed) *out_changed = false;
	project.handle_keyboard(keymap, false, editor::default_metrics(), out_changed);
}

fn void type_editor_text(project::Project* project, keymap::Keymap* keymap, String text, bool* out_changed)
{
	defer input::virtual_activate(false);
	test_support::input_type_text(text);
	if (out_changed) *out_changed = false;
	project.handle_keyboard(keymap, false, editor::default_metrics(), out_changed);
}

fn void press_editor_chord(project::Project* project, keymap::Keymap* keymap, String spec, bool* out_changed)
{
	keymap::Chord chord = keymap::parse_chord(spec);
	assert(chord.valid);
	press_editor_key(
		project,
		keymap,
		chord.key,
		(chord.mods & keymap::MOD_CTRL) != 0,
		(chord.mods & keymap::MOD_SHIFT) != 0,
		(chord.mods & keymap::MOD_ALT) != 0,
		out_changed
	);
}
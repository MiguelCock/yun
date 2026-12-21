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
	input::InputState previous;
	previous.reset();
	input::InputState current;
	current.reset();
	if (ctrl) assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	if (shift) assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
	if (alt) assert(current.set_key(rl::RLKeyboardKey.LEFT_ALT, true));
	assert(current.set_key(key, true));
	input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snapshot);
	if (out_changed) *out_changed = false;
	project.handle_keyboard(keymap, false, editor::default_metrics(), out_changed);
}

fn void type_editor_text(project::Project* project, keymap::Keymap* keymap, String text, bool* out_changed)
{
	defer input::virtual_activate(false);
	input::InputState previous;
	previous.reset();
	input::InputState current;
	current.reset();
	assert(current.push_text_utf8(text));
	input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snapshot);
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
module yun::vim_bar_test_helpers;

import raylib6::rl;
import yun::input;
import yun::vim_command;

fn void command_frame(CommandLine* line, String text, rl::RLKeyboardKey key, bool ctrl, bool* submitted)
{
	input::InputState current;
	current.reset();
	if (text.len > 0) assert(current.push_text_utf8(text));
	if (ctrl) assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	if (key != rl::RLKeyboardKey.NONE) assert(current.set_key(key, true));
	input::InputState previous;
	previous.reset();
	input::InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
	input::virtual_begin_frame(snapshot);
	defer input::virtual_activate(false);
	*submitted = false;
	assert(line.update(submitted));
}
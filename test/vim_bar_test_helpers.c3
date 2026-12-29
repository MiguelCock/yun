module yun::vim_bar_test_helpers;

import raylib6::rl;
import yun::input;
import yun::test_support;
import yun::vim_command;

fn void command_frame(CommandLine* line, String text, rl::RLKeyboardKey key, bool ctrl, bool* submitted)
{
	test_support::input_frame(text, key, ctrl);
	defer input::virtual_activate(false);
	*submitted = false;
	assert(line.update(submitted));
}
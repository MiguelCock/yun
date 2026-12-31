module yun::git;

import raylib6::rl;
import std::math;
import yun::canvas;
import yun::input;
fn bool ctrl_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_CONTROL) || input::key_down(rl::RLKeyboardKey.RIGHT_CONTROL);
}

fn bool shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn void Panel.handle_branch_key(&self, State* git, Canvas* canvas, double now)
{
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		if (self.branch_create)
		{
			self.branch_create = false;
			self.branch_input_clear();
		}
		else
		{
			self.branch_open = false;
		}
		return;
	}
	if (self.branch_create)
	{
		if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
		{
			self.create_branch_from_input(git);
			return;
		}
		if (input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE)) self.branch_input_backspace();
		bool ctrl = ctrl_down();
		if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
		{
			ZString clip = rl::get_clipboard_text();
			if (clip)
			{
				String text = clip.str_view();
				for (usz i = 0; i < text.len; i++)
				{
					char c = text[i];
					if (c > 32 && c != '\n' && c != '\r') self.branch_input_append(c);
				}
			}
		}
		if (!ctrl)
		{
			int codepoint = input::char_pressed();
			while (codepoint != 0)
			{
				if (codepoint > 32 && codepoint < 0x80)
				{
					char c = (char)codepoint;
					if (c != '/' && c != '\\' && c != '~' && c != '^' && c != ':' && c != '?' && c != '*' && c != '[')
					{
						self.branch_input_append(c);
					}
				}
				codepoint = input::char_pressed();
			}
		}
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP)) self.branch_selected--;
	if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.branch_selected++;
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP))
	{
		self.branch_selected -= self.branch_visible_rows(canvas);
	}
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN))
	{
		self.branch_selected += self.branch_visible_rows(canvas);
	}
	if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.branch_selected = 0;
	if (input::key_pressed(rl::RLKeyboardKey.END)) self.branch_selected = (int)git.branches.len() - 1;
	if (self.branch_selected < 0) self.branch_selected = 0;
	if (self.branch_selected >= (int)git.branches.len())
	{
		self.branch_selected = (int)git.branches.len() - 1;
	}
	if (input::key_pressed(rl::RLKeyboardKey.N))
	{
		self.branch_create = true;
		self.branch_input_clear();
		while (input::char_pressed() != 0)
		{
		}
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.R)) git.request_branches();
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		self.switch_selected_branch(git);
	}
	self.ensure_branch_visible(git, canvas);
}

fn void Panel.handle_commit_key(&self, State* git)
{
	bool ctrl = ctrl_down();
	if (ctrl && (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER)))
	{
		self.commit(git);
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.commit_focus = false;
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.commit_focus = false;
		return;
	}
	bool shift = shift_down();
	if (input::key_pressed_repeat(rl::RLKeyboardKey.BACKSPACE)) self.backspace();
	if (input::key_pressed_repeat(rl::RLKeyboardKey.DELETE)) self.delete_forward();
	if (input::key_pressed(rl::RLKeyboardKey.LEFT) || input::key_pressed_repeat(rl::RLKeyboardKey.LEFT))
	{
		self.message_move_left(shift);
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT) || input::key_pressed_repeat(rl::RLKeyboardKey.RIGHT))
	{
		self.message_move_right(shift);
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP)) self.move_vertical(-1, shift);
	if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.move_vertical(1, shift);
	if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.message_move_home(shift);
	if (input::key_pressed(rl::RLKeyboardKey.END)) self.message_move_end(shift);
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.A)) self.message_select_all();
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		self.insert_char('\n');
	}
	if (ctrl && input::key_pressed(rl::RLKeyboardKey.V))
	{
		ZString clip = rl::get_clipboard_text();
		if (clip) self.insert_text(clip.str_view());
	}
	self.message_cursor = math::clamp(self.message_cursor, 0, self.message_len);
	if (!ctrl)
	{
		int codepoint = input::char_pressed();
		while (codepoint != 0)
		{
			if (codepoint == '\n' || codepoint == '\r') break;
			char[4] encoded;
			int count = 0;
			if (codepoint < 0x80)
			{
				encoded[0] = (char)codepoint;
				count = 1;
			}
			else if (codepoint < 0x800)
			{
				encoded[0] = (char)(0xC0 | (codepoint >> 6));
				encoded[1] = (char)(0x80 | (codepoint & 0x3F));
				count = 2;
			}
			else if (codepoint < 0x10000)
			{
				encoded[0] = (char)(0xE0 | (codepoint >> 12));
				encoded[1] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
				encoded[2] = (char)(0x80 | (codepoint & 0x3F));
				count = 3;
			}
			else
			{
				encoded[0] = (char)(0xF0 | (codepoint >> 18));
				encoded[1] = (char)(0x80 | ((codepoint >> 12) & 0x3F));
				encoded[2] = (char)(0x80 | ((codepoint >> 6) & 0x3F));
				encoded[3] = (char)(0x80 | (codepoint & 0x3F));
				count = 4;
			}
			for (int i = 0; i < count; i++) self.insert_char(encoded[i]);
			codepoint = input::char_pressed();
		}
	}
}

fn void Panel.handle_list_key(&self, State* git, Canvas* canvas, double now)
{
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		self.leave_requested = true;
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		self.commit_focus = true;
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.UP)) self.move_selection(-1);
	if (input::key_pressed(rl::RLKeyboardKey.DOWN)) self.move_selection(1);
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_UP)) self.page_selection(-1, self.visible_rows(canvas));
	if (input::key_pressed(rl::RLKeyboardKey.PAGE_DOWN)) self.page_selection(1, self.visible_rows(canvas));
	if (input::key_pressed(rl::RLKeyboardKey.HOME)) self.select_first();
	if (input::key_pressed(rl::RLKeyboardKey.END))
	{
		for (int i = (int)self.rows.len() - 1; i >= 0; i--)
		{
			if (row_is_file(self.rows[i].kind))
			{
				self.selected = i;
				break;
			}
		}
	}
	if (input::key_pressed(rl::RLKeyboardKey.ENTER) || input::key_pressed(rl::RLKeyboardKey.KP_ENTER))
	{
		self.request_open(git);
	}
	if (input::key_pressed(rl::RLKeyboardKey.SPACE)) self.stage_selected(git, now);
	if (input::key_pressed(rl::RLKeyboardKey.D)) self.request_diff(git);
	if (input::key_pressed(rl::RLKeyboardKey.C)) self.request_resolve(git);
	if (input::key_pressed(rl::RLKeyboardKey.H))
	{
		PanelRow* row   = self.selected_row();
		GitEntry* entry = row ? self.entry_for(git, row.entry) : null;
		if (self.pending_history_path.len > 0) self.pending_history_path.free(self.allocator);
		self.pending_history_path = entry ? entry.path.copy(self.allocator) : "";
		self.history_pending = true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.R)) git.refresh_now(now);
	if (input::key_pressed(rl::RLKeyboardKey.B)) self.open_branch_picker(git);
	if (input::key_pressed(rl::RLKeyboardKey.DELETE)) self.begin_discard(git, now);
}

fn void Panel.handle_confirm_key(&self, State* git, double now)
{
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE) || input::key_pressed(rl::RLKeyboardKey.N))
	{
		self.confirm_open = false;
		self.confirm_row = -1;
		return;
	}
	if (input::key_pressed(rl::RLKeyboardKey.Y))
	{
		self.confirm_discard(git, now);
	}
}
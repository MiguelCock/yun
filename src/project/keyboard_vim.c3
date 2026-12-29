module yun::project;

import raylib6::rl;
import yun::card;
import yun::editor;
import yun::input;
import yun::vim;

fn bool shift_down()
{
	return input::key_down(rl::RLKeyboardKey.LEFT_SHIFT) || input::key_down(rl::RLKeyboardKey.RIGHT_SHIFT);
}

fn bool Project.vim_handle_fold_event(&self, FileCard* card, vim::KeyEvent event)
{
	if (!card || !card.buffer) return false;
	if (self.vim_fold_pending)
	{
		self.vim_fold_pending = false;
		if (event.kind != vim::KeyKind.CHAR) return false;
		switch (event.codepoint)
		{
			case 'a':
				(void)editor::fold_toggle_at_cursor(card, self.allocator, null);
				return true;
			case 'c':
				(void)editor::fold_close_at_cursor(card, self.allocator);
				return true;
			case 'o':
				(void)editor::fold_open_at_cursor(card, self.allocator);
				return true;
			case 'M':
				(void)editor::fold_fold_all(card, self.allocator);
				return true;
			case 'R':
				(void)editor::fold_unfold_all(card, self.allocator);
				return true;
			default:
				return true;
		}
	}
	if (event.kind == vim::KeyKind.CHAR && event.codepoint == 'z' && self.vim_state.mode == vim::Mode.NORMAL
		&& self.vim_state.is_idle_normal())
	{
		self.vim_fold_pending = true;
		return true;
	}
	return false;
}

fn bool Project.vim_send_key(&self, FileCard* card, vim::KeyEvent event, double now)
{
	if (self.vim_handle_fold_event(card, event)) return false;
	if (!card || !card.buffer) return false;
	usz previous_line = card.buffer.line_of(card.cursor);
	bool changed = self.vim_state.handle_event(
		card.buffer,
		card.history,
		&card.cursor,
		&card.selection_anchor,
		event,
		now
	);
	if (card.folds)
	{
		editor::fold_sync_card(card, self.allocator);
		usz line = card.buffer.line_of(card.cursor);
		if (card.folds.line_hidden(line)) editor::fold_skip_hidden_cursor(card, line >= previous_line);
	}
	return changed;
}

fn String vim_completion_trigger(String[] triggers, String text)
{
	for (usz t = 0; t < triggers.len; t++)
	{
		if (text.ends_with(triggers[t])) return triggers[t];
	}
	return "";
}

fn bool vim_is_visual_mode(vim::Mode mode)
{
	return mode == vim::Mode.VISUAL || mode == vim::Mode.VISUAL_LINE;
}

fn bool vim_is_insert_like(vim::Mode mode)
{
	return mode == vim::Mode.INSERT || mode == vim::Mode.REPLACE;
}

fn bool Project.vim_copy_visual(&self, FileCard* card)
{
	bool copied = false;
	@pool()
	{
		vim::Range range = vim::visual_selection_range(
			card.buffer,
			card.selection_anchor,
			card.cursor,
			self.vim_state.mode
		);
		if (range.valid && range.end > range.start)
		{
			String text = card.buffer.slice(range.start, range.end - range.start, tmem);
			if (text.len > 0)
			{
				self.set_clipboard(text);
				copied = true;
			}
		}
	};
	return copied;
}

fn bool Project.vim_cut_visual(&self, FileCard* card, double now)
{
	bool cut = false;
	@pool()
	{
		vim::Range range = vim::visual_selection_range(
			card.buffer,
			card.selection_anchor,
			card.cursor,
			self.vim_state.mode
		);
		if (range.valid && range.end > range.start)
		{
			String text = card.buffer.slice(range.start, range.end - range.start, tmem);
			if (text.len > 0) self.set_clipboard(text);
			cut = true;
		}
	};
	if (!cut) return false;
	vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = 'd' };
	return self.vim_send_key(card, event, now);
}

fn void Project.vim_insert_clipboard(
	&self,
	FileCard* card,
	String text,
	double now,
	char* typed,
	usz* typed_len,
	bool* changed
)
{
	usz index = 0;
	while (index < text.len)
	{
		int codepoint = 0;
		usz consumed  = editor::utf8_decode(text, index, &codepoint);
		if (consumed == 0) break;
		index += consumed;
		vim::KeyEvent event = { .kind = vim::KeyKind.CHAR, .codepoint = codepoint };
		if (codepoint == '\n')
		{
			event.kind = vim::KeyKind.ENTER;
			event.codepoint = 0;
		}
		else if (codepoint == '\t')
		{
			event.kind = vim::KeyKind.TAB;
			event.codepoint = 0;
		}
		else if (codepoint < 32 || codepoint == 127)
		{
			continue;
		}
		if (event.kind == vim::KeyKind.CHAR && self.vim_state.mode == vim::Mode.INSERT)
		{
			char[4] encoded;
			int count = editor::utf8_encode(codepoint, &encoded[0]);
			if (*typed_len + (usz)count <= 64)
			{
				for (int i = 0; i < count; i++) typed[*typed_len + (usz)i] = encoded[i];
				*typed_len += (usz)count;
			}
		}
		if (self.vim_send_key(card, event, now)) *changed = true;
	}
}
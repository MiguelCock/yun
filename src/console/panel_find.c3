module yun::console;

import yun::editor;

fn String ConsolePanel.find_query_view(&self)
{
	return (String)self.find_query[0:self.find_len];
}

fn void ConsolePanel.find_close(&self)
{
	self.find_open = false;
	self.find_count = 0;
	self.find_dirty = false;
}

fn void ConsolePanel.find_open_panel(&self)
{
	self.find_open = true;
	self.find_dirty = true;
	self.find_index = 0;
}

fn void ConsolePanel.find_set(&self, String query)
{
	self.find_len = 0;
	for (usz i = 0; i < query.len && self.find_len < FIND_QUERY_MAX; i++)
	{
		self.find_query[self.find_len] = query[i];
		self.find_len++;
	}
	self.find_query[self.find_len] = 0;
	self.find_dirty = true;
}

fn void ConsolePanel.find_backspace(&self)
{
	if (self.find_len == 0) return;
	self.find_len--;
	while (self.find_len > 0 && (((int)self.find_query[self.find_len] & 0xC0) == 0x80)) self.find_len--;
	self.find_query[self.find_len] = 0;
}

fn int lower_ascii(int c)
{
	if (c >= 'A' && c <= 'Z') return c + ('a' - 'A');
	return c;
}

fn void ConsolePanel.find_scan_text(&self, String text, sz line_index, String query)
{
	if (text.len < query.len) return;
	usz limit = text.len - query.len;
	for (usz i = 0; i <= limit; i++)
	{
		bool match = true;
		for (usz j = 0; j < query.len; j++)
		{
			if (lower_ascii((int)text[i + j] & 0xFF) != lower_ascii((int)query[j] & 0xFF))
			{
				match = false;
				break;
			}
		}
		if (!match) continue;
		if (self.find_count < FIND_MAX_MATCHES)
		{
			self.find_matches[self.find_count] = { .line = line_index, .start = i, .len = query.len };
			self.find_count++;
		}
	}
}

fn void ConsolePanel.find_refresh(&self, Console* console)
{
	if (!self.find_open) return;
	int revision = console.terminal_active ? console.terminal.revision : console.buffer.revision;
	if (!self.find_dirty && self.find_revision == revision) return;
	self.find_revision = revision;
	self.find_dirty = false;
	self.find_count = 0;
	if (self.find_len == 0) return;
	String query = self.find_query_view();
	if (console.terminal_active)
	{
		int count = console.terminal.logical_line_count();
		for (int line_index = 0; line_index < count; line_index++)
		{
			@pool()
			{
				String text = console.terminal.line_text_copy(tmem, line_index);
				self.find_scan_text(text, (sz)line_index, query);
			};
		}
	}
	else
	{
		for (sz line_index = 0; line_index < console.buffer.line_count(); line_index++)
		{
			ConsoleLine* line = console.buffer.line_at(line_index);
			self.find_scan_text(line.text, line_index, query);
		}
	}
	if (self.find_count == 0)
	{
		self.find_index = 0;
	}
	else if (self.find_index >= self.find_count)
	{
		self.find_index = self.find_count - 1;
	}
}

fn void ConsolePanel.find_next(&self, Console* console, EditorMetrics metrics, int dir)
{
	self.find_refresh(console);
	if (self.find_count == 0) return;
	int next = self.find_index + dir;
	next = (next % self.find_count + self.find_count) % self.find_count;
	self.find_index = next;
	ConsoleFindMatch match = self.find_matches[next];
	int visible            = self.visible_rows_for(console, metrics);
	int target             = (int)match.line - visible / 2;
	int max                = self.max_scroll(console, metrics);
	if (target < 0) target = 0;
	if (target > max) target = max;
	self.scroll = target;
	self.pinned = false;
}
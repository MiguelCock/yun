module yun::vim;

import raylib6::rl;
import std::core::mem::alloc;

fn String clipboard_get_stub(Allocator allocator)
{
	(void)allocator;
	return "";
}

fn void clipboard_set_stub(String text)
{
	(void)text;
}

fn String clipboard_raylib_get(Allocator allocator)
{
	ZString clip = rl::get_clipboard_text();
	if (!clip) return "";
	String text = clip.str_view();
	if (text.len == 0) return "";
	return text.copy(allocator);
}

fn void clipboard_raylib_set(String text)
{
	@pool()
	{
		rl::set_clipboard_text(text.zstr_tcopy());
	};
}

fn void State.enable_clipboard(&self)
{
	self.clipboard_get = &clipboard_raylib_get;
	self.clipboard_set = &clipboard_raylib_set;
}

fn void register_set(Register* reg, Allocator allocator, String text, bool linewise)
{
	if (reg.text.len) reg.text.free(allocator);
	reg.text = text.len > 0 ? text.copy(allocator) : "";
	reg.valid = true;
	reg.linewise = linewise;
}

fn void State.set_yank_register(&self, String text, bool linewise)
{
	if (self.yank_text.len) self.yank_text.free(self.allocator);
	self.yank_text = text.len > 0 ? text.copy(self.allocator) : "";
	self.yank_valid = true;
	self.yank_linewise = linewise;
}

fn void State.store_clipboard(&self, bool star, String text, bool linewise)
{
	if (star)
	{
		register_set(&self.clipboard_star, self.allocator, text, linewise);
	}
	else
	{
		register_set(&self.clipboard_plus, self.allocator, text, linewise);
	}
	@pool()
	{
		String payload = linewise ? string::format(tmem, "%s\n", text) : text;
		self.clipboard_set(payload);
	};
}

fn void State.store_register(&self, int name, String text, bool linewise, bool yank)
{
	int key = name;
	if (key == '"') key = 0;
	if (key == '_') return;

	if (key >= 'A' && key <= 'Z')
	{
		sz index             = (sz)(key - 'A');
		bool merged_linewise = linewise;
		@pool()
		{
			String merged = text;
			if (self.named[index].valid && self.named[index].text.len > 0)
			{
				if (linewise)
				{
					merged = string::format(tmem, "%s\n%s", self.named[index].text, text);
				}
				else
				{
					merged = string::format(tmem, "%s%s", self.named[index].text, text);
				}
			}
			register_set(&self.named[index], self.allocator, merged, merged_linewise);
			self.set_register(merged, merged_linewise);
			if (yank) self.set_yank_register(merged, merged_linewise);
		};
		return;
	}
	if (key >= 'a' && key <= 'z')
	{
		sz index = (sz)(key - 'a');
		register_set(&self.named[index], self.allocator, text, linewise);
		self.set_register(text, linewise);
		if (yank) self.set_yank_register(text, linewise);
		return;
	}
	if (key == '+' || key == '*')
	{
		self.store_clipboard(key == '*', text, linewise);
		self.set_register(text, linewise);
		if (yank) self.set_yank_register(text, linewise);
		return;
	}
	if (key == '0')
	{
		self.set_yank_register(text, linewise);
		self.set_register(text, linewise);
		return;
	}
	if (key == 0)
	{
		self.set_register(text, linewise);
		if (yank) self.set_yank_register(text, linewise);
		return;
	}
}

fn String State.read_register(&self, int name, Allocator allocator, bool* out_linewise, bool* out_valid)
{
	*out_linewise = false;
	*out_valid = false;
	int key = name;
	if (key == '"') key = 0;
	if (key == '_') return "";
	if (key == 0)
	{
		if (!self.register_valid) return "";
		*out_linewise = self.register_linewise;
		*out_valid = true;
		return self.register_text.copy(allocator);
	}
	if (key == '0')
	{
		if (!self.yank_valid) return "";
		*out_linewise = self.yank_linewise;
		*out_valid = true;
		return self.yank_text.copy(allocator);
	}
	if (key >= 'a' && key <= 'z')
	{
		sz index = (sz)(key - 'a');
		if (!self.named[index].valid) return "";
		*out_linewise = self.named[index].linewise;
		*out_valid = true;
		return self.named[index].text.copy(allocator);
	}
	if (key >= 'A' && key <= 'Z')
	{
		sz index = (sz)(key - 'A');
		if (!self.named[index].valid) return "";
		*out_linewise = self.named[index].linewise;
		*out_valid = true;
		return self.named[index].text.copy(allocator);
	}
	if (key == '+' || key == '*')
	{
		String clip = self.clipboard_get(allocator);
		if (clip.len > 0)
		{
			bool linewise = false;
			if (clip[clip.len - 1] == '\n')
			{
				linewise = true;
				clip = clip[0:clip.len - 1].copy(allocator);
			}
			if (clip.len == 0 && !linewise) return "";
			*out_linewise = linewise;
			*out_valid = true;
			return clip;
		}
		Register stored = key == '+' ? self.clipboard_plus : self.clipboard_star;
		if (!stored.valid) return "";
		*out_linewise = stored.linewise;
		*out_valid = true;
		return stored.text.copy(allocator);
	}
	return "";
}
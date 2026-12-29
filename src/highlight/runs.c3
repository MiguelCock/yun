module yun::highlight;

import std::collections::list;

fn void Highlighter.begin_runs(&self)
{
	self.run_cursor = 0;
	self.semantic_cursor = 0;
	self.last_line_start = 0;
}

fn void Highlighter.runs_for_line(&self, usz line_start, usz line_end, List{Span}* out)
{
	out.clear();
	if (line_end <= line_start) return;
	if (!self.main_stack.is_initialized())
	{
		if (self.allocator)
		{
			self.main_stack.init(self.allocator);
		}
		else
		{
			self.main_stack.init(tmem);
		}
	}
	if (!self.semantic_stack.is_initialized())
	{
		if (self.allocator)
		{
			self.semantic_stack.init(self.allocator);
		}
		else
		{
			self.semantic_stack.init(tmem);
		}
	}

	if (self.run_cursor < 0 || (usz)self.run_cursor > (usz)self.spans.len() || line_start < self.last_line_start)
	{
		self.run_cursor = 0;
		self.semantic_cursor = 0;
	}
	self.last_line_start = line_start;

	while (self.run_cursor < self.spans.len() && (usz)self.spans[self.run_cursor].end <= line_start)
	{
		self.run_cursor++;
	}

	sz first = self.run_cursor;
	sz last  = first;
	while (last < self.spans.len() && (usz)self.spans[last].start < line_end) last++;

	if (self.semantic_cursor < 0 || (usz)self.semantic_cursor > (usz)self.semantic_spans.len())
	{
		self.semantic_cursor = 0;
	}
	while (self.semantic_cursor < self.semantic_spans.len()
		&& (usz)self.semantic_spans[self.semantic_cursor].end <= line_start)
	{
		self.semantic_cursor++;
	}
	sz semantic_first = self.semantic_cursor;
	sz semantic_last  = semantic_first;
	while (semantic_last < self.semantic_spans.len()
		&& (usz)self.semantic_spans[semantic_last].start < line_end) semantic_last++;

	self.main_stack.clear();
	self.semantic_stack.clear();
	sz mi   = first;
	sz si   = semantic_first;
	usz pos = line_start;
	while (pos < line_end)
	{
		while (mi < last && (usz)self.spans[mi].start <= pos)
		{
			if ((usz)self.spans[mi].end > pos) self.main_stack.push(mi);
			mi++;
		}
		while (self.main_stack.len() > 0 && (usz)self.spans[self.main_stack[self.main_stack.len() - 1]].end <= pos)
		{
			(void)self.main_stack.pop();
		}
		while (si < semantic_last && (usz)self.semantic_spans[si].start <= pos)
		{
			if ((usz)self.semantic_spans[si].end > pos) self.semantic_stack.push(si);
			si++;
		}
		while (self.semantic_stack.len() > 0
			&& (usz)self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].end <= pos)
		{
			(void)self.semantic_stack.pop();
		}

		SyntaxRole role = SyntaxRole.TEXT;
		if (self.main_stack.len() > 0)
		{
			role = self.spans[self.main_stack[self.main_stack.len() - 1]].role;
		}
		if (self.semantic_stack.len() > 0)
		{
			role = self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].role;
		}

		usz next = line_end;
		if (mi < last)
		{
			usz s = (usz)self.spans[mi].start;
			if (s > pos && s < next) next = s;
		}
		if (self.main_stack.len() > 0)
		{
			usz e = (usz)self.spans[self.main_stack[self.main_stack.len() - 1]].end;
			if (e > pos && e < next) next = e;
		}
		if (si < semantic_last)
		{
			usz s = (usz)self.semantic_spans[si].start;
			if (s > pos && s < next) next = s;
		}
		if (self.semantic_stack.len() > 0)
		{
			usz e = (usz)self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].end;
			if (e > pos && e < next) next = e;
		}
		if (next <= pos) next = pos + 1;
		if (out.len() > 0 && (*out)[out.len() - 1].role == role)
		{
			(*out)[out.len() - 1].end = (uint)next;
		}
		else
		{
			out.push({ .start = (uint)pos, .end = (uint)next, .role = role });
		}
		pos = next;
	}
}
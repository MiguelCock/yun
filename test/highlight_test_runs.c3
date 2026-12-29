module yun::highlight @test;

import libc;
import std::collections::list;
import tree_sitter;
import yun::text;

fn void test_runs_for_line_matches_reference()
{
	Highlighter highlighter;
	highlighter.spans.init(tmem);
	highlighter.run_cursor = 0;
	highlighter.last_line_start = 0;

	uint seed = 12345;
	for (int i = 0; i < 60; i++)
	{
		seed = seed * 1664525 + 1013904223;
		uint start = seed % 80;
		seed = seed * 1664525 + 1013904223;
		uint end        = start + 1 + (seed % 20);
		SyntaxRole role = (seed % 2 == 0) ? SyntaxRole.KEYWORD : SyntaxRole.NUMBER;
		highlighter.spans.push({ .start = start, .end = end, .role = role });
	}
	libc::qsort(highlighter.spans.entries, (usz)highlighter.spans.size, Span::size, &span_compare);

	List{Span} runs;
	runs.init(tmem);

	for (usz line_start = 0; line_start < 80; line_start += 10)
	{
		usz line_end = line_start + 10;
		highlighter.begin_runs();
		highlighter.runs_for_line(line_start, line_end, &runs);

		usz pos      = line_start;
		sz run_index = 0;
		while (pos < line_end)
		{
			SyntaxRole role = SyntaxRole.TEXT;
			for (sz i = 0; i < highlighter.spans.len(); i++)
			{
				Span s = highlighter.spans[i];
				if ((usz)s.start <= pos && (usz)s.end > pos) role = s.role;
			}
			usz next = pos + 1;
			while (next < line_end)
			{
				SyntaxRole edge = SyntaxRole.TEXT;
				for (sz i = 0; i < highlighter.spans.len(); i++)
				{
					Span s = highlighter.spans[i];
					if ((usz)s.start <= next && (usz)s.end > next) edge = s.role;
				}
				if (edge != role) break;
				next++;
			}
			assert(run_index < runs.len());
			assert((usz)runs[run_index].start == pos);
			assert((usz)runs[run_index].end == next);
			assert(runs[run_index].role == role);
			run_index++;
			pos = next;
		}
		assert(run_index == runs.len());
	}

	runs.free();
	highlighter.spans.free();
}

fn void test_runs_for_line_covers_plain_text()
{
	Highlighter highlighter;
	highlighter.spans.init(tmem);
	highlighter.semantic_spans.init(tmem);
	highlighter.begin_runs();

	List{Span} runs;
	runs.init(tmem);

	highlighter.runs_for_line(0, 5, &runs);
	assert(runs.len() == 1);
	assert((usz)runs[0].start == 0);
	assert((usz)runs[0].end == 5);
	assert(runs[0].role == SyntaxRole.TEXT);

	highlighter.spans.push({ .start = 2, .end = 4, .role = SyntaxRole.KEYWORD });
	highlighter.begin_runs();
	highlighter.runs_for_line(0, 5, &runs);
	assert(runs.len() == 3);
	assert((usz)runs[0].start == 0);
	assert((usz)runs[0].end == 2);
	assert(runs[0].role == SyntaxRole.TEXT);
	assert((usz)runs[1].start == 2);
	assert((usz)runs[1].end == 4);
	assert(runs[1].role == SyntaxRole.KEYWORD);
	assert((usz)runs[2].start == 4);
	assert((usz)runs[2].end == 5);
	assert(runs[2].role == SyntaxRole.TEXT);

	runs.free();
	highlighter.spans.free();
	highlighter.semantic_spans.free();
}
macro SyntaxRole reference_role(highlighter, pos)
{
	SyntaxRole role = SyntaxRole.TEXT;
	for (sz i = 0; i < (highlighter).spans.len(); i++)
	{
		Span s = (highlighter).spans[i];
		if (s.start <= (pos) && s.end > (pos)) role = s.role;
	}
	for (sz i = 0; i < (highlighter).semantic_spans.len(); i++)
	{
		Span s = (highlighter).semantic_spans[i];
		if (s.start <= (pos) && s.end > (pos)) role = s.role;
	}
	return role;
}

fn void test_runs_for_line_semantic_matches_reference()
{
	Highlighter highlighter;
	highlighter.spans.init(tmem);
	highlighter.semantic_spans.init(tmem);
	highlighter.begin_runs();

	uint seed = 98765;
	for (int i = 0; i < 50; i++)
	{
		seed = seed * 1664525 + 1013904223;
		uint start = seed % 80;
		seed = seed * 1664525 + 1013904223;
		uint end        = start + 1 + (seed % 18);
		SyntaxRole role = (seed % 3 == 0) ? SyntaxRole.KEYWORD
			: (seed % 3 == 1) ? SyntaxRole.NUMBER
			: SyntaxRole.STRING;
		highlighter.spans.push({ .start = start, .end = end, .role = role });
	}
	seed = 424242;
	for (int i = 0; i < 18; i++)
	{
		seed = seed * 1664525 + 1013904223;
		uint start = seed % 80;
		seed = seed * 1664525 + 1013904223;
		uint end        = start + 1 + (seed % 10);
		SyntaxRole role = (seed % 2 == 0) ? SyntaxRole.TYPE : SyntaxRole.PARAMETER;
		highlighter.semantic_spans.push({ .start = start, .end = end, .role = role });
	}
	libc::qsort(highlighter.spans.entries, (usz)highlighter.spans.size, Span::size, &span_compare);
	libc::qsort(highlighter.semantic_spans.entries, (usz)highlighter.semantic_spans.size, Span::size, &span_compare);

	List{Span} runs;
	runs.init(tmem);
	for (usz line_start = 0; line_start < 80; line_start += 10)
	{
		usz line_end = line_start + 10;
		highlighter.begin_runs();
		highlighter.runs_for_line(line_start, line_end, &runs);
		usz pos      = line_start;
		sz run_index = 0;
		while (pos < line_end)
		{
			SyntaxRole role = reference_role(highlighter, pos);
			usz next        = pos + 1;
			while (next < line_end && reference_role(highlighter, next) == role) next++;
			assert(run_index < runs.len());
			assert((usz)runs[run_index].start == pos);
			assert((usz)runs[run_index].end == next);
			assert(runs[run_index].role == role);
			run_index++;
			pos = next;
		}
		assert(run_index == runs.len());
	}

	runs.free();
	highlighter.spans.free();
	highlighter.semantic_spans.free();
}

fn void test_incremental_parse_matches_full_parse()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "// note\nfn int main() { return 0; }\n");
		Highlighter* highlighter = create(tmem, &table, "sample.c3");
		assert(highlighter != null);
		highlighter.ensure_parsed();

		(void)table.insert(0, "// added\n");
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);

		(void)table.delete(0, 9);
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);

		(void)table.insert(table.length(), "int value = 42;\n");
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);

		(void)table.delete(0, 12);
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);

		(void)table.insert(5, "é");
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);

		String source = table.slice(0, table.length(), tmem);
		assert(highlighter.source.compare_to(source) == 0);

		(void)table.insert(0, "a");
		(void)table.insert(0, "b");
		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.parsed_edit_count == table.edit_count);
		source = table.slice(0, table.length(), tmem);
		assert(highlighter.source.compare_to(source) == 0);

		Highlighter* fresh = create(tmem, &table, "sample.c3");
		assert(fresh != null);
		fresh.ensure_parsed();
		assert(highlighter.spans.len() == fresh.spans.len());
		for (sz i = 0; i < highlighter.spans.len(); i++)
		{
			Span a = highlighter.spans[i];
			Span b = fresh.spans[i];
			assert(a.start == b.start && a.end == b.end && a.role == b.role);
		}

		List{Span} runs_a;
		runs_a.init(tmem);
		List{Span} runs_b;
		runs_b.init(tmem);
		highlighter.begin_runs();
		fresh.begin_runs();
		usz lines = table.line_count();
		for (usz line = 0; line < lines; line++)
		{
			usz start = table.line_start(line);
			usz end   = line + 1 < lines ? table.line_start(line + 1) : table.length();
			highlighter.runs_for_line(start, end, &runs_a);
			fresh.runs_for_line(start, end, &runs_b);
			assert(runs_a.len() == runs_b.len());
			for (sz i = 0; i < runs_a.len(); i++)
			{
				Span a = runs_a[i];
				Span b = runs_b[i];
				assert(a.start == b.start && a.end == b.end && a.role == b.role);
			}
		}
		runs_a.free();
		runs_b.free();
		destroy(fresh, tmem);
		destroy(highlighter, tmem);
		table.destroy();
	};
}

fn void test_mark_dirty_without_edit_skips_reparse()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "int x = 1;\n");
		Highlighter* highlighter = create(tmem, &table, "sample.c");
		assert(highlighter != null);
		highlighter.ensure_parsed();
		TSTree* tree  = highlighter.tree;
		char* data    = highlighter.source_data;
		sz span_count = highlighter.spans.len();

		highlighter.mark_dirty();
		highlighter.ensure_parsed();
		assert(highlighter.tree == tree);
		assert(highlighter.source_data == data);
		assert(highlighter.spans.len() == span_count);
		assert(!highlighter.dirty);
		assert(highlighter.source_matches(&table));

		destroy(highlighter, tmem);
		table.destroy();
	};
}
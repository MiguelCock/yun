module yun::markdown @test;

import std::collections::list;
import std::core::mem;
import yun::text;

fn void test_parse_blocks()
{
	@pool()
	{
		MdDocument* doc = parse(
			tmem,
			"# Title\n\nA paragraph\nline two.\n\n- one\n- two\n\n1. first\n2. second\n\n> quoted\n\n---\n\n```c\nint x = 1;\n```\n"
		);

		int headings = 0;
		int paras    = 0;
		int lists    = 0;
		int quotes   = 0;
		int rules    = 0;
		int codes    = 0;
		foreach (MdBlock b : doc.blocks)
		{
			if (b.kind == MdBlockKind.HEADING)
			{
				headings++;
			}
			else if (b.kind == MdBlockKind.PARAGRAPH)
			{
				paras++;
			}
			else if (b.kind == MdBlockKind.LIST_ITEM)
			{
				lists++;
			}
			else if (b.kind == MdBlockKind.QUOTE)
			{
				quotes++;
			}
			else if (b.kind == MdBlockKind.RULE)
			{
				rules++;
			}
			else if (b.kind == MdBlockKind.CODE)
			{
				codes++;
			}
		}
		assert(headings == 1);
		assert(paras == 1);
		assert(lists == 4);
		assert(quotes == 1);
		assert(rules == 1);
		assert(codes == 1);

		foreach (MdBlock b : doc.blocks)
		{
			if (b.kind == MdBlockKind.HEADING)
			{
				assert(b.level == 1);
				assert(b.text.compare_to("Title") == 0);
			}
			else if (b.kind == MdBlockKind.PARAGRAPH)
			{
				assert(b.text.compare_to("A paragraph line two.") == 0);
			}
			else if (b.kind == MdBlockKind.CODE)
			{
				assert(b.language.compare_to("c") == 0);
				assert(b.text.compare_to("int x = 1;\n") == 0);
			}
			else if (b.kind == MdBlockKind.QUOTE)
			{
				assert(b.text.compare_to("quoted") == 0);
			}
		}

		free_document(doc, tmem);
	};
}

fn void test_heading_levels_and_lists()
{
	@pool()
	{
		String src      = "## Two\n### Three\n\n1. a\n2. b\n  - nested\n";
		MdDocument* doc = parse(tmem, src);
		int two         = 0;
		int three       = 0;
		int ordered     = 0;
		int nested      = 0;
		foreach (MdBlock b : doc.blocks)
		{
			if (b.kind == MdBlockKind.HEADING && b.level == 2) two++;
			if (b.kind == MdBlockKind.HEADING && b.level == 3) three++;
			if (b.kind == MdBlockKind.LIST_ITEM && b.ordered) ordered++;
			if (b.kind == MdBlockKind.LIST_ITEM && !b.ordered && b.level > 1) nested++;
		}
		assert(two == 1);
		assert(three == 1);
		assert(ordered == 2);
		assert(nested == 1);
		free_document(doc, tmem);
	};
}

fn void test_parse_inlines()
{
	@pool()
	{
		List{MdInline} inlines;
		parse_inlines(tmem, "a **b** c *d* `e` [f](http://x)", &inlines);

		bool strong = false;
		bool em     = false;
		bool code   = false;
		bool link   = false;
		foreach (MdInline in : inlines)
		{
			if (in.style == MdStyle.STRONG)
			{
				strong = true;
				assert(in.text.compare_to("b") == 0);
			}
			else if (in.style == MdStyle.EM)
			{
				em = true;
				assert(in.text.compare_to("d") == 0);
			}
			else if (in.style == MdStyle.CODE)
			{
				code = true;
				assert(in.text.compare_to("e") == 0);
			}
			else if (in.style == MdStyle.LINK)
			{
				link = true;
				assert(in.text.compare_to("f") == 0);
			}
		}
		assert(strong);
		assert(em);
		assert(code);
		assert(link);
		inlines.free();
	};
}

fn void test_layout_wraps_and_scales()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "hello world hello world hello world\n");
		MdLayout* l     = layout(tmem, doc, 10.0f, 1.0f, 10.0f, 10.0f);
		assert(l.runs.len() > 1);
		assert(l.height > 0.0f);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
	@pool()
	{
		MdDocument* doc = parse(tmem, "# Big\n");
		MdLayout* l     = layout(tmem, doc, 80.0f, 1.0f, 10.0f, 10.0f);
		bool scaled     = false;
		foreach (MdRun run : l.runs)
		{
			if (run.style == MdStyle.HEADING && run.size > 10.0f) scaled = true;
		}
		assert(scaled);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_layout_code_no_wrap()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "```\nthis is a very long code line that should not wrap at all\n```\n");
		MdLayout* l     = layout(tmem, doc, 8.0f, 1.0f, 10.0f, 10.0f);
		int code_runs   = 0;
		foreach (MdRun run : l.runs)
		{
			if (run.style == MdStyle.CODE) code_runs++;
		}
		assert(code_runs == 1);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_block_anchors()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "# A\n\nB\n");
		MdLayout* l     = layout(tmem, doc, 80.0f, 1.0f, 10.0f, 10.0f);
		assert(l.anchors.len() == 2);
		assert(l.anchors[0].offset == 0);
		assert(l.anchors[1].offset > l.anchors[0].offset);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_is_markdown_path()
{
	assert(is_markdown_path("README.md"));
	assert(is_markdown_path("doc.markdown"));
	assert(!is_markdown_path("main.c"));
}

fn void test_utf8_columns()
{
	assert(utf8_columns("abc") == 3);
	assert(utf8_columns("éé") == 2);
	assert(utf8_columns("aé") == 2);
	assert(utf8_next("é", 0) == 2);
	assert(utf8_next("abc", 0) == 1);
}

fn void test_layout_code_block_empty_lines()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "```\n\nfirst\n\nsecond\n```\n");
		MdLayout* l     = layout(tmem, doc, 80.0f, 8.0f, 10.0f, 10.0f);
		int code_runs   = 0;
		foreach (MdRun run : l.runs)
		{
			if (run.style != MdStyle.CODE) continue;
			code_runs++;
			assert(run.src_end >= run.src_start);
			assert(run.text.len > 0);
		}
		assert(code_runs == 2);
		assert(l.height > 0.0f);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_layout_wraps_utf8_by_columns()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "ééé ééé ééé\n");
		MdLayout* l     = layout(tmem, doc, 4.0f, 1.0f, 10.0f, 10.0f);
		assert(l.runs.len() == 3);
		foreach (MdRun run : l.runs)
		{
			assert(((int)run.text[0] & 0xC0) != 0x80);
			assert(utf8_columns(run.text) <= 4);
		}
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_parse_unterminated_fence()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "```\ncode\n");
		int codes       = 0;
		foreach (MdBlock b : doc.blocks)
		{
			if (b.kind != MdBlockKind.CODE) continue;
			codes++;
			assert(b.text.compare_to("code\n") == 0);
		}
		assert(codes == 1);
		free_document(doc, tmem);
	};
}

fn void test_view_rebuilds_on_line_height()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "# A\n\nhello\n");
		View* view = view_create(tmem);
		view_ensure(view, &t, 80.0f, 8.0f, 10.0f, 10.0f);
		float first = view.layout.height;
		view_ensure(view, &t, 80.0f, 8.0f, 10.0f, 20.0f);
		assert(view.layout.height > first);
		view_destroy(view, tmem);
		t.destroy();
	};
}

fn void test_parse_table()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "| Name | Type |\n| :--- | ---: |\n| x | i32 |\n\nAfter\n");
		assert(doc.blocks.len() == 2);
		assert(doc.blocks[0].kind == MdBlockKind.TABLE);
		assert(doc.blocks[0].text.compare_to("| Name | Type |\n| :--- | ---: |\n| x | i32 |\n") == 0);
		assert(doc.blocks[1].kind == MdBlockKind.PARAGRAPH);
		assert(doc.blocks[1].text.compare_to("After") == 0);
		free_document(doc, tmem);
	};
}

fn void test_table_cells_and_alignment()
{
	@pool()
	{
		List{String} cells;
		cells.init(tmem);
		split_table_row("| a | b\\|c |", &cells);
		assert(cells.len() == 2);
		assert(cells[0].compare_to("a") == 0);
		assert(cells[1].compare_to("b\\|c") == 0);

		List{MdAlign} aligns;
		aligns.init(tmem);
		split_table_row("| :--- | :--: | ---: |", &cells);
		assert(table_delimiter(&cells, &aligns));
		assert(aligns.len() == 3);
		assert(aligns[0] == MdAlign.LEFT);
		assert(aligns[1] == MdAlign.CENTER);
		assert(aligns[2] == MdAlign.RIGHT);

		cells.free();
		aligns.free();
	};
}

fn void test_malformed_table_is_a_paragraph()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "a | b\nnot a delimiter\n");
		assert(doc.blocks.len() == 1);
		assert(doc.blocks[0].kind == MdBlockKind.PARAGRAPH);
		free_document(doc, tmem);
	};
}

fn void test_layout_table()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "| A | B |\n| --- | --- |\n| one | two |\n| **bold** | `code` |\n");
		MdLayout* l     = layout(tmem, doc, 160.0f, 8.0f, 10.0f, 10.0f);

		int headers = 0;
		int borders = 0;
		foreach (MdRect r : l.rects)
		{
			if (r.kind == MdRectKind.TABLE_HEADER) headers++;
			if (r.kind == MdRectKind.TABLE_BORDER) borders++;
		}
		assert(headers == 1);
		assert(borders >= 4);

		bool strong = false;
		bool code   = false;
		foreach (MdRun run : l.runs)
		{
			if (run.style == MdStyle.STRONG && run.text.compare_to("bold") == 0) strong = true;
			if (run.style == MdStyle.CODE && run.text.compare_to("code") == 0) code = true;
		}
		assert(strong);
		assert(code);
		assert(l.height > 0.0f);

		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_table_wraps_in_narrow_cards()
{
	@pool()
	{
		MdDocument* doc = parse(tmem, "| A | B |\n| --- | --- |\n| this is a long cell | second cell |\n");
		MdLayout* l     = layout(tmem, doc, 20.0f, 8.0f, 10.0f, 10.0f);
		assert(l.height > 20.0f);
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_table_utf8_columns()
{
	assert(inline_columns(tmem, "éé") == 2);
	assert(inline_columns(tmem, "**é**") == 1);
}

fn void test_table_alignment_runs()
{
	@pool()
	{
		MdLayout l;
		l.runs.init(tmem);
		l.runs.push({ .text = "x", .x = 0.0f, .y = 0.0f });
		align_runs(&l, 0, 0.0f, 10.0f, MdAlign.RIGHT, 1.0f);
		assert(l.runs[0].x == 9.0f);
		l.runs[0].x = 0.0f;
		align_runs(&l, 0, 0.0f, 10.0f, MdAlign.CENTER, 1.0f);
		assert(l.runs[0].x == 4.5f);
		l.runs.free();
	};
}
fn void test_view_reuses_document_on_relayout()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "# A\n\nhello **world**\n");
		View* view = view_create(tmem);
		view_ensure(view, &t, 80.0f, 8.0f, 10.0f, 10.0f);
		MdDocument* first_doc  = view.doc;
		MdLayout* first_layout = view.layout;
		assert(first_doc != null && first_layout != null);
		assert(first_doc.blocks.len() == 2);

		view_ensure(view, &t, 60.0f, 8.0f, 10.0f, 10.0f);
		assert(view.doc == first_doc);
		assert(view.layout != first_layout);
		assert(view.layout != null);

		MdDocument* doc_after  = view.doc;
		MdLayout* layout_after = view.layout;
		view_mark_dirty(view);
		view_ensure(view, &t, 60.0f, 8.0f, 10.0f, 10.0f);
		assert(view.doc == doc_after);
		assert(view.layout == layout_after);
		assert(!view.dirty);

		(void)t.insert(0, "# B\n\n");
		view_mark_dirty(view);
		view_ensure(view, &t, 60.0f, 8.0f, 10.0f, 10.0f);
		assert(view.doc != doc_after);
		assert(view.layout != layout_after);
		assert(view.doc.blocks.len() == 3);
		assert(view.doc.blocks[0].text.compare_to("B") == 0);

		view_destroy(view, tmem);
		t.destroy();
	};
}

fn void test_view_invalidates_replaced_table()
{
	@pool()
	{
		PieceTable t;
		t.init_from_buffer(tmem, "# Original\n");
		View* view = view_create(tmem);
		view_ensure(view, &t, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(view.doc.blocks[0].text.compare_to("Original") == 0);

		PieceTable replacement;
		replacement.init_from_buffer(tmem, "# Replaced\n");
		t.destroy();
		t = replacement;
		view_mark_dirty(view);
		view_ensure(view, &t, 80.0f, 8.0f, 10.0f, 10.0f);
		assert(view.doc.blocks.len() == 1);
		assert(view.doc.blocks[0].text.compare_to("Replaced") == 0);
		assert(view.layout != null);

		view_destroy(view, tmem);
		t.destroy();
	};
}

fn void test_view_block_offset_matches_linear()
{
	@pool()
	{
		MdDocument* doc = parse(
			tmem,
			"# A\n\npara\n\n- one\n- two\n\n> quote\n\n```\ncode\n```\n\n| x | y |\n| --- | --- |\n| 1 | 2 |\n"
		);
		MdLayout* l = layout(tmem, doc, 80.0f, 8.0f, 10.0f, 10.0f);
		View view   = { .layout = l };
		for (float y = -4.0f; y < l.height + 20.0f; y += 3.5f)
		{
			usz expected = 0;
			foreach (MdAnchor a : l.anchors)
			{
				if (a.y <= y)
				{
					expected = a.offset;
				}
				else
				{
					break;
				}
			}
			assert(view_block_offset_at(&view, y) == expected);
		}
		free_layout(l, tmem);
		free_document(doc, tmem);
	};
}

fn void test_ordered_list_markers_freed_with_layout()
{
	@pool()
	{
		TrackingAllocator tracker;
		tracker.init(mem);
		defer tracker.free();
		Allocator alloc = &tracker;
		PieceTable table;
		table.init_from_buffer(alloc, "1. one\n2. two\n3. three\n");
		View* view = view_create(alloc);
		view_ensure(view, &table, 80.0f, 8.0f, 10.0f, 10.0f);
		view_ensure(view, &table, 90.0f, 8.0f, 10.0f, 10.0f);
		view_ensure(view, &table, 100.0f, 8.0f, 10.0f, 10.0f);
		view_destroy(view, alloc);
		table.destroy();
		assert(tracker.allocation_count() == 0);
	};
}
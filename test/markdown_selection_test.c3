module yun::markdown @test;

import raylib6::rl;
import std::math;
import yun::input;
import yun::markdown_selection_helpers;
import yun::test_support;
import yun::text;
import yun::ui;

fn void test_markdown_preview_selection_layout_and_copy()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(
			tmem,
			"# Title\n\nHello world and more words.\n\n- item one\n- item two\n\n```c3\nint x = 1;\n```\n"
		);
		defer table.destroy();
		View* view = view_create(tmem);
		defer view_destroy(view, tmem);
		float height = view_content_height(view, &table, 240.0f, 8.0f, 10.0f, 10.0f);
		assert(height > 0.0f);
		view_selection_select_all(view);
		assert(view_selection_has(view));
		String all = view_selection_text(view, tmem);
		assert(all.contains("Title"));
		assert(all.contains("Hello world and more words."));
		assert(all.contains("item one"));
		assert(all.contains("int x = 1;"));

		view_selection_clear(view);
		assert(!view_selection_has(view));
		MdRun* title = markdown_selection_helpers::find_run(view, "Title");
		assert(title != null);
		bool started = view_selection_pointer_begin(view, title.x + 4.0f, title.y + title.size * 0.5f, 2, false);
		assert(started);
		assert(view_selection_text(view, tmem).compare_to("Title") == 0);
		view_selection_clear(view);
		started = view_selection_pointer_begin(view, title.x + 4.0f, title.y + title.size * 0.5f, 3, false);
		assert(started);
		assert(view_selection_text(view, tmem).contains("Title"));

		MdRun* world = markdown_selection_helpers::find_run(view, "world");
		assert(world != null);
		view_selection_clear(view);
		started = view_selection_pointer_begin(view, world.x + 4.0f, world.y + world.size * 0.5f, 2, false);
		assert(started);
		assert(view_selection_text(view, tmem).compare_to("world") == 0);

		view_selection_clear(view);
		started = view_selection_pointer_begin(view, 4.0f, 5.0f, 1, false);
		assert(!started && view_selection_pointer_active(view));
		assert(view_selection_click_to_editor_pending(view));
		assert(view_selection_pointer_drag(view, 80.0f, 5.0f, 1.0f));
		assert(!view_selection_click_to_editor_pending(view));
		assert(view_selection_pointer_release(view, 80.0f, 5.0f, 1.0f));
		String dragged = view_selection_text(view, tmem);
		assert(dragged.contains("Title"));
		assert(!view_selection_pointer_active(view));

		view_selection_clear(view);
		assert(!view_selection_pointer_begin(view, 4.0f, 5.0f, 1, false));
		assert(view_selection_click_to_editor_pending(view));
		assert(!view_selection_pointer_release(view, 4.0f, 5.0f, 1.0f));
		assert(!view_selection_click_to_editor_pending(view));
		assert(!view_selection_has(view));

		view_selection_clear(view);
		assert(view_selection_pointer_begin(view, title.x + 4.0f, title.y + title.size * 0.5f, 2, false));
		assert(!view_selection_click_to_editor_pending(view));
		assert(view_selection_pointer_begin(view, title.x + 30.0f, title.y + title.size * 0.5f, 1, true));
		assert(!view_selection_click_to_editor_pending(view));
		assert(view_selection_has(view));
	};
}

fn void test_markdown_preview_selection_keyboard_and_word_geometry()
{
	@pool()
	{
		defer input::virtual_activate(false);
		PieceTable table;
		table.init_from_buffer(tmem, "alpha beta gamma\n\nsecond line\n");
		defer table.destroy();
		View* view = view_create(tmem);
		defer view_destroy(view, tmem);
		view_content_height(view, &table, 200.0f, 8.0f, 10.0f, 10.0f);
		MdRun* beta = markdown_selection_helpers::find_run(view, "beta");
		assert(beta != null);
		bool started = view_selection_pointer_begin(view, beta.x + 4.0f, beta.y + beta.size * 0.5f, 2, false);
		assert(started);
		assert(view_selection_text(view, tmem).compare_to("beta") == 0);
		test_support::input_press_key(rl::RLKeyboardKey.RIGHT, false, true);
		ui::SelectableTextKeyResult key = view_selection_handle_keyboard(view);
		assert(key.handled && !key.copy);
		assert(view_selection_text(view, tmem).compare_to("beta ") == 0);
		view_selection_clear(view);
		test_support::input_press_key(rl::RLKeyboardKey.A, true, false);
		key = view_selection_handle_keyboard(view);
		assert(key.handled && view_selection_has(view));
		assert(view_selection_text(view, tmem).contains("second line"));
	};
}

fn void test_markdown_preview_selection_ordered_list_and_positioned_spacing()
{
	@pool()
	{
		PieceTable table;
		table.init_from_buffer(tmem, "1. first item\n2. second item\n\n> quoted text\n\n- bullet item\n");
		defer table.destroy();
		View* view = view_create(tmem);
		defer view_destroy(view, tmem);
		float height = view_content_height(view, &table, 320.0f, 8.0f, 10.0f, 10.0f);
		assert(height > 0.0f);
		view_selection_select_all(view);
		String all = view_selection_text(view, tmem);
		assert(all.contains("1. first item"));
		assert(all.contains("2. second item"));
		assert(!all.contains("1.first"));
		assert(!all.contains("2.second"));
		assert(all.contains("quoted text"));
		assert(all.contains("bullet item"));
		String plain  = ui::selectable_text_layout_text(&view.selection.layout);
		MdRun* first  = markdown_selection_helpers::find_run(view, "first");
		MdRun* quoted = markdown_selection_helpers::find_run(view, "quoted");
		MdRun* bullet = markdown_selection_helpers::find_run(view, "bullet");
		assert(first != null && quoted != null && bullet != null);

		usz first_offset  = 0;
		usz quoted_offset = 0;
		usz bullet_offset = 0;
		bool found_first  = false;
		bool found_quoted = false;
		bool found_bullet = false;
		if (try idx = plain.index_of("first"))
		{
			first_offset = (usz)idx;
			found_first = true;
		}
		if (try idx = plain.index_of("quoted"))
		{
			quoted_offset = (usz)idx;
			found_quoted = true;
		}
		if (try idx = plain.index_of("bullet"))
		{
			bullet_offset = (usz)idx;
			found_bullet = true;
		}
		assert(found_first && found_quoted && found_bullet);
		float y       = 0.0f;
		float h       = 0.0f;
		float first_x = ui::selectable_text_x_for_offset(&view.selection.layout, first_offset, &y, &h);
		assert(math::abs(first_x - first.x) < 0.01f);
		float quoted_x = ui::selectable_text_x_for_offset(&view.selection.layout, quoted_offset, &y, &h);
		assert(math::abs(quoted_x - quoted.x) < 0.01f);
		float bullet_x = ui::selectable_text_x_for_offset(&view.selection.layout, bullet_offset, &y, &h);
		assert(math::abs(bullet_x - bullet.x) < 0.01f);
	};
}
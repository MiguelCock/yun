module yun::project @test;

import raylib6::rl;
import std::math::geometry;
import yun::canvas;
import yun::card;
import yun::config;
import yun::editor;
import yun::editor_test_helpers;
import yun::input;
import yun::keymap;
import yun::markdown;
import yun::markdown_selection_helpers;
import yun::test_support;
import yun::ui;

macro void preview_pointer_frame(p, canvas, km, metrics, x, y, down, pressed, released)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, rl::get_time());
	input.set_button(rl::RLMouseButton.LEFT, down, pressed, released);
	ui::interaction_begin_frame(input);
	p.update(canvas, km, false, metrics, false, null);
}

fn void test_project_preview_selection_and_click_to_editor()
{
	test_support::reset_editor();
	defer test_support::reset_editor();
	defer ui::interaction_reset();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "project-preview-selection");
		defer test_support::temp_dir_cleanup(&tmp);
		Project p;
		int index = editor_test_helpers::open_editor_fixture(
			&p,
			&tmp,
			tmem,
			"doc.md",
			"# Title\n\nHello world and more words.\n\nSecond block\n"
		);
		defer p.destroy();
		FileCard* card = &p.cards[index];
		card.rect = { .x = 100.0f, .y = 100.0f, .width = 360.0f, .height = 260.0f };
		EditorMetrics metrics = editor::default_metrics();
		p.set_editor_metrics(metrics);
		p.toggle_preview(index);
		assert(card.preview && card.view != null);
		Rect area = editor::inner_rect(card.rect, metrics);
		(void)markdown::view_content_height(
			card.view,
			card.buffer,
			area.width,
			metrics.char_width,
			metrics.font_size,
			metrics.line_height
		);
		markdown::MdRun* world = markdown_selection_helpers::find_run(card.view, "world");
		markdown::MdRun* hello = markdown_selection_helpers::find_run(card.view, "Hello");
		markdown::MdRun* more  = markdown_selection_helpers::find_run(card.view, "more");
		markdown::MdRun* block = markdown_selection_helpers::find_run(card.view, "Second");
		assert(world != null && hello != null && more != null && block != null);
		float wx = area.x + world.x + 4.0f;
		float wy = area.y + world.y + world.size * 0.5f;
		float hx = area.x + hello.x + 2.0f;
		float hy = area.y + hello.y + hello.size * 0.5f;
		float mx = area.x + more.x + 4.0f * metrics.char_width - 1.0f;
		float my = area.y + more.y + more.size * 0.5f;
		float bx = area.x + block.x + 4.0f;
		float by = area.y + block.y + block.size * 0.5f;

		config::Config cfg;
		cfg.init(tmem);
		defer cfg.destroy();
		cfg.reset();
		keymap::Keymap km;
		km.init(tmem);
		defer km.destroy();
		km.build(&cfg);
		Canvas canvas;
		canvas.init();
		canvas.camera = {
			.offset = { 0.0f, 0.0f },
			.target = { 0.0f, 0.0f },
			.rotation = 0.0f,
			.zoom = 1.0f,
		};
		canvas.target = canvas.camera;
		p.ensure_grid();
		p.content_bounds_valid = true;
		p.editing = true;
		p.focused = index;
		p.selected = index;
		p.last_click_time = -1000.0;
		p.click_count = 0;

		preview_pointer_frame(&p, &canvas, &km, metrics, wx, wy, true, true, false);
		assert(card.preview);
		assert(markdown::view_selection_pointer_active(card.view));
		assert(p.preview_click_index == -1);
		preview_pointer_frame(&p, &canvas, &km, metrics, wx, wy, false, false, true);
		assert(p.preview_click_index == index);
		assert(card.preview);
		assert(p.preview_click_index == index);
		assert(!markdown::view_selection_has(card.view));
		assert(!p.has_selection());

		p.last_click_time = rl::get_time();
		p.last_click_pos = { wx, wy };
		preview_pointer_frame(&p, &canvas, &km, metrics, wx, wy, true, true, false);
		assert(p.click_count == 2);
		assert(card.preview);
		assert(p.preview_click_index < 0);
		preview_pointer_frame(&p, &canvas, &km, metrics, wx, wy, false, false, true);
		assert(card.preview);
		assert(markdown::view_selection_has(card.view));
		assert(p.has_selection());
		@pool()
		{
			assert(markdown::view_selection_text(card.view, tmem).compare_to("world") == 0);
		};

		markdown::view_selection_clear(card.view);
		p.last_click_time = -1000.0;
		p.click_count = 0;
		preview_pointer_frame(&p, &canvas, &km, metrics, hx, hy, true, true, false);
		preview_pointer_frame(&p, &canvas, &km, metrics, mx, my, true, false, false);
		preview_pointer_frame(&p, &canvas, &km, metrics, mx, my, false, false, true);
		assert(card.preview);
		assert(p.preview_click_index < 0);
		assert(markdown::view_selection_has(card.view));
		@pool()
		{
			String selected = markdown::view_selection_text(card.view, tmem);
			assert(selected.contains("Hello"));
			assert(selected.contains("world"));
			assert(selected.contains("more"));
		};
		assert(p.copy_selection());
		assert(p.clipboard.compare_to(markdown::view_selection_text(card.view, tmem)) == 0);

		p.last_click_time = -1000.0;
		p.click_count = 0;
		usz expected_offset = markdown::view_block_offset_at(card.view, block.y + block.size * 0.5f);
		preview_pointer_frame(&p, &canvas, &km, metrics, bx, by, true, true, false);
		assert(!markdown::view_selection_has(card.view));
		preview_pointer_frame(&p, &canvas, &km, metrics, bx, by, false, false, true);
		assert(card.preview);
		assert(p.preview_click_index == index);
		p.update_preview_click_pending(p.preview_click_time + 1.0, metrics);
		assert(!card.preview);
		assert(card.cursor == expected_offset && card.selection_anchor == expected_offset);

		p.toggle_preview(index);
		assert(card.preview && card.view != null);
		markdown::view_selection_clear(card.view);
		p.last_click_time = -1000.0;
		p.click_count = 0;
		preview_pointer_frame(&p, &canvas, &km, metrics, bx, by, true, true, false);
		preview_pointer_frame(&p, &canvas, &km, metrics, bx, by, false, false, true);
		assert(card.preview && p.preview_click_index == index);
		test_support::input_press_key(rl::RLKeyboardKey.A);
		p.handle_keyboard(&km, false, metrics, null);
		assert(!card.preview && p.preview_click_index < 0);
		input::virtual_activate(false);
	};
}
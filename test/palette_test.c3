module yun::palette @test;

import raylib6::rl;
import std::math::geometry;
import yun::commands;
import yun::test_support;
import yun::ui;

fn void test_filter_empty_lists_all()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.filter();
		assert(p.results.len() == (sz)commands::command_count());
		assert(p.selected == 0);
	};
}

fn void test_filter_matches()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.append_codepoint('s');
		p.append_codepoint('a');
		p.append_codepoint('v');
		p.append_codepoint('e');
		p.filter();
		assert(p.results.len() == 1);
		assert(p.selected_command() == (int)commands::CommandId.SAVE);
	};
}

fn void test_filter_no_match()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.append_codepoint('z');
		p.append_codepoint('z');
		p.filter();
		assert(p.results.len() == 0);
		assert(p.selected_command() == -1);
	};
}

fn void test_recent_ordering()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.record(commands::CommandId.SAVE);
		p.filter();
		assert(p.results[0] == (int)commands::CommandId.SAVE);

		p.record(commands::CommandId.OPEN);
		p.filter();
		assert(p.results[0] == (int)commands::CommandId.OPEN);
		assert(p.results[1] == (int)commands::CommandId.SAVE);
	};
}

fn void test_selection_clamped()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.filter();
		p.move_selection(10000);
		assert(p.selected == (int)p.results.len() - 1);
		p.move_selection(-10000);
		assert(p.selected == 0);
	};
}

fn void test_backspace_editing()
{
	@pool()
	{
		defer test_support::reset_ui();
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		assert(p.append_codepoint('o'));
		assert(p.append_codepoint('p'));
		assert(p.query_view().compare_to("op") == 0);
		p.backspace();
		assert(p.query_view().compare_to("o") == 0);
		p.backspace();
		assert(p.query_view().len == 0);
	};
}

fn void test_palette_focus_capture_restores_previous_focus()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Palette p;
		p.init(tmem);
		defer p.destroy();
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 88);
		ui::interaction_focus_set(prior);
		p.show();
		assert(p.focus_capture != 0);
		assert(ui::interaction_focused() == 0);
		p.close();
		assert(p.focus_capture == 0);
		assert(ui::interaction_focused() == prior);
		p.close();
		assert(ui::interaction_focused() == prior);
	};
}

fn void test_palette_row_hit_respects_scroll_and_clip()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	@pool()
	{
		Palette p;
		p.init(tmem);
		defer p.destroy();
		p.show();
		p.filter();
		Rect panel = { .x = 100.0f, .y = 80.0f, .width = 400.0f, .height = 400.0f };
		p.scroll = 2;
		Rect bounds     = p.list_bounds(panel);
		RLVector2 point = { bounds.x + 10.0f, bounds.y + 5.0f };
		ui::interaction_begin_frame(ui::interaction_input(point, 0.0));
		assert(p.row_at(panel, point) == 2);
		ui::interaction_push_clip(
			{
				.x = bounds.x - 20.0f,
				.y = bounds.y,
				.width = 5.0f,
				.height = bounds.height,
			}
		);
		assert(p.row_at(panel, point) == -1);
		ui::interaction_pop_clip();
		RLVector2 right_out = { bounds.x + bounds.width + 5.0f, bounds.y + 5.0f };
		assert(p.row_at(panel, right_out) == -1);
		RLVector2 below = { bounds.x + 10.0f, bounds.y + bounds.height + 5.0f };
		assert(p.row_at(panel, below) == -1);
		RLVector2 above = { bounds.x + 10.0f, bounds.y - 5.0f };
		assert(p.row_at(panel, above) == -1);
	};
}
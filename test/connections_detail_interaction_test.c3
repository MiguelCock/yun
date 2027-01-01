module yun::connections @test;

import raylib6::rl;
import std::collections::list;
import std::io::path;
import std::math::geometry;
import yun::imports;
import yun::project;
import yun::symbols;
import yun::test_support;
import yun::ui;

macro bool connections_detail_consumed_in_layer(layer, order)
{
	ui::interaction_push_layer(ui::interaction_widget_id((uint)layer, 98005), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}

macro ui::InteractionInput connections_detail_press_at(x, y, now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn void test_connections_detail_hits_clip_scroll_and_navigation()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	test_support::reset_topbar();
	defer test_support::reset_topbar();
	test_support::reset_theme();
	defer test_support::reset_theme();
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "connections-detail-interaction");
		defer test_support::temp_dir_cleanup(&tmp);
		String source_text = "module app;\nimport util;\nfn void f()\n{\n";
		for (int i = 0; i < 20; i++) source_text = string::format(tmem, "%s\tutil::used();\n", source_text);
		for (int i = 0; i < 20; i++) source_text = string::format(tmem, "%s\tutil::other();\n", source_text);
		source_text = string::format(tmem, "%s}\n", source_text);
		Path source_path = tmp.write_text(tmem, "source.c3", source_text);
		Path util_path   = tmp.write_text(tmem, "util.c3", "module util;\nfn void used() {}\nfn void other() {}\n");
		project::Project project;
		test_support::init_project(&project, tmem, tmp.path);
		defer project.destroy();
		int source_card = project.append_card((String)source_path, { 0.0f, 0.0f });
		assert(source_card >= 0);
		assert(project.append_card((String)util_path, { 100.0f, 0.0f }) >= 0);
		project.focused = source_card;
		imports::ImportIndex index;
		index.init(tmem);
		defer index.destroy();
		List{imports::ImportRef} refs;
		refs.init(tmem);
		refs.push(
			{
				.specifier = "util".copy(tmem),
				.target_path = ((String)util_path).copy(tmem),
				.kind = "import".copy(tmem),
				.resolved = true,
				.line = 1,
				.column = 0,
			}
		);
		index.store((String)source_path, &refs, "app".copy(tmem), false);
		List{imports::ImportRef} empty_refs;
		empty_refs.init(tmem);
		index.store((String)util_path, &empty_refs, "util".copy(tmem), false);
		symbols::Symbols syms;
		syms.init(tmem);
		defer syms.destroy();
		syms.auto_scan = true;
		syms.known_cards = (usz)project.cards.len();
		List{symbols::Symbol} util_syms;
		util_syms.init(tmem);
		util_syms.push(
			{
				.name = "used".copy(tmem),
				.kind = symbols::SymbolKind.FUNCTION,
				.line = 1,
				.column = 3,
			}
		);
		util_syms.push(
			{
				.name = "other".copy(tmem),
				.kind = symbols::SymbolKind.FUNCTION,
				.line = 2,
				.column = 3,
			}
		);
		syms.store((String)util_path, &util_syms);
		Connections conns;
		conns.init(tmem);
		defer conns.destroy();
		ui::set_animations(false);
		conns.motion.update(true);
		ui::WidgetId prior = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 82);
		ui::interaction_focus_set(prior);
		conns.show();
		ui::interaction_begin_frame_parked(1.0);
		ConnectionTarget target = conns.update_input(&project, &index, &syms);
		assert(!target.valid);
		assert(conns.detail_rows.len() == 40);
		assert(conns.hits.len() > 0);
		Rect found;
		assert(ui::interaction_target_rect("connections.detail", &found));
		Rect row0_rect;
		assert(ui::interaction_target_rect("connections.detail.row.0", &row0_rect));
		RLVector2 row0_point = {
			row0_rect.x + row0_rect.width * 0.5f,
			row0_rect.y + row0_rect.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(row0_point, 2.0));
		conns.update_input(&project, &index, &syms);
		assert(ui::interaction_is_hovered(connections_detail_row_widget(0)));
		assert(ui::interaction_hovered() == connections_detail_row_widget(0));
		assert(!ui::interaction_pointer_consumed());
		conns.focused = true;
		ui::InteractionInput press = connections_detail_press_at(row0_point[0], row0_point[1], 3.0);
		ui::interaction_begin_frame(press);
		ui::reset_cursor();
		target = conns.update_input(&project, &index, &syms);
		assert(target.valid);
		assert(target.path.compare_to((String)source_path) == 0);
		assert(target.line == 4);
		assert(!conns.focused);
		assert(conns.detail_selected == 0);
		assert(ui::interaction_is_hovered(connections_detail_row_widget(0)));
		assert(ui::cursor_requested() == rl::RLMouseCursor.POINTING_HAND);
		assert(ui::interaction_pointer_consumed());
		assert(connections_detail_consumed_in_layer(ui::InteractionLayer.DOCK, (int)ui::InteractionLayer.DOCK));
		assert(!connections_detail_consumed_in_layer(ui::InteractionLayer.OVERLAY, (int)ui::InteractionLayer.OVERLAY));

		int detail_before            = conns.detail_selected;
		ui::InteractionInput clipped = connections_detail_press_at(row0_point[0], row0_point[1], 4.0);
		ui::interaction_begin_frame(clipped);
		ui::interaction_push_clip(
			{
				.x = conns.content_panel_rect().x,
				.y = conns.content_panel_rect().y,
				.width = 4.0f,
				.height = conns.content_panel_rect().height,
			}
		);
		target = conns.update_input(&project, &index, &syms);
		ui::interaction_pop_clip();
		assert(!target.valid);
		assert(conns.detail_selected == detail_before);

		conns.focused = true;
		conns.detail_scroll = 0.0f;
		ui::interaction_begin_frame_parked(5.0);
		conns.update_input(&project, &index, &syms);
		Rect panel       = conns.content_panel_rect();
		Rect detail_clip = conns.detail_clip_rect(panel);
		RLVector2 detail_point = {
			detail_clip.x + detail_clip.width * 0.5f,
			detail_clip.y + detail_clip.height * 0.5f,
		};
		ui::InteractionInput clipped_wheel = ui::interaction_input(detail_point, 6.0);
		clipped_wheel.wheel_y = -5.0f;
		ui::interaction_begin_frame(clipped_wheel);
		ui::interaction_push_clip(
			{
				.x = panel.x,
				.y = panel.y,
				.width = 4.0f,
				.height = panel.height,
			}
		);
		conns.update_input(&project, &index, &syms);
		ui::interaction_pop_clip();
		assert(conns.detail_scroll == 0.0f);
		ui::InteractionInput wheel = ui::interaction_input(detail_point, 7.0);
		wheel.wheel_y = -5.0f;
		ui::interaction_begin_frame(wheel);
		conns.update_input(&project, &index, &syms);
		assert(conns.detail_scroll > 0.0f);
		assert(ui::interaction_pointer_consumed());
		assert(!ui::interaction_target_rect("connections.detail.row.0", &found));
		assert(conns.hits.len() > 0);
		int first_detail_row = conns.hits.get(0).detail_row;
		assert(first_detail_row >= 0);
		assert(ui::interaction_target_rect(
			string::format(tmem, "connections.detail.row.%d", (long)first_detail_row),
			&found
		));

		conns.focused = true;
		conns.detail_scroll = 0.9f;
		ui::interaction_begin_frame_parked(8.0);
		conns.update_input(&project, &index, &syms);
		panel = conns.content_panel_rect();
		detail_clip = conns.detail_clip_rect(panel);
		float scale       =  ui::scale();
		int partial_index = -1;
		for (sz h = 0; h < conns.hits.len(); h++)
		{
			ConnectionHit hit = conns.hits.get(h);
			assert(hit.rect.y >= detail_clip.y - 0.001f);
			assert(hit.rect.y + hit.rect.height <= detail_clip.y + detail_clip.height + 0.001f);
			float full_h = (hit.detail_row < 0 ? DETAIL_ROW : USAGE_ROW) * scale;
			if (hit.rect.height < full_h - 0.01f)
			{
				partial_index = (int)h;
				break;
			}
		}
		assert(partial_index >= 0);
		ConnectionHit partial = conns.hits.get((sz)partial_index);
		assert(partial.rect.height > 0.0f);
		String partial_name = partial.detail_row >= 0
			? string::format(tmem, "connections.detail.row.%d", (long)partial.detail_row)
			: string::format(tmem, "connections.detail.def.%d", (long)partial.symbol_index);
		assert(ui::interaction_target_rect(partial_name, &found));
		assert(found.x == partial.rect.x && found.y == partial.rect.y);
		assert(found.width == partial.rect.width && found.height == partial.rect.height);
		assert(found.y >= detail_clip.y && found.y + found.height <= detail_clip.y + detail_clip.height);
		RLVector2 sliver = {
			found.x + found.width * 0.5f,
			found.y + found.height * 0.5f,
		};
		ui::interaction_begin_frame(ui::interaction_input(sliver, 8.5));
		conns.update_input(&project, &index, &syms);
		assert(ui::interaction_is_hovered(partial.widget));
		RLVector2 above_clip = { found.x + found.width * 0.5f, detail_clip.y - 1.0f };
		ui::interaction_begin_frame(ui::interaction_input(above_clip, 8.6));
		conns.update_input(&project, &index, &syms);
		assert(conns.detail_hover == -1);
	};
}
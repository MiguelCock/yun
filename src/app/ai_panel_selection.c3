module yun;

import raylib6::rl;
import std::collections::list;
import std::math::geometry;
import yun::ai;
import yun::input;
import yun::theme;
import yun::ui;

fn Rect ai_panel_transcript_inner(AiPanelLayout* layout)
{
	return ai_inset_rect(layout.body, ai_panel_pxf(5.0f), ai_panel_pxf(4.0f), ai_panel_pxf(8.0f), ai_panel_pxf(4.0f));
}

fn Rect ai_panel_transcript_build(
	AiRichBuilder* b,
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	ai::AiPanelSession* session
)
{
	Rect inner      = ai_panel_transcript_inner(layout);
	float base_size = (float)ai_panel_tpx(ui::TYPE_BODY);
	float char_w    = ai_panel_char_width(font, base_size);
	ai_rich_init(b, tmem, theme::current(), inner.width, base_size, char_w);
	if (session != null) ai_panel_build_rich_transcript(b, app, session);
	return inner;
}

fn void ai_panel_transcript_layout_build(ui::SelectableTextLayout* out, AiRichBuilder* b)
{
	ui::selectable_text_layout_init(
		out,
		b.allocator,
		ui::selectable_text_font_metrics(),
		b.max_width,
		b.base_size,
		AI_RICH_LINE_FACTOR,
		0.0f,
		false
	);
	List{ui::SelectableTextRun} runs;
	runs.init(b.allocator);
	defer runs.free();
	for (sz i = 0; i < b.lines.len(); i++)
	{
		AiRichLine line = b.lines.get(i);
		runs.clear();
		for (usz si = 0; si < line.span_count; si++)
		{
			usz index = line.first_span + si;
			if (index >= (usz)b.spans.len()) break;
			AiRichSpan sp = b.spans.get((sz)index);
			ui::SelectableTextStyle style = {
				.fg = sp.fg,
				.bg = sp.bg,
				.has_bg = sp.has_bg,
				.bold = sp.bold,
				.underline = sp.underline,
				.size = sp.size,
			};
			runs.push({ .text = sp.text, .style = style });
		}
		ui::selectable_text_layout_add_line(out, line.x_offset, line.height, runs.array_view());
	}
}

fn Rect ai_panel_transcript_build_layout(
	AiRichBuilder* b,
	ui::SelectableTextLayout* text_layout,
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	ai::AiPanelSession* session
)
{
	Rect inner = ai_panel_transcript_build(b, app, layout, font, session);
	ai_panel_transcript_layout_build(text_layout, b);
	return inner;
}

fn float ai_panel_rich_total_height(AiRichBuilder* b)
{
	float total_h = 0.0f;
	for (sz i = 0; i < b.lines.len(); i++) total_h += b.lines.get(i).height;
	return total_h;
}

fn float ai_panel_transcript_scroll_value(AiRichBuilder* b, Rect inner, ai::AiPanel* panel)
{
	float total_h    = ai_panel_rich_total_height(b);
	float max_scroll = math::max(0.0f, total_h - inner.height);
	if (panel.transcript_pinned) return max_scroll;
	float scroll = panel.transcript_scroll;
	if (scroll < 0.0f) scroll = 0.0f;
	if (scroll > max_scroll) scroll = max_scroll;
	return scroll;
}

fn ulong ai_panel_hash_mix(ulong hash, ulong value)
{
	return (hash ^ value) * 1099511628211;
}

fn ulong ai_panel_transcript_signature(AiRichBuilder* b)
{
	ulong hash = 14695981039346656037;
	hash = ai_panel_hash_mix(hash, (ulong)(long)(b.max_width * 16.0f));
	hash = ai_panel_hash_mix(hash, (ulong)(long)(b.base_size * 16.0f));
	hash = ai_panel_hash_mix(hash, (ulong)b.lines.len());
	for (sz i = 0; i < b.lines.len(); i++)
	{
		AiRichLine line = b.lines.get(i);
		hash = ai_panel_hash_mix(hash, (ulong)(long)(line.height * 16.0f));
		hash = ai_panel_hash_mix(hash, (ulong)(long)(line.x_offset * 16.0f));
		hash = ai_panel_hash_mix(hash, (ulong)line.span_count);
		hash = ai_panel_hash_mix(hash, line.rule ? 1 : 2);
		for (usz si = 0; si < line.span_count; si++)
		{
			usz index = line.first_span + si;
			if (index >= (usz)b.spans.len()) break;
			AiRichSpan sp = b.spans.get((sz)index);
			hash = ai_panel_hash_mix(hash, (ulong)(long)(sp.size * 16.0f));
			hash = ai_panel_hash_mix(hash, sp.bold ? 3 : 4);
			hash = ai_panel_hash_mix(hash, (ulong)sp.text.len);
			for (usz c = 0; c < sp.text.len; c++)
			{
				hash = ai_panel_hash_mix(hash, (ulong)(int)(sp.text[c] & 0xFF));
			}
		}
	}
	return hash;
}

fn void ai_panel_transcript_sync_selection(ai::AiPanel* panel, AiRichBuilder* builder)
{
	if (!panel || !builder) return;
	ulong signature = ai_panel_transcript_signature(builder);
	if (panel.transcript_selection_hash != signature)
	{
		if (panel.transcript_has_selection || panel.transcript_selecting || panel.transcript_text_focused)
		{
			panel.clear_transcript_selection();
		}
	}
	panel.transcript_selection_hash = signature;
}

fn ui::SelectableTextState ai_panel_transcript_state_from_panel(ai::AiPanel* panel)
{
	return {
		.selection = {
			.anchor = panel.transcript_sel_anchor,
			.focus = panel.transcript_sel_focus,
		},
		.dragging = panel.transcript_selecting,
		.drag_x = panel.transcript_drag_x,
		.drag_y = panel.transcript_drag_y,
		.drag_moved = panel.transcript_drag_moved,
		.preferred_x = panel.transcript_preferred_x,
		.has_preferred_x = panel.transcript_has_preferred_x,
	};
}

fn void ai_panel_transcript_store_state(ai::AiPanel* panel, ui::SelectableTextState* state)
{
	panel.transcript_sel_anchor = state.selection.anchor;
	panel.transcript_sel_focus = state.selection.focus;
	panel.transcript_preferred_x = state.preferred_x;
	panel.transcript_has_preferred_x = state.has_preferred_x;
	panel.transcript_drag_x = state.drag_x;
	panel.transcript_drag_y = state.drag_y;
	panel.transcript_drag_moved = state.drag_moved;
	panel.transcript_selecting = state.dragging;
	panel.transcript_has_selection = state.selection.anchor != state.selection.focus;
	panel.transcript_selection_dragging = state.dragging && state.drag_moved && panel.transcript_has_selection;
}

fn ui::WidgetId ai_panel_transcript_widget()
{
	return ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 900001);
}

fn ui::SelectableTextPointerResult ai_panel_transcript_pointer_update(
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	double now
)
{
	ui::SelectableTextPointerResult result = { };
	if (!app || !app.ai_panel || app.ai_panel.show_diff) return result;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return result;
	Rect inner_pre = ai_panel_transcript_inner(layout);
	if (!panel.transcript_selecting && !ui::interaction_pointer_over(inner_pre)) return result;
	AiRichBuilder builder;
	ui::SelectableTextLayout text_layout;
	Rect inner = ai_panel_transcript_build_layout(&builder, &text_layout, app, layout, font, session);
	if (builder.lines.len() == 0)
	{
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return result;
	}
	ai_panel_transcript_sync_selection(panel, &builder);
	float scroll                  = ai_panel_transcript_scroll_value(&builder, inner, panel);
	ui::SelectableTextState state = ai_panel_transcript_state_from_panel(panel);
	result = ui::selectable_text_pointer_update(&state, &text_layout, ai_panel_transcript_widget(), inner, scroll, now);
	if (result.handled)
	{
		ai_panel_transcript_store_state(panel, &state);
		panel.transcript_text_focused = state.dragging || panel.transcript_has_selection;
		panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
	}
	ui::selectable_text_layout_destroy(&text_layout);
	ai_rich_free(&builder);
	return result;
}

fn bool ai_panel_transcript_handle_keyboard(App* app)
{
	if (!app || !app.ai_panel) return false;
	ai::AiPanel* panel = app.ai_panel;
	if (!app.ai || !app.ai.enabled())
	{
		panel.transcript_text_focused = false;
		return false;
	}
	if (!panel.transcript_text_focused) return false;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	if (ai_panel_ctrl_down() && input::key_pressed(rl::RLKeyboardKey.C) && panel.prompt_has_selection()) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	AiRichBuilder builder;
	ui::SelectableTextLayout text_layout;
	ai_panel_transcript_build_layout(&builder, &text_layout, app, &layout, font, session);
	if (builder.lines.len() == 0)
	{
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return false;
	}
	ai_panel_transcript_sync_selection(panel, &builder);
	if (!panel.transcript_text_focused)
	{
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return false;
	}
	ui::SelectableTextState state      = ai_panel_transcript_state_from_panel(panel);
	ui::SelectableTextKeyResult result = ui::selectable_text_handle_keyboard(&state, &text_layout, true, true);
	if (!result.handled)
	{
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return false;
	}
	if (result.copy)
	{
		String text = ui::selectable_text_copy_selection(&text_layout, &state, tmem);
		if (text.len > 0) ai_panel_clipboard_store(panel, text);
	}
	ai_panel_transcript_store_state(panel, &state);
	panel.transcript_text_focused = panel.transcript_has_selection;
	panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
	ui::selectable_text_layout_destroy(&text_layout);
	ai_rich_free(&builder);
	return true;
}

fn String ai_panel_transcript_selected_text(App* app, Allocator allocator)
{
	if (!app || !app.ai_panel || !app.ai_panel.transcript_has_selection) return "";
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return "";
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	AiRichBuilder builder;
	ui::SelectableTextLayout text_layout;
	ai_panel_transcript_build_layout(&builder, &text_layout, app, &layout, font, session);
	ai_panel_transcript_sync_selection(panel, &builder);
	if (!panel.transcript_has_selection)
	{
		ui::selectable_text_layout_destroy(&text_layout);
		ai_rich_free(&builder);
		return "";
	}
	ui::SelectableTextState state = ai_panel_transcript_state_from_panel(panel);
	String result                 = ui::selectable_text_copy_selection(&text_layout, &state, allocator);
	ui::selectable_text_layout_destroy(&text_layout);
	ai_rich_free(&builder);
	return result;
}

fn bool ai_panel_copy_transcript_selection(App* app)
{
	if (!app || !app.ai_panel || !app.ai_panel.transcript_has_selection) return false;
	String text = ai_panel_transcript_selected_text(app, tmem);
	if (text.len == 0) return false;
	ai_panel_clipboard_store(app.ai_panel, text);
	return true;
}

fn int ai_panel_find_substring(String haystack, String needle)
{
	if (needle.len == 0 || needle.len > haystack.len) return -1;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			if (haystack[i + j] != needle[j])
			{
				match = false;
				break;
			}
		}
		if (match) return (int)i;
	}
	return -1;
}

fn bool ai_panel_transcript_select_phrase(App* app, String phrase)
{
	if (!app || !app.ai_panel || phrase.len == 0) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session) return false;
	AiPanelLayout layout = ai_panel_layout(app);
	RLFont font          = ui::font();
	AiRichBuilder builder;
	ui::SelectableTextLayout text_layout;
	ai_panel_transcript_build_layout(&builder, &text_layout, app, &layout, font, session);
	String plain_text = ui::selectable_text_layout_text(&text_layout);
	for (sz li = 0; li < text_layout.lines.len(); li++)
	{
		ui::SelectableTextLine text_line = text_layout.lines.get(li);
		if (text_line.start > text_line.end || text_line.end > plain_text.len) continue;
		String line_text = plain_text[text_line.start:text_line.end - text_line.start];
		int found        = ai_panel_find_substring(line_text, phrase);
		if (found >= 0)
		{
			panel.clear_transcript_selection();
			panel.transcript_has_selection = true;
			panel.transcript_text_focused = true;
			panel.transcript_sel_anchor = text_line.start + (usz)found;
			panel.transcript_sel_focus = panel.transcript_sel_anchor + phrase.len;
			panel.transcript_selection_hash = ai_panel_transcript_signature(&builder);
			ui::selectable_text_layout_destroy(&text_layout);
			ai_rich_free(&builder);
			return true;
		}
	}
	ui::selectable_text_layout_destroy(&text_layout);
	ai_rich_free(&builder);
	return false;
}
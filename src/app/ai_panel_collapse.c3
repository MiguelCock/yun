module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::ui;

fn bool ai_panel_toggle_entry_at(App* app, AiPanelLayout* layout, RLFont font, RLVector2 mouse)
{
	if (!app || !app.ai_panel || !layout) return false;
	ai::AiPanel* panel          = app.ai_panel;
	ai::AiPanelSession* session = panel.active_session();
	if (!session || session.entries.len() == 0) return false;
	Rect inner = ai_inset_rect(
		layout.body,
		ai_panel_pxf(5.0f),
		ai_panel_pxf(4.0f),
		ai_panel_pxf(8.0f),
		ai_panel_pxf(4.0f)
	);
	if (!ui::pointer_in(inner, mouse)) return false;
	float base_size = (float)ai_panel_tpx(ui::TYPE_BODY);
	float char_w    = ai_panel_char_width(font, base_size);
	AiRichBuilder builder;
	ai_rich_init(&builder, tmem, theme::current(), inner.width, base_size, char_w);
	ai_panel_build_rich_transcript(&builder, app, session);
	if (builder.lines.len() == 0)
	{
		ai_rich_free(&builder);
		return false;
	}
	float total_h = 0.0f;
	for (sz i = 0; i < builder.lines.len(); i++) total_h += builder.lines.get(i).height;
	float max_scroll = math::max(0.0f, total_h - inner.height);
	float scroll     = panel.transcript_pinned ? max_scroll : panel.transcript_scroll;
	if (scroll < 0.0f) scroll = 0.0f;
	if (scroll > max_scroll) scroll = max_scroll;
	float y      = inner.y - scroll;
	bool toggled = false;
	for (sz i = 0; i < builder.lines.len(); i++)
	{
		AiRichLine line = builder.lines.get(i);
		if (mouse[1] >= y && mouse[1] < y + line.height && line.entry_header && line.entry_index >= 0
			&& line.entry_index < (int)session.entries.len())
		{
			ai::AiPanelEntry* entry = session.entries.get_ref((sz)line.entry_index);
			if (ai::ai_panel_entry_collapsible(entry.kind))
			{
				entry.collapsed = !entry.collapsed;
				panel.persist_dirty = true;
				toggled = true;
			}
			break;
		}
		y += line.height;
	}
	ai_rich_free(&builder);
	return toggled;
}

fn bool ai_panel_session_has_collapsible(ai::AiPanelSession* session)
{
	if (!session) return false;
	for (sz i = 0; i < session.entries.len(); i++)
	{
		if (ai::ai_panel_entry_collapsible(session.entries.get(i).kind)) return true;
	}
	return false;
}
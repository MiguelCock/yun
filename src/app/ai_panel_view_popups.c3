module yun;

import raylib6::rl;
import std::math;
import std::math::geometry;
import yun::ai;
import yun::theme;
import yun::ui;

fn String ai_panel_chooser_title(ai::AiPanelChooserKind kind)
{
	switch (kind)
	{
		case ai::AiPanelChooserKind.NEW_THREAD:
			return "New thread";
		case ai::AiPanelChooserKind.AGENT:
			return "Choose ACP agent";
		case ai::AiPanelChooserKind.PROVIDER:
			return "Choose built-in provider";
		case ai::AiPanelChooserKind.MODEL:
			return "Choose built-in model";
		case ai::AiPanelChooserKind.ACP_MODEL:
			return "Choose model";
		case ai::AiPanelChooserKind.ACP_MODE:
			return "Choose session mode";
		case ai::AiPanelChooserKind.ACP_VARIANT:
			return "Choose effort / variant";
		case ai::AiPanelChooserKind.CONTEXT:
			return "Add context items";
		case ai::AiPanelChooserKind.RESUME:
			return "Resume ACP session";
		case ai::AiPanelChooserKind.NONE:
			return "";
	}
}

fn void ai_panel_draw_chooser_popup(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.chooser_open) return;
	ai::AiPanelSession* session = panel.session_at(panel.chooser_session_index);
	ai::AiPanelChooserKind kind = panel.chooser_kind;
	int count                   = ai_panel_chooser_count(app, panel, session, kind);
	int raw_count               = ai_panel_chooser_raw_count(app, panel, session, kind);
	bool filterable             = ai_panel_chooser_filterable(kind);
	bool filtered_empty         = count <= 0 && filterable && panel.chooser_filter.len > 0 && raw_count > 0;
	bool resume_empty           = count <= 0 && kind == ai::AiPanelChooserKind.RESUME;
	if (count <= 0 && !filtered_empty && !resume_empty) return;
	ai_panel_chooser_sync_scroll(panel, count);
	Rect popup           = ai_panel_chooser_rect(app, layout, count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(popup, style);
	String title   = ai_panel_chooser_title(kind);
	float pad_x    = ui::pxf(6.0f);
	String heading = title;
	if (filterable)
	{
		if (kind == ai::AiPanelChooserKind.RESUME && raw_count == 0 && panel.chooser_filter.len == 0)
		{
			heading = string::format(tmem, "%s (type a session id)", title);
		}
		else
		{
			heading = panel.chooser_filter.len > 0
				? string::format(tmem, "%s (%d/%d)", title, count, raw_count)
				: string::format(tmem, "%s (%d)", title, raw_count);
		}
	}
	ui::text_draw_elided(
		font,
		heading,
		popup.x + pad_x,
		popup.y + ui::pxf(4.0f),
		(float)ui::tpx(11),
		popup.width - pad_x * 2.0f,
		theme::ensure_contrast(t.panel_header, t.panel_bg_alt, 3.0f)
	);
	if (filterable)
	{
		Rect field = ai_panel_chooser_filter_rect(popup, kind);
		ui::rounded_rect(field, ui::row_radius(), t.panel_field);
		ui::rounded_rect_lines(field, ui::row_radius(), 1.0f, t.separator);
		float size      = (float)ui::tpx(11);
		float tx        = field.x + ui::pxf(6.0f);
		float ty        = field.y + (field.height - size) * 0.5f;
		float max_w     = math::max(0.0f, field.width - ui::pxf(12.0f));
		bool has_filter = panel.chooser_filter.len > 0;
		String shown    = has_filter
			? ai_panel_sanitize_line(tmem, panel.chooser_filter)
			: (kind == ai::AiPanelChooserKind.RESUME ? "Search or enter session id..." : "Search models...");
		RLColor color   = has_filter ? t.panel_text : t.panel_disabled;
		ui::text_draw_elided(font, shown, tx, ty, size, max_w, color);
		if (has_filter)
		{
			float tw = ui::measure_text(font, shown, size);
			if (tw <= max_w - 2.0f)
			{
				rl::draw_rectangle_rec(
					{
						.x = tx + tw + 1.0f,
						.y = field.y + ui::pxf(4.0f),
						.width = 1.5f,
						.height = field.height - ui::pxf(8.0f)
					},
					t.panel_caret
				);
			}
		}
	}
	if (count <= 0)
	{
		Rect row           = ai_panel_chooser_row_rect(popup, 0, kind);
		String empty_label = kind == ai::AiPanelChooserKind.RESUME
			? "Type a session id to resume"
			: "No matching models";
		ui::text_draw_elided(
			font,
			empty_label,
			row.x + pad_x,
			row.y + ui::pxf(8.0f),
			(float)ui::tpx(11),
			row.width - pad_x * 2.0f,
			t.panel_dim
		);
		return;
	}
	int visible      = ai_panel_chooser_visible_rows(count);
	float label_size = (float)ui::tpx(11);
	float desc_size  = (float)ui::tpx(10);
	for (int i = 0; i < visible; i++)
	{
		int index = panel.chooser_scroll + i;
		if (index >= count) break;
		Rect row    = ai_panel_chooser_row_rect(popup, i, kind);
		bool chosen = index == panel.chooser_selected;
		if (chosen)
		{
			ui::row(row, t.panel_selected);
		}
		String label       = "";
		String description = "";
		String value       = "";
		if (!ai_panel_chooser_option(tmem, app, panel, session, kind, index, &label, &description, &value))
		{
			continue;
		}
		RLColor label_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text;
		RLColor desc_color  = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 3.0f) : t.panel_dim;
		ui::text_draw_elided(
			font,
			label,
			row.x + pad_x,
			row.y + ui::pxf(3.0f),
			label_size,
			row.width - pad_x * 2.0f,
			label_color
		);
		if (description.len > 0)
		{
			ui::text_draw_elided(
				font,
				description,
				row.x + pad_x,
				row.y + ui::pxf(16.0f),
				desc_size,
				row.width - pad_x * 2.0f,
				desc_color
			);
		}
	}
	if (count > visible)
	{
		float row_h = ui::pxf(30.0f);
		float top   = ai_panel_chooser_row_rect(popup, 0, kind).y;
		Rect track = {
			.x = popup.x + popup.width - ui::pxf(5.0f),
			.y = top,
			.width = ui::pxf(3.0f),
			.height = (float)visible * row_h,
		};
		ui::draw_scrollbar(
			track,
			(float)count * row_h,
			(float)visible * row_h,
			(float)panel.chooser_scroll * row_h,
			false,
			t.panel_dim,
			t.panel_text,
			t.panel_text
		);
	}
}

fn void ai_panel_draw_context_menu_popup(App* app, AiPanelLayout* layout, RLFont font)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.context_menu_open) return;
	AiPanelMenuSpec spec;
	Rect menu = ai_panel_context_menu_rect(app, panel, layout, &spec);
	if (spec.count <= 0) return;
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(menu, style);
	float pad_x      = ui::pxf(10.0f);
	float label_size = (float)ui::tpx(11);
	for (int i = 0; i < spec.count; i++)
	{
		Rect row      = ai_panel_menu_row_rect(menu, i);
		bool selected = i == panel.context_menu_selected && spec.enabled[i];
		if (selected)
		{
			ui::row(row, t.panel_selected);
		}
		RLColor color = spec.enabled[i]
			? (selected ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text)
			: t.panel_disabled;
		ui::text_draw_elided(
			font,
			spec.labels[i],
			row.x + pad_x,
			row.y + (row.height - label_size) * 0.5f,
			label_size,
			row.width - pad_x * 2.0f,
			color
		);
	}
}

fn void ai_panel_draw_slash_popup(
	App* app,
	AiPanelLayout* layout,
	RLFont font,
	ai::AiPanelSession* session,
	bool enabled
)
{
	ai::AiPanel* panel = app.ai_panel;
	if (!panel.focused || !enabled) return;
	int count       = 0;
	usz token_start = 0;
	usz token_end   = 0;
	if (!ai_panel_slash_visible(app, panel, session, panel.prompt, panel.caret, &count, &token_start, &token_end))
	{
		return;
	}
	AiSlashMatch[AI_PANEL_SLASH_MAX_MATCHES] matches;
	count = ai_panel_slash_matches(
		app,
		panel,
		session,
		panel.prompt,
		panel.caret,
		&matches[0],
		AI_PANEL_SLASH_MAX_MATCHES
	);
	if (count <= 0) return;
	if (panel.slash_selected < 0) panel.slash_selected = 0;
	if (panel.slash_selected >= count) panel.slash_selected = count - 1;
	Rect popup           = ai_panel_slash_popup_rect(layout, count);
	Theme* t             = theme::current();
	ui::PanelStyle style = ui::panel_style();
	style.fill = t.panel_bg_alt;
	style.shadow_enabled = true;
	ui::panel_draw(popup, style);
	int visible     = count < AI_PANEL_SLASH_MAX_VISIBLE ? count : AI_PANEL_SLASH_MAX_VISIBLE;
	int first       = ai_panel_slash_first(panel.slash_selected, visible);
	float pad_x     = ui::pxf(6.0f);
	float name_size = (float)ui::tpx(11);
	float desc_size = (float)ui::tpx(10);
	for (int i = 0; i < visible; i++)
	{
		int index = first + i;
		if (index >= count) break;
		AiSlashMatch match = matches[index];
		Rect row           = ai_panel_slash_row_rect(popup, i);
		bool chosen        = index == panel.slash_selected;
		if (chosen) ui::row(row, t.panel_selected);
		RLColor name_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 4.5f) : t.panel_text;
		RLColor desc_color = chosen ? theme::ensure_contrast(t.selection_text, t.panel_selected, 3.0f) : t.panel_dim;
		String safe_name   = ai_panel_sanitize_line(tmem, match.name);
		String hint        = match.input_hint.len > 0 ? ai_panel_sanitize_line(tmem, match.input_hint) : "";
		String label       = hint.len > 0
			? string::format(tmem, "/%s %s", safe_name, hint)
			: string::format(tmem, "/%s", safe_name);
		ui::text_draw_elided(
			font,
			label,
			row.x + pad_x,
			row.y + ui::pxf(2.0f),
			name_size,
			row.width - pad_x * 2.0f,
			name_color
		);
		String description = match.description.len > 0 ? ai_panel_sanitize_line(tmem, match.description) : "";
		if (description.len > 0)
		{
			ui::text_draw_elided(
				font,
				description,
				row.x + pad_x,
				row.y + ui::pxf(15.0f),
				desc_size,
				row.width - pad_x * 2.0f,
				desc_color
			);
		}
	}
}

fn void ai_panel_draw_popups(App* app, AiPanelLayout* layout, RLFont font, ai::AiPanelSession* session, bool enabled)
{
	ai::AiPanel* panel = app.ai_panel;
	ai_panel_draw_slash_popup(app, layout, font, session, enabled);
	ai_panel_draw_chooser_popup(app, layout, font);
	if (panel.context_menu_open) ai_panel_draw_context_menu_popup(app, layout, font);
}
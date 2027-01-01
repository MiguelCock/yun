module yun::update;

import raylib6::rl;
import std::math;
import yun::config;
import yun::input;
import yun::settings;
import yun::theme;
import yun::topbar;
import yun::ui;

enum NoticeAction : int
{
	NONE,
	OPEN_RELEASE,
	DISMISSED,
}

struct NoticeLayout
{
	Rect panel;
	Rect link;
	Rect dismiss;
	float title_size;
	float button_size;
	float padding;
	float gap;
	String title;
	String link_label;
	String dismiss_label;
}

fn bool notice_visible(config::Config* config)
{
	if (!config.settings.get_bool(settings::SettingId.APP_UPDATES_ENABLED)) return false;
	if (config.update_available_version.len == 0) return false;
	if (!release_url_valid(config.update_release_url)) return false;
	if (!update_newer_than_current(config.update_available_version)) return false;
	if (update_dismissed_covers(config.update_dismissed_version, config.update_available_version)) return false;
	return true;
}

fn String notice_title(String version)
{
	if (version.starts_with("v") || version.starts_with("V"))
	{
		return string::format(tmem, "Yun %s is available", version);
	}
	return string::format(tmem, "Yun v%s is available", version);
}

fn NoticeLayout notice_layout(RLFont font, config::Config* config)
{
	NoticeLayout layout = { };
	layout.title = notice_title(config.update_available_version);
	layout.link_label = "Release notes";
	layout.dismiss_label = "Dismiss";
	layout.title_size = ui::type_label();
	layout.button_size = ui::type_body();
	layout.padding = ui::pxf((float)ui::SPACE_12);
	layout.gap = ui::pxf((float)ui::SPACE_8);
	float title_w   = ui::measure_text(font, layout.title, layout.title_size);
	float link_w    = ui::measure_text(font, layout.link_label, layout.button_size) + ui::pxf(16.0f);
	float dismiss_w = ui::measure_text(font, layout.dismiss_label, layout.button_size) + ui::pxf(16.0f);
	float button_h  = ui::pxf(24.0f);
	float height    = ui::pxf(44.0f);
	Rect content    = topbar::content_rect();
	float margin    = ui::pxf(12.0f);
	float max_width = math::max(0.0f, content.width - margin * 2.0f);
	float width     = layout.padding * 2.0f + title_w + layout.gap + link_w + layout.gap + dismiss_w;
	if (width > max_width) width = max_width;
	if (width < 0.0f) width = 0.0f;
	float x = content.x + (content.width - width) * 0.5f;
	float y = content.y + margin;
	if (y + height > content.y + content.height - ui::pxf(8.0f))
	{
		y = math::max(content.y + ui::pxf(8.0f), content.y + content.height - height - ui::pxf(8.0f));
	}
	layout.panel = { .x = x, .y = y, .width = width, .height = height };
	float buttons_right = x + width - layout.padding;
	layout.dismiss = {
		.x = buttons_right - dismiss_w,
		.y = y + (height - button_h) * 0.5f,
		.width = dismiss_w,
		.height = button_h,
	};
	layout.link = {
		.x = layout.dismiss.x - layout.gap - link_w,
		.y = layout.dismiss.y,
		.width = link_w,
		.height = button_h,
	};
	return layout;
}

fn void notice_draw(config::Config* config, RLFont font)
{
	if (!notice_visible(config)) return;
	@pool()
	{
		NoticeLayout layout = notice_layout(font, config);
		if (layout.panel.width <= 0.0f) return;
		Theme* t                   = theme::current();
		RLVector2 mouse            = input::mouse_position();
		bool down                  = input::mouse_button_down(rl::RLMouseButton.LEFT);
		ui::PanelStyle panel_style = ui::panel_style();
		panel_style.fill = t.panel_bg;
		panel_style.border = t.panel_border;
		panel_style.shadow_enabled = true;
		ui::panel_draw(layout.panel, panel_style);
		float title_avail    = layout.link.x - layout.gap - (layout.panel.x + layout.padding);
		String shown_title   = ui::elide_text(font, layout.title, layout.title_size, title_avail);
		RLVector2 title_size = ui::measure_text_size(font, shown_title, layout.title_size);
		ui::text_draw_ex(
			font,
			shown_title.zstr_tcopy(),
			{
				.x = layout.panel.x + layout.padding,
				.y = layout.panel.y + (layout.panel.height - title_size[1]) * 0.5f,
			},
			layout.title_size,
			0.0f,
			t.panel_text
		);
		ui::ButtonStyle link_style = ui::button_style();
		link_style.text = t.link;
		ui::ControlState link_state = ui::control_state_full(layout.link, mouse, down, true, false, false, false);
		ui::button_draw(font, layout.link, layout.link_label, layout.button_size, link_state, link_style);
		ui::ControlState dismiss_state = ui::control_state_full(layout.dismiss, mouse, down, true, false, false, false);
		ui::button_draw(
			font,
			layout.dismiss,
			layout.dismiss_label,
			layout.button_size,
			dismiss_state,
			ui::button_style()
		);
		if (ui::pointer_in(layout.link, mouse) || ui::pointer_in(layout.dismiss, mouse))
		{
			ui::request_cursor(rl::RLMouseCursor.POINTING_HAND, 5);
		}
	};
}

fn bool notice_contains(config::Config* config, RLFont font, RLVector2 mouse)
{
	if (!notice_visible(config)) return false;
	bool inside = false;
	@pool()
	{
		NoticeLayout layout = notice_layout(font, config);
		inside = layout.panel.width > 0.0f && ui::pointer_in(layout.panel, mouse);
	};
	return inside;
}

fn NoticeAction notice_click(config::Config* config, RLFont font, RLVector2 mouse)
{
	if (!notice_visible(config)) return NoticeAction.NONE;
	NoticeAction action = NoticeAction.NONE;
	@pool()
	{
		NoticeLayout layout = notice_layout(font, config);
		if (layout.panel.width > 0.0f && ui::pointer_in(layout.link, mouse))
		{
			action = NoticeAction.OPEN_RELEASE;
		}
		else if (layout.panel.width > 0.0f && ui::pointer_in(layout.dismiss, mouse))
		{
			config.set_update_dismissed(config.update_available_version);
			if (config.global_config_loaded) (void)config.save_global();
			action = NoticeAction.DISMISSED;
		}
	};
	return action;
}
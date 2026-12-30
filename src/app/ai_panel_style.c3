module yun;

import raylib6::rl;
import std::math;
import yun::ai;
import yun::settings;
import yun::theme;
import yun::ui;

const float AI_PANEL_DEFAULT_FONT_SIZE = 13.0f;
const float AI_PANEL_DEFAULT_OPACITY   = 0.92f;
const float AI_PANEL_DEFAULT_WIDTH     = 392.0f;

float g_ai_panel_style_scale   = 1.0f;
float g_ai_panel_style_opacity = AI_PANEL_DEFAULT_OPACITY;
float g_ai_panel_style_width   = AI_PANEL_DEFAULT_WIDTH;

fn void ai_panel_style_reset()
{
	g_ai_panel_style_scale = 1.0f;
	g_ai_panel_style_opacity = AI_PANEL_DEFAULT_OPACITY;
	g_ai_panel_style_width = AI_PANEL_DEFAULT_WIDTH;
}

fn void ai_panel_style_apply(App* app)
{
	ai_panel_style_reset();
	if (!app || !app.config) return;
	settings::Settings* s = &app.config.settings;
	float font_size       = (float)s.get_int(settings::SettingId.AI_PANEL_FONT_SIZE);
	float opacity         = (float)s.get_float(settings::SettingId.AI_PANEL_OPACITY);
	float width           = (float)s.get_int(settings::SettingId.AI_PANEL_WIDTH);
	if (font_size < 0.0f) font_size = AI_PANEL_DEFAULT_FONT_SIZE;
	if (opacity < 0.0f) opacity = AI_PANEL_DEFAULT_OPACITY;
	if (width < 0.0f) width = AI_PANEL_DEFAULT_WIDTH;
	g_ai_panel_style_scale = math::clamp(font_size / AI_PANEL_DEFAULT_FONT_SIZE, 0.65f, 1.65f);
	g_ai_panel_style_opacity = math::clamp(opacity, 0.35f, 1.0f);
	g_ai_panel_style_width = math::clamp(width, 280.0f, 640.0f);
}

fn float ai_panel_style_scale()
{
	return g_ai_panel_style_scale;
}

fn float ai_panel_opacity()
{
	return g_ai_panel_style_opacity;
}

fn float ai_panel_width_setting()
{
	return g_ai_panel_style_width;
}

fn float ai_panel_pxf(float base)
{
	return ui::pxf(base * g_ai_panel_style_scale);
}

fn float ai_panel_tpxf(float base)
{
	return ui::tpxf(base * g_ai_panel_style_scale);
}

fn int ai_panel_tpx(int base)
{
	return (int)math::round(ai_panel_tpxf((float)base));
}

fn RLColor ai_panel_alpha_color(RLColor color)
{
	int alpha = (int)color[3] & 0xFF;
	alpha = (int)math::round((float)alpha * g_ai_panel_style_opacity);
	if (alpha < 0) alpha = 0;
	if (alpha > 255) alpha = 255;
	color[3] = (char)alpha;
	return color;
}

fn ui::PanelStyle ai_panel_panel_style()
{
	ui::PanelStyle style = ui::panel_style();
	style.fill = ai_panel_alpha_color(style.fill);
	style.header_bg = ai_panel_alpha_color(style.header_bg);
	return style;
}
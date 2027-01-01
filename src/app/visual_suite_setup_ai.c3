module yun;

import yun::ai;
import yun::card;
import yun::commands;
import yun::editor;
import yun::settings;

const String VISUAL_AI_HTTP_RESPONSE = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\ndata: {\"choices\":[{\"delta\":{\"content\":\"\\tio::printn(\\\"ghost\\\");\"}}]}\n\ndata: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n";

struct VisualFakeHttp
{
	usz offset;
	bool started;
	bool cancelled;
	bool closed;
}

VisualFakeHttp g_visual_http;

fn bool visual_ai_http_start(void* ctx, ai::AiHttpRequest* request)
{
	(void)request;
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.offset = 0;
	fake.started = true;
	fake.cancelled = false;
	fake.closed = false;
	return true;
}

fn ai::AiHttpIoStatus visual_ai_http_read(void* ctx, char* buffer, sz size, sz* out_len)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	*out_len = 0;
	if (fake.cancelled) return ai::AiHttpIoStatus.CANCELLED;
	if (fake.closed) return ai::AiHttpIoStatus.EOF;
	if (size <= 0) return ai::AiHttpIoStatus.WOULD_BLOCK;
	usz remaining = VISUAL_AI_HTTP_RESPONSE.len - fake.offset;
	if (remaining == 0) return ai::AiHttpIoStatus.EOF;
	usz take = (usz)size < remaining ? (usz)size : remaining;
	for (usz i = 0; i < take; i++)
	{
		buffer[i] = VISUAL_AI_HTTP_RESPONSE[fake.offset + i];
	}
	fake.offset += take;
	*out_len = (sz)take;
	return ai::AiHttpIoStatus.DATA;
}

fn bool visual_ai_http_alive(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	return fake.started && !fake.cancelled && !fake.closed;
}

fn void visual_ai_http_cancel(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.cancelled = true;
}

fn void visual_ai_http_close(void* ctx)
{
	VisualFakeHttp* fake = (VisualFakeHttp*)ctx;
	fake.closed = true;
}

fn String visual_ai_http_last_error(void* ctx)
{
	(void)ctx;
	return "";
}

fn ai::AiErrorKind visual_ai_http_last_error_kind(void* ctx)
{
	(void)ctx;
	return ai::AiErrorKind.NONE;
}

fn ai::AiHttpTransport visual_ai_http_transport()
{
	return {
		.ctx = &g_visual_http,
		.start = &visual_ai_http_start,
		.read = &visual_ai_http_read,
		.is_alive = &visual_ai_http_alive,
		.cancel = &visual_ai_http_cancel,
		.close = &visual_ai_http_close,
		.last_error = &visual_ai_http_last_error,
		.last_error_kind = &visual_ai_http_last_error_kind,
	};
}

fn bool visual_suite_setup_ai(App* app, project::Project* project, int state)
{
	if (state < 53 || (state > 61 && state != 70 && state != 71 && state != 79)) return true;
	switch (state)
	{
		case 53:
			{
				app.config.settings.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
				app.config.settings.set_string(
					settings::SettingId.AI_PROVIDER,
					"openai-compatible",
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_string(
					settings::SettingId.AI_MODEL,
					"visual-model",
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_INLINE_COMPLETION,
					true,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_int(
					settings::SettingId.AI_INLINE_DEBOUNCE_MS,
					0,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_OPEN_FILES,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_DIAGNOSTICS,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.config.settings.set_bool(
					settings::SettingId.AI_CONTEXT_IMPORTS,
					false,
					settings::SettingLayer.GLOBAL
				);
				app.ai.apply_settings(&app.config.settings, (String)project.root);
				if (!app.ai.enabled()) return false;
				if (!app.ai.set_http_transport(visual_ai_http_transport())) return false;
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index < 0) return false;
				int index = project.focus(card_index);
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				FileCard* card = &project.cards[index];
				if (!card.buffer || card.buffer.line_count() == 0) return false;
				if (!editor::reload_buffer(card, project.allocator)) return false;
				usz line = 4;
				if (line >= card.buffer.line_count()) line = card.buffer.line_count() - 1;
				card.cursor = card.buffer.line_start(line);
				card.selection_anchor = card.cursor;
				card.preferred_column = 0;
				card.scroll = 0.0f;
				card.scroll_x = 0.0f;
				*app.ui_mode = UiMode.EDIT;
				*app.edit_grace_frames = 0;
				project.editing = true;
				visual_pan_card(app, project, index, 0.9f, 0.0f, 0.0f);
				ai_inline_trigger_explicit(app, (long)(g_visual_clock * 1000.0));
			}
		case 54:
			ai_panel_visual_setup(app, 0);
		case 55:
			ai_panel_visual_setup(app, 1);
		case 56:
			ai_panel_visual_setup(app, 2);
		case 57:
			ai_panel_visual_setup(app, 3);
		case 58:
			ai_panel_visual_setup(app, 4);
		case 59:
			{
				int card_index = visual_find_card(project, "demo.c3");
				if (card_index < 0) return false;
				int index = project.focus(card_index);
				if (index < 0) return false;
				project.selected = index;
				editor::ensure_buffer(&project.cards[index], project.allocator);
				*app.ui_mode = UiMode.EDIT;
				run_command(commands::CommandId.TOGGLE_FOCUS_MODE, app);
				if (project.focus_card < 0) return false;
				ai_panel_visual_setup(app, 5);
			}
		case 60:
			ai_panel_visual_setup(app, 5);
			ai_panel_open_chooser(app, ai::AiPanelChooserKind.ACP_MODEL);
			if (!app.ai_panel || !app.ai_panel.chooser_open) return false;
			ai::ai_panel_chooser_filter_insert_text(app.ai_panel, app.ai_panel.allocator, "deepseek");
			app.ai_panel.chooser_selected = 0;
			app.ai_panel.chooser_scroll = 0;
			app.ai_panel.chooser_wheel_accum = 0.0f;
		case 61:
			ai_panel_visual_setup(app, 6);
			if (!app.ai_panel) return false;
			app.ai_panel.transcript_scroll = 0.0f;
			app.ai_panel.transcript_pinned = true;
		case 70:
			{
				ai_panel_visual_setup(app, 0);
				if (!app.ai_panel || !app.ai) return false;
				ai::AiPanel* panel          = app.ai_panel;
				ai::AiPanelSession* current = panel.active_session();
				if (!current) return false;
				current.streaming = false;
				ai::ai_panel_session_finalize_streaming(current, panel.allocator);
				ai::ai_panel_safe_set(&current.status, panel.allocator, "Session resumed");
				ai::AiRuntimeConfig* cfg = app.ai.runtime_config();
				int earlier              = panel.new_session(cfg, ai::AiPanelMode.AGENT, "Earlier session");
				if (earlier < 0) return false;
				ai::AiPanelSession* recent = panel.active_session();
				if (!recent) return false;
				ai::ai_str_set(&recent.remote_session_id, panel.allocator, "visual-remote-earlier");
				panel.select_session(0);
				ai_panel_open_resume_chooser(app);
				if (!panel.chooser_open || panel.chooser_kind != ai::AiPanelChooserKind.RESUME) return false;
				panel.chooser_selected = 0;
				panel.chooser_scroll = 0;
				panel.chooser_wheel_accum = 0.0f;
			}
		case 71:
			ai_panel_visual_setup(app, 6);
			if (!app.ai_panel) return false;
			app.ai_panel.transcript_scroll = 0.0f;
			app.ai_panel.transcript_pinned = false;
			if (!ai_panel_transcript_select_phrase(app, "Bold")) return false;
		case 79:
			visual_suite_set_theme(app, "yun_light");
			ai_panel_visual_setup(app, 6);
			if (!app.ai_panel) return false;
			app.ai_panel.transcript_scroll = 0.0f;
			app.ai_panel.transcript_pinned = false;
			if (!ai_panel_transcript_select_phrase(app, "Bold")) return false;
	}
	return true;
}
module yun;

import raylib6::rl;
import yun::ai;
import yun::card;
import yun::commands;
import yun::editor;
import yun::findbar;
import yun::input;
import yun::project;
import yun::vim;

fn void ai_inline_mark_changed(App* app)
{
	if (!app) return;
	if (app.content_changed) *app.content_changed = true;
	if (app.find_bar) app.find_bar.mark_dirty();
}

fn bool ai_inline_apply_insert(App* app, FileCard* card, String text, EditorMetrics metrics, double frame_now)
{
	if (!app || !app.project || !card || !card.buffer || text.len == 0) return false;
	if (editor::settings().vim_mode && app.project.vim_state.mode == vim::Mode.INSERT)
	{
		bool changed = false;
		usz index    = 0;
		while (index < text.len)
		{
			int codepoint = 0;
			usz consumed  = editor::utf8_decode(text, index, &codepoint);
			if (consumed == 0) break;
			index += consumed;
			vim::KeyEvent event;
			if (codepoint == '\n')
			{
				event = { .kind = vim::KeyKind.ENTER, .codepoint = 0 };
			}
			else if (codepoint == '\t')
			{
				event = { .kind = vim::KeyKind.TAB, .codepoint = 0 };
			}
			else if (codepoint < 32 || codepoint == 127)
			{
				continue;
			}
			else
			{
				event = { .kind = vim::KeyKind.CHAR, .codepoint = codepoint };
			}
			if (app.project.vim_send_key(card, event, frame_now)) changed = true;
		}
		if (!changed) return false;
		app.project.finish_edit(metrics);
		return true;
	}
	return app.project.editor_insert_inline_text(text, metrics, frame_now);
}

fn void ai_inline_sync_after_insert(App* app, FileCard* card)
{
	if (!app || !app.ai_inline || !app.project || !card || !card.buffer) return;
	AiInlineState* st = app.ai_inline;
	st.target_card = app.project.focused;
	st.target_identity = card.buffer.identity;
	st.target_edit_count = card.buffer.edit_count;
	st.target_length = card.buffer.length();
	st.target_cursor = card.cursor;
	st.target_anchor = card.selection_anchor;
	ai_inline_observe_now(app, card);
}

<* Accepts the visible inline suggestion fully or through the end of its first word. *>
fn bool ai_inline_accept_current(App* app, bool word, EditorMetrics metrics, double frame_now)
{
	if (!app || !app.ai_inline) return false;
	AiInlineState* st = app.ai_inline;
	if (!ai_inline_active_config(
		app
	) || !input::window_focused() || !ai_inline_ui_editing(app) || !ai_inline_vim_ok(app))
	{
		if (ai_inline_has_work(st)) ai_inline_clear(app);
		return false;
	}
	if (st.phase != InlineGhostPhase.VISIBLE || st.ghost_text.len == 0) return false;
	if (!ai_inline_target_matches(app, st))
	{
		ai_inline_clear(app);
		return false;
	}
	FileCard* card = ai_inline_focused_buffer_card(app.project);
	if (!card)
	{
		ai_inline_clear(app);
		return false;
	}
	usz take_len = word ? ai::ai_inline_accept_word_len(st.ghost_text) : st.ghost_text.len;
	if (take_len == 0) return false;
	if (take_len > st.ghost_text.len) take_len = st.ghost_text.len;
	String insert_text = st.ghost_text[0:take_len];
	String remainder   = "";
	if (take_len < st.ghost_text.len)
	{
		remainder = st.ghost_text[take_len:st.ghost_text.len - take_len].copy(st.allocator);
	}
	bool changed = ai_inline_apply_insert(app, card, insert_text, metrics, frame_now);
	if (!changed)
	{
		if (remainder.len > 0) remainder.free(st.allocator);
		ai_inline_clear(app);
		return false;
	}
	if (remainder.len > 0)
	{
		if (st.ghost_text.len > 0) st.ghost_text.free(st.allocator);
		st.ghost_text = remainder;
		st.phase = InlineGhostPhase.VISIBLE;
		st.generation++;
		ai_inline_sync_after_insert(app, card);
	}
	else
	{
		ai_inline_clear(app);
		ai_inline_observe_now(app, card);
	}
	ai_inline_mark_changed(app);
	return true;
}

fn void ai_inline_command_accept(App* app, bool word)
{
	if (!app) return;
	double now = rl::get_time();
	if (ai_inline_accept_current(app, word, app.metrics, now)) return;
	if (!app.notifier) return;
	if (!ai_inline_active_config(app))
	{
		app.notifier.push("AI inline completion is disabled");
	}
	else
	{
		app.notifier.push("No AI inline completion to accept");
	}
}

fn void ai_inline_command_reject(App* app)
{
	if (!app) return;
	AiInlineState* st = app.ai_inline;
	if (st && ai_inline_has_work(st))
	{
		ai_inline_clear(app);
		return;
	}
	if (app.notifier) app.notifier.push("No AI inline completion to reject");
}

<* Handles bound AI inline commands plus default Tab/Esc/Ctrl+Right when a ghost is visible. *>
fn bool ai_inline_handle_input(App* app, EditorMetrics metrics, double frame_now)
{
	if (!app || !app.ai_inline || !app.project) return false;
	if (!app.ui_mode || *app.ui_mode != UiMode.EDIT) return false;
	FileCard* card = ai_inline_focused_buffer_card(app.project);
	if (!card) return false;
	if (app.keymap)
	{
		commands::CommandId[4] ids = {
			commands::CommandId.AI_INLINE_TRIGGER,
			commands::CommandId.AI_INLINE_ACCEPT,
			commands::CommandId.AI_INLINE_ACCEPT_WORD,
			commands::CommandId.AI_INLINE_REJECT,
		};
		for (usz i = 0; i < ids.len; i++)
		{
			if (app.keymap.pressed((int)ids[i], commands::CTX_EDIT))
			{
				run_command(ids[i], app);
				return true;
			}
		}
	}
	if (!ai_inline_ghost_visible(app)) return false;
	if (input::key_pressed(rl::RLKeyboardKey.ESCAPE))
	{
		ai_inline_clear(app);
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.TAB))
	{
		(void)ai_inline_accept_current(app, false, metrics, frame_now);
		return true;
	}
	if (input::key_pressed(rl::RLKeyboardKey.RIGHT) && project::ctrl_down())
	{
		(void)ai_inline_accept_current(app, true, metrics, frame_now);
		return true;
	}
	return false;
}
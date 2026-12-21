module yun::ai;

import std::collections::list;
import std::core::dstring;

const int AI_PANEL_MAX_SESSIONS            = 16;
const int AI_PANEL_MAX_ENTRIES             = 300;
const usz AI_PANEL_MAX_ENTRY_BYTES         = 32 * 1024;
const usz AI_PANEL_MAX_TRANSCRIPT_BYTES    = 512 * 1024;
const usz AI_PANEL_MAX_RAW_RESPONSE        = 256 * 1024;
const usz AI_PANEL_MAX_PROMPT_BYTES        = 16 * 1024;
const int AI_PANEL_MAX_HISTORY             = 100;
const int AI_PANEL_MAX_CHIPS               = 16;
const int AI_PANEL_MAX_PROPOSALS           = 8;
const int AI_PANEL_MAX_PENDING_PERMISSIONS = 16;
const int AI_PANEL_MAX_ALLOW_RULES         = 64;
const usz AI_PANEL_TOOL_ID_BYTES           = 256;
const usz AI_PANEL_TOOL_KEY_BYTES          = 4096;
const usz AI_PANEL_TOOL_TITLE_BYTES        = 512;
const usz AI_PANEL_TOOL_KIND_BYTES         = 128;
const usz AI_PANEL_TOOL_STATUS_BYTES       = 256;
const usz AI_PANEL_TOOL_PATH_BYTES         = 512;
const usz AI_PANEL_TOOL_COMMAND_BYTES      = 4096;
const usz AI_PANEL_TOOL_DIFF_PATH_BYTES    = 512;
const usz AI_PANEL_TOOL_DIFF_TEXT_BYTES    = 4096;
const usz AI_PANEL_TOOL_TEXT_BYTES         = 8192;

enum AiPanelMode : int
{
	AGENT,
	MODEL,
}

enum AiPanelMenuTarget : int
{
	NONE,
	SESSION,
	TRANSCRIPT,
	PROMPT,
}

enum AiPanelChooserKind : int
{
	NONE,
	NEW_THREAD,
	AGENT,
	PROVIDER,
	MODEL,
	ACP_MODEL,
	ACP_MODE,
	ACP_VARIANT,
	CONTEXT,
}

enum AiPanelEntryKind : int
{
	USER,
	ASSISTANT,
	THOUGHT,
	TOOL,
	PLAN,
	ERROR,
	STATUS,
}

struct AiPanelEntry
{
	AiPanelEntryKind kind;
	String text;
	bool streaming;
	String tool_call_id;
	String tool_call_key;
	String tool_title;
	String tool_kind;
	String tool_status;
	String path;
	String command;
	bool has_diff;
	String diff_path;
	String diff_old;
	String diff_new;
	usz counted_bytes;
}

struct AiPanelChip
{
	String label;
	AiContextItem item;
}

struct AiPanelSession
{
	int id;
	String title;
	AiPanelMode mode;
	String agent_id;
	String agent_name;
	String provider_id;
	String provider_name;
	String model_id;
	String remote_session_id;
	AiRequestRef request;
	AiRequestRef session_request;
	bool streaming;
	bool awaiting_session;
	bool awaiting_acp_init;
	bool has_pending_prompt;
	String pending_prompt;
	List{AiContextItem} pending_context;
	String last_prompt;
	bool quick_expect_edit;
	int quick_action_id;
	String quick_title;
	List{AiPanelEntry} entries;
	List{String} history;
	List{AiPanelChip} chips;
	AiUsage usage;
	bool has_usage;
	double prompt_start_ms;
	double elapsed_ms;
	bool has_duration;
	String status;
	String error;
	String raw_response;
	bool proposal_ready;
	AiSanitizer sanitizer;
	AiPanelEntryKind sanitizer_kind;
	usz transcript_bytes;
	ulong service_epoch;
	long acp_generation;
	long init_request_id;
	ulong request_dropped_base;
	AcpConfigOptions config_options;
	AcpAvailableCommands available_commands;
	AiRequestRef config_request;
}

struct AiPendingPermission
{
	int id;
	AcpPermissionRequest* request;
	int session_id;
}

struct AiPanel
{
	Allocator allocator;
	bool visible;
	bool focused;
	bool consumed;
	int selected_session;
	int next_session_id;
	int selected_proposal;
	int selected_file;
	bool show_diff;
	List{AiPanelSession} sessions;
	List{AiProposal} proposals;
	List{AiPendingPermission} permissions;
	List{String} allowed_rules;
	String prompt;
	usz caret;
	usz anchor;
	float transcript_scroll;
	bool transcript_pinned;
	float prompt_scroll;
	int history_cursor;
	String history_draft;
	bool prompt_drag;
	int permission_selected;
	int tabs_scroll;
	String clipboard;
	bool renaming;
	int rename_session_index;
	String rename_text;
	usz rename_caret;
	AiPanelMenuTarget context_menu_target;
	int context_menu_session_index;
	bool context_menu_open;
	int context_menu_selected;
	float context_menu_x;
	float context_menu_y;
	AiPanelChooserKind chooser_kind;
	bool chooser_open;
	int chooser_session_index;
	int chooser_selected;
	int chooser_scroll;
	float chooser_x;
	float chooser_y;
	String chooser_filter;
	int slash_selected;
	bool slash_dismissed;
	usz slash_dismissed_start;
}

fn String ai_panel_redact_owned(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	return ai_redact_text(allocator, text);
}

fn String ai_panel_safe_copy(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	String redacted = ai_redact_text(allocator, text);
	String safe     = ai_sanitize_display(allocator, redacted);
	redacted.free(allocator);
	return safe;
}

fn String ai_panel_rich_safe_copy(Allocator allocator, String text)
{
	if (text.len == 0) return "";
	String redacted = ai_redact_text(allocator, text);
	String safe     = ai_sanitize_rich_display(allocator, redacted);
	redacted.free(allocator);
	return safe;
}

fn void ai_panel_safe_set(String* field, Allocator allocator, String text)
{
	if (field.len > 0) field.free(allocator);
	*field = ai_panel_safe_copy(allocator, text);
}

fn String ai_panel_truncate_safe_copy(Allocator allocator, String safe, usz max_bytes)
{
	if (safe.len <= max_bytes) return safe;
	usz keep         = max_bytes > 3 ? max_bytes - 3 : max_bytes;
	usz cut          = ai_utf8_prefix_len_safe(safe, keep);
	String truncated = max_bytes > 3 ? string::format(allocator, "%s...", safe[0:cut]) : safe[0:cut].copy(allocator);
	safe.free(allocator);
	return truncated;
}

fn String ai_panel_bounded_safe_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	String safe = ai_panel_safe_copy(allocator, text);
	return ai_panel_truncate_safe_copy(allocator, safe, max_bytes);
}

fn String ai_panel_bounded_rich_safe_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	String safe = ai_panel_rich_safe_copy(allocator, text);
	return ai_panel_truncate_safe_copy(allocator, safe, max_bytes);
}

fn usz ai_panel_entry_byte_total(AiPanelEntry* entry)
{
	return entry.text.len + entry.tool_call_id.len + entry.tool_call_key.len + entry.tool_title.len
		+ entry.tool_kind.len
		+ entry.tool_status.len
		+ entry.path.len
		+ entry.command.len
		+ entry.diff_path.len
		+ entry.diff_old.len
		+ entry.diff_new.len;
}

fn void ai_panel_entry_recount(AiPanelSession* session, AiPanelEntry* entry)
{
	usz old = entry.counted_bytes;
	if (session.transcript_bytes >= old)
	{
		session.transcript_bytes -= old;
	}
	else
	{
		session.transcript_bytes = 0;
	}
	entry.counted_bytes = ai_panel_entry_byte_total(entry);
	session.transcript_bytes += entry.counted_bytes;
}

fn void AiPanelSession.clear_pending_prompt(&self, Allocator allocator)
{
	ai_str_clear(&self.pending_prompt, allocator);
	self.clear_pending_context(allocator);
	self.has_pending_prompt = false;
}

fn void AiPanelEntry.init(&self, Allocator allocator, AiPanelEntryKind kind)
{
	*self = { };
	self.kind = kind;
	self.streaming = kind == AiPanelEntryKind.ASSISTANT || kind == AiPanelEntryKind.THOUGHT
		|| kind == AiPanelEntryKind.USER;
	self.text = "";
	self.tool_call_id = "";
	self.tool_call_key = "";
	self.tool_title = "";
	self.tool_kind = "";
	self.tool_status = "";
	self.path = "";
	self.command = "";
	self.diff_path = "";
	self.diff_old = "";
	self.diff_new = "";
	self.has_diff = false;
	(void)allocator;
}

fn void AiPanelEntry.clear_fields(&self, Allocator allocator)
{
	ai_str_clear(&self.text, allocator);
	ai_str_clear(&self.tool_call_id, allocator);
	ai_str_clear(&self.tool_call_key, allocator);
	ai_str_clear(&self.tool_title, allocator);
	ai_str_clear(&self.tool_kind, allocator);
	ai_str_clear(&self.tool_status, allocator);
	ai_str_clear(&self.path, allocator);
	ai_str_clear(&self.command, allocator);
	ai_str_clear(&self.diff_path, allocator);
	ai_str_clear(&self.diff_old, allocator);
	ai_str_clear(&self.diff_new, allocator);
	self.has_diff = false;
	self.streaming = false;
	self.counted_bytes = 0;
}

fn void AiPanelEntry.destroy(&self, Allocator allocator)
{
	self.clear_fields(allocator);
}

fn void AiPanelChip.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.label, allocator);
	self.item.destroy(allocator);
}

fn void AiPanelSession.init(&self, Allocator allocator, int id)
{
	*self = { };
	self.id = id;
	self.title = "";
	self.mode = AiPanelMode.AGENT;
	self.agent_id = "";
	self.agent_name = "";
	self.provider_id = "";
	self.provider_name = "";
	self.model_id = "";
	self.remote_session_id = "";
	self.request = ai_request_none();
	self.session_request = ai_request_none();
	self.streaming = false;
	self.awaiting_session = false;
	self.awaiting_acp_init = false;
	self.has_pending_prompt = false;
	self.pending_prompt = "";
	self.last_prompt = "";
	self.pending_context.init(allocator);
	self.quick_expect_edit = false;
	self.quick_action_id = -1;
	self.quick_title = "";
	self.entries.init(allocator);
	self.history.init(allocator);
	self.chips.init(allocator);
	self.usage.init();
	self.has_usage = false;
	self.prompt_start_ms = 0.0;
	self.elapsed_ms = 0.0;
	self.has_duration = false;
	self.status = "";
	self.error = "";
	self.raw_response = "";
	self.proposal_ready = false;
	self.sanitizer.init();
	self.sanitizer_kind = AiPanelEntryKind.ASSISTANT;
	self.transcript_bytes = 0;
	self.service_epoch = 0;
	self.acp_generation = 0;
	self.init_request_id = -1;
	self.request_dropped_base = 0;
	acp_config_options_init(&self.config_options, allocator);
	acp_available_commands_init(&self.available_commands, allocator);
	self.config_request = ai_request_none();
}

fn void AiPanelSession.set_config_options(&self, AcpConfigOptions* source)
{
	acp_config_options_clear(&self.config_options);
	if (source != null) acp_config_options_copy(&self.config_options, source);
}

fn void AiPanelSession.set_available_commands(&self, AcpAvailableCommands* source)
{
	acp_available_commands_clear(&self.available_commands);
	if (source != null) acp_available_commands_copy(&self.available_commands, source);
}

fn void AiPanelSession.clear_pending_context(&self, Allocator allocator)
{
	for (sz i = 0; i < self.pending_context.len(); i++)
	{
		self.pending_context.get_ref(i).destroy(allocator);
	}
	self.pending_context.clear();
}

fn void AiPanelSession.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.title, allocator);
	ai_str_clear(&self.agent_id, allocator);
	ai_str_clear(&self.agent_name, allocator);
	ai_str_clear(&self.provider_id, allocator);
	ai_str_clear(&self.provider_name, allocator);
	ai_str_clear(&self.model_id, allocator);
	ai_str_clear(&self.remote_session_id, allocator);
	ai_str_clear(&self.pending_prompt, allocator);
	ai_str_clear(&self.last_prompt, allocator);
	ai_str_clear(&self.quick_title, allocator);
	ai_str_clear(&self.status, allocator);
	ai_str_clear(&self.error, allocator);
	ai_str_clear(&self.raw_response, allocator);
	self.clear_pending_context(allocator);
	self.pending_context.free();
	for (sz i = 0; i < self.entries.len(); i++)
	{
		self.entries.get_ref(i).destroy(allocator);
	}
	self.entries.free();
	for (sz i = 0; i < self.history.len(); i++)
	{
		ai_str_clear(self.history.get_ref(i), allocator);
	}
	self.history.free();
	for (sz i = 0; i < self.chips.len(); i++)
	{
		self.chips.get_ref(i).destroy(allocator);
	}
	self.chips.free();
	self.usage.destroy(allocator);
	acp_config_options_destroy(&self.config_options);
	self.config_options.options.free();
	acp_available_commands_destroy(&self.available_commands);
	self.available_commands.commands.free();
}

fn void AiPanel.init(&self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
	self.visible = false;
	self.focused = false;
	self.consumed = false;
	self.selected_session = -1;
	self.next_session_id = 1;
	self.selected_proposal = -1;
	self.selected_file = 0;
	self.show_diff = false;
	self.sessions.init(allocator);
	self.proposals.init(allocator);
	self.permissions.init(allocator);
	self.allowed_rules.init(allocator);
	self.prompt = "";
	self.caret = 0;
	self.anchor = 0;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.prompt_scroll = 0.0f;
	self.history_cursor = -1;
	self.history_draft = "";
	self.prompt_drag = false;
	self.permission_selected = -1;
	self.tabs_scroll = 0;
	self.clipboard = "";
	self.renaming = false;
	self.rename_session_index = -1;
	self.rename_text = "";
	self.rename_caret = 0;
	self.context_menu_target = AiPanelMenuTarget.NONE;
	self.context_menu_session_index = -1;
	self.context_menu_open = false;
	self.context_menu_selected = 0;
	self.context_menu_x = 0.0f;
	self.context_menu_y = 0.0f;
	self.chooser_kind = AiPanelChooserKind.NONE;
	self.chooser_open = false;
	self.chooser_session_index = -1;
	self.chooser_selected = 0;
	self.chooser_scroll = 0;
	self.chooser_x = 0.0f;
	self.chooser_y = 0.0f;
	self.chooser_filter = "";
	self.slash_selected = 0;
	self.slash_dismissed = false;
	self.slash_dismissed_start = 0;
}

fn void AiPanel.close_popups(&self)
{
	self.context_menu_open = false;
	self.context_menu_target = AiPanelMenuTarget.NONE;
	self.context_menu_selected = 0;
	self.context_menu_session_index = -1;
	self.chooser_open = false;
	self.chooser_kind = AiPanelChooserKind.NONE;
	self.chooser_session_index = -1;
	self.chooser_selected = 0;
	self.chooser_scroll = 0;
	ai_str_clear(&self.chooser_filter, self.allocator);
	self.cancel_rename();
}

fn void AiPanel.cancel_rename(&self)
{
	self.renaming = false;
	self.rename_session_index = -1;
	self.rename_caret = 0;
	ai_str_clear(&self.rename_text, self.allocator);
}

fn void AiPanel.begin_rename_session(&self, int index)
{
	AiPanelSession* session = self.session_at(index);
	if (!session) return;
	self.close_popups();
	ai_str_clear(&self.rename_text, self.allocator);
	self.rename_text = session.title.copy(self.allocator);
	self.rename_caret = self.rename_text.len;
	self.rename_session_index = index;
	self.renaming = true;
}

fn bool AiPanel.commit_rename_session(&self)
{
	if (!self.renaming) return false;
	AiPanelSession* session = self.session_at(self.rename_session_index);
	String trimmed          = self.rename_text.trim();
	bool ok                 = trimmed.len > 0 && session != null;
	if (ok)
	{
		String safe = ai_panel_bounded_safe_copy(self.allocator, trimmed, 128);
		if (session.title.len > 0) session.title.free(self.allocator);
		session.title = safe;
	}
	self.cancel_rename();
	return ok;
}

fn void AiPanel.destroy(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		self.sessions.get_ref(i).destroy(self.allocator);
	}
	self.sessions.free();
	for (sz i = 0; i < self.proposals.len(); i++)
	{
		self.proposals.get_ref(i).destroy(self.allocator);
	}
	self.proposals.free();
	for (sz i = 0; i < self.permissions.len(); i++)
	{
		acp_permission_destroy(self.permissions.get(i).request);
	}
	self.permissions.free();
	for (sz i = 0; i < self.allowed_rules.len(); i++)
	{
		ai_str_clear(self.allowed_rules.get_ref(i), self.allocator);
	}
	self.allowed_rules.free();
	ai_str_clear(&self.prompt, self.allocator);
	ai_str_clear(&self.history_draft, self.allocator);
	ai_str_clear(&self.clipboard, self.allocator);
	self.renaming = false;
	ai_str_clear(&self.rename_text, self.allocator);
	ai_str_clear(&self.chooser_filter, self.allocator);
	self.visible = false;
	self.focused = false;
}

fn void AiPanel.open(&self)
{
	self.visible = true;
	self.focused = true;
	self.consumed = false;
}

fn void AiPanel.close(&self)
{
	self.visible = false;
	self.focused = false;
	self.show_diff = false;
	self.prompt_drag = false;
	self.close_popups();
}

fn void AiPanel.toggle(&self)
{
	if (self.visible)
	{
		self.close();
	}
	else
	{
		self.open();
	}
}

fn void AiPanel.leave_focus(&self)
{
	self.focused = false;
	self.prompt_drag = false;
	self.close_popups();
}

fn AiPanelSession* AiPanel.session_at(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return null;
	return self.sessions.get_ref((sz)index);
}

fn AiPanelSession* AiPanel.active_session(&self)
{
	return self.session_at(self.selected_session);
}

fn int AiPanel.find_session_id(&self, int id)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if (self.sessions.get(i).id == id) return (int)i;
	}
	return -1;
}

fn int AiPanel.find_session_remote(&self, String remote_id)
{
	if (remote_id.len == 0) return -1;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		String remote = self.sessions.get(i).remote_session_id;
		if (remote.len > 0 && remote.compare_to(remote_id) == 0) return (int)i;
	}
	return -1;
}

fn void ai_panel_session_set_metadata(AiPanelSession* session, Allocator allocator, AiRuntimeConfig* config)
{
	if (!config) return;
	if (session.agent_id.compare_to(config.agent_id) != 0) ai_str_set(&session.agent_id, allocator, config.agent_id);
	if (session.agent_name.compare_to(config.agent_display_name) != 0)
	{
		ai_str_set(&session.agent_name, allocator, config.agent_display_name);
	}
	if (session.provider_id.compare_to(config.provider_id) != 0)
	{
		ai_str_set(&session.provider_id, allocator, config.provider_id);
	}
	if (session.provider_name.compare_to(config.provider_display_name) != 0)
	{
		ai_str_set(&session.provider_name, allocator, config.provider_display_name);
	}
	if (session.model_id.compare_to(config.model_id) != 0) ai_str_set(&session.model_id, allocator, config.model_id);
}

fn void AiPanel.sync_config(&self, AiRuntimeConfig* config)
{
	if (!config) return;
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		ai_panel_session_set_metadata(self.sessions.get_ref(i), self.allocator, config);
	}
}

fn int AiPanel.new_session(&self, AiRuntimeConfig* config, AiPanelMode mode, String title)
{
	if (self.sessions.len() >= (sz)AI_PANEL_MAX_SESSIONS) return -1;
	int id = self.next_session_id;
	self.next_session_id++;
	AiPanelSession session;
	session.init(self.allocator, id);
	session.mode = mode;
	bool explicit_title = title.len > 0;
	if (explicit_title)
	{
		session.title = ai_panel_safe_copy(self.allocator, title);
	}
	else
	{
		session.title = string::format(self.allocator, "Session %d", (long)id);
	}
	ai_panel_session_set_metadata(&session, self.allocator, config);
	if (!explicit_title && config != null && config.has_agent)
	{
		if (mode == AiPanelMode.AGENT)
		{
			String label = config.agent_display_name.len > 0 ? config.agent_display_name : config.agent_id;
			if (label.len > 0)
			{
				if (session.title.len > 0) session.title.free(self.allocator);
				session.title = string::format(self.allocator, "Agent: %s", label);
			}
		}
		else
		{
			String provider = config.provider_display_name.len > 0 ? config.provider_display_name : config.provider_id;
			if (provider.len > 0)
			{
				if (session.title.len > 0) session.title.free(self.allocator);
				session.title = string::format(self.allocator, "Chat: %s", provider);
			}
		}
	}
	self.sessions.push(session);
	self.selected_session = (int)self.sessions.len() - 1;
	self.history_cursor = -1;
	self.show_diff = false;
	self.selected_proposal = -1;
	self.selected_file = 0;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
	self.slash_selected = 0;
	self.slash_dismissed = false;
	return self.selected_session;
}

fn void AiPanel.select_session(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return;
	if (self.selected_session != index)
	{
		self.selected_session = index;
		self.transcript_scroll = 0.0f;
		self.transcript_pinned = true;
		self.history_cursor = -1;
		self.show_diff = false;
		self.selected_file = 0;
		self.permission_selected = -1;
		self.close_popups();
		self.slash_selected = 0;
		self.slash_dismissed = false;
	}
}

fn void AiPanel.cycle_session(&self, int delta)
{
	int count = (int)self.sessions.len();
	if (count == 0) return;
	int next = (self.selected_session + delta) % count;
	if (next < 0) next += count;
	self.select_session(next);
}

fn void AiPanel.remove_session(&self, int index)
{
	if (index < 0 || index >= (int)self.sessions.len()) return;
	int selected        = self.selected_session;
	bool active_removed = index == selected;
	self.sessions.get_ref((sz)index).destroy(self.allocator);
	self.sessions.remove_at((sz)index);
	int remaining = (int)self.sessions.len();
	if (remaining == 0)
	{
		self.selected_session = -1;
	}
	else if (active_removed)
	{
		if (selected >= remaining) selected = remaining - 1;
		self.selected_session = selected;
	}
	else if (selected > index)
	{
		self.selected_session = selected - 1;
	}
	else if (selected >= remaining)
	{
		self.selected_session = remaining - 1;
	}
	if (active_removed || remaining == 0)
	{
		self.transcript_scroll = 0.0f;
		self.transcript_pinned = true;
		self.history_cursor = -1;
		self.show_diff = false;
		self.selected_file = 0;
		self.permission_selected = -1;
		self.slash_selected = 0;
		self.slash_dismissed = false;
	}
	self.close_popups();
}

fn void AiPanel.clear_transcript_session(&self, int index)
{
	AiPanelSession* session = self.session_at(index);
	if (!session) return;
	for (sz i = 0; i < session.entries.len(); i++)
	{
		session.entries.get_ref(i).destroy(self.allocator);
	}
	session.entries.clear();
	session.transcript_bytes = 0;
	session.proposal_ready = false;
	ai_str_clear(&session.raw_response, self.allocator);
	session.sanitizer.init();
	session.sanitizer_kind = AiPanelEntryKind.ASSISTANT;
	self.transcript_scroll = 0.0f;
	self.transcript_pinned = true;
}

fn String ai_panel_bounded_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	if (text.len <= max_bytes) return text.copy(allocator);
	usz cut = ai_utf8_prefix_len_safe(text, max_bytes);
	return text[0:cut].copy(allocator);
}

fn void AiPanel.clipboard_set(&self, String text)
{
	ai_str_clear(&self.clipboard, self.allocator);
	if (text.len > 0) self.clipboard = ai_panel_bounded_copy(self.allocator, text, 256 * 1024);
}

fn String AiPanel.transcript_copy_text(&self, Allocator allocator, bool last_message_only)
{
	AiPanelSession* session = self.active_session();
	if (!session || session.entries.len() == 0) return "";
	DString out;
	out.init(allocator, 256);
	sz start = 0;
	if (last_message_only)
	{
		start = -1;
		for (sz i = session.entries.len(); i > 0; i--)
		{
			AiPanelEntry* entry = session.entries.get_ref(i - 1);
			if (entry.kind == AiPanelEntryKind.USER || entry.kind == AiPanelEntryKind.ASSISTANT)
			{
				if (entry.text.len > 0)
				{
					start = (sz)(i - 1);
					break;
				}
			}
		}
		if (start < 0)
		{
			for (sz i = session.entries.len(); i > 0; i--)
			{
				AiPanelEntry* entry = session.entries.get_ref(i - 1);
				if (entry.text.len > 0)
				{
					start = (sz)(i - 1);
					break;
				}
			}
		}
		if (start < 0)
		{
			out.free();
			return "";
		}
	}
	usz max_bytes = 256 * 1024;
	for (sz i = start; i < session.entries.len(); i++)
	{
		AiPanelEntry* entry = session.entries.get_ref(i);
		if (entry.text.len == 0) continue;
		String label = "";
		if (!last_message_only)
		{
			switch (entry.kind)
			{
				case AiPanelEntryKind.USER:
					label = "You: ";
				case AiPanelEntryKind.ASSISTANT:
					label = "AI: ";
				case AiPanelEntryKind.THOUGHT:
					label = "Thinking: ";
				case AiPanelEntryKind.TOOL:
					label = "Tool: ";
				case AiPanelEntryKind.PLAN:
					label = "Plan: ";
				case AiPanelEntryKind.ERROR:
					label = "Error: ";
				case AiPanelEntryKind.STATUS:
					label = "";
			}
		}
		usz label_len = label.len;
		usz out_len   = (usz)out.len();
		usz room      = max_bytes > out_len ? max_bytes - out_len : 0;
		if (room == 0) break;
		if (out.len() > 0)
		{
			if (room < 2) break;
			out.append_string("\n\n");
			room -= 2;
		}
		if (label_len > room) label_len = room;
		out.append_bytes(label[0:label_len]);
		room -= label_len;
		String plain   = ai_sanitize_strip_ansi(allocator, entry.text);
		usz text_len   = plain.len < room ? plain.len : ai_utf8_prefix_len_safe(plain, room);
		bool truncated = text_len < plain.len;
		out.append_bytes(plain[0:text_len]);
		plain.free(allocator);
		if (truncated) break;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void ai_panel_chooser_filter_clear(AiPanel* panel, Allocator allocator)
{
	if (!panel) return;
	ai_str_clear(&panel.chooser_filter, allocator);
}

fn void ai_panel_chooser_filter_insert_text(AiPanel* panel, Allocator allocator, String text)
{
	if (!panel || text.len == 0) return;
	DString out;
	out.init(allocator, (sz)(panel.chooser_filter.len + text.len));
	out.append_bytes(panel.chooser_filter[0:panel.chooser_filter.len]);
	out.append_string(text);
	String next = ai_panel_bounded_copy(allocator, out.str_view(), 64);
	out.free();
	ai_str_clear(&panel.chooser_filter, allocator);
	panel.chooser_filter = next;
}

fn void ai_panel_chooser_filter_backspace(AiPanel* panel, Allocator allocator)
{
	if (!panel || panel.chooser_filter.len == 0) return;
	usz next = ai_utf8_prev_safe(panel.chooser_filter, panel.chooser_filter.len);
	DString out;
	out.init(allocator, (sz)next);
	out.append_bytes(panel.chooser_filter[0:next]);
	String result = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.chooser_filter, allocator);
	panel.chooser_filter = result;
}

fn void ai_panel_rename_insert_text(AiPanel* panel, Allocator allocator, String text)
{
	if (!panel || !panel.renaming || text.len == 0) return;
	usz start = panel.rename_caret <= panel.rename_text.len ? panel.rename_caret : panel.rename_text.len;
	DString out;
	out.init(allocator, (sz)(panel.rename_text.len + text.len));
	out.append_bytes(panel.rename_text[0:start]);
	out.append_string(text);
	out.append_bytes(panel.rename_text[start:panel.rename_text.len - start]);
	String next = ai_panel_bounded_copy(allocator, out.str_view(), 128);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = next;
	panel.rename_caret = start + text.len;
	if (panel.rename_caret > panel.rename_text.len) panel.rename_caret = panel.rename_text.len;
}

fn void ai_panel_rename_backspace(AiPanel* panel, Allocator allocator)
{
	if (!panel || !panel.renaming || panel.rename_caret == 0) return;
	usz start = panel.rename_caret;
	if (start > panel.rename_text.len) start = panel.rename_text.len;
	usz prev = ai_utf8_prev_safe(panel.rename_text, start);
	DString out;
	out.init(allocator, (sz)panel.rename_text.len);
	out.append_bytes(panel.rename_text[0:prev]);
	out.append_bytes(panel.rename_text[start:panel.rename_text.len - start]);
	String next = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = next;
	panel.rename_caret = prev;
}

fn void ai_panel_rename_delete(AiPanel* panel, Allocator allocator)
{
	if (!panel || !panel.renaming || panel.rename_caret >= panel.rename_text.len) return;
	usz start = panel.rename_caret;
	usz next  = ai_utf8_next_safe(panel.rename_text, start);
	DString out;
	out.init(allocator, (sz)panel.rename_text.len);
	out.append_bytes(panel.rename_text[0:start]);
	out.append_bytes(panel.rename_text[next:panel.rename_text.len - next]);
	String result = out.str_view().copy(allocator);
	out.free();
	ai_str_clear(&panel.rename_text, allocator);
	panel.rename_text = result;
}

fn void ai_panel_rename_move(AiPanel* panel, int delta)
{
	if (!panel || !panel.renaming) return;
	if (delta < 0)
	{
		panel.rename_caret = ai_utf8_prev_safe(panel.rename_text, panel.rename_caret);
	}
	else if (delta > 0)
	{
		panel.rename_caret = ai_utf8_next_safe(panel.rename_text, panel.rename_caret);
	}
}

fn void ai_panel_entry_clear_from_session(AiPanelSession* session, Allocator allocator, sz index)
{
	if (index < 0 || index >= session.entries.len()) return;
	AiPanelEntry* entry = session.entries.get_ref(index);
	if (session.transcript_bytes >= entry.counted_bytes)
	{
		session.transcript_bytes -= entry.counted_bytes;
	}
	else
	{
		session.transcript_bytes = 0;
	}
	entry.destroy(allocator);
	session.entries.remove_at(index);
}

fn AiPanelEntry* ai_panel_session_add_entry(
	Allocator allocator,
	AiPanelSession* session,
	AiPanelEntryKind kind,
	String text
)
{
	AiPanelEntry entry;
	entry.init(allocator, kind);
	entry.text = ai_panel_bounded_rich_safe_copy(allocator, text, AI_PANEL_MAX_ENTRY_BYTES);
	entry.streaming = false;
	entry.counted_bytes = ai_panel_entry_byte_total(&entry);
	while (session.entries.len() >= (sz)AI_PANEL_MAX_ENTRIES
		|| session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		if (session.entries.len() == 0) break;
		ai_panel_entry_clear_from_session(session, allocator, 0);
	}
	if (session.transcript_bytes + entry.counted_bytes > AI_PANEL_MAX_TRANSCRIPT_BYTES)
	{
		usz room       = AI_PANEL_MAX_TRANSCRIPT_BYTES > session.transcript_bytes
			? AI_PANEL_MAX_TRANSCRIPT_BYTES - session.transcript_bytes
			: 0;
		usz keep       = room > 3 ? room - 3 : room;
		usz cut        = ai_utf8_prefix_len_safe(entry.text, keep);
		String trimmed = room > 3
			? string::format(allocator, "%s...", entry.text[0:cut])
			: entry.text[0:cut].copy(allocator);
		entry.text.free(allocator);
		entry.text = trimmed;
		entry.counted_bytes = ai_panel_entry_byte_total(&entry);
	}
	session.entries.push(entry);
	session.transcript_bytes += entry.counted_bytes;
	return session.entries.get_ref(session.entries.len() - 1);
}

fn usz ai_utf8_prefix_len_safe(String text, usz max_bytes)
{
	if (max_bytes >= text.len) return text.len;
	usz end = max_bytes;
	while (end > 0 && (((int)text[end] & 0xC0) == 0x80)) end--;
	return end;
}

fn void AiPanel.add_status(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.STATUS, text);
}

fn String ai_panel_agent_error_hint(AiPanelSession* session, String text)
{
	if (!session || session.mode != AiPanelMode.AGENT) return "";
	if (text.contains("Settings > Integrations > AI")) return "";
	if (text.contains(
		"not found"
	) || text.contains(
		"Not found"
	) || text.contains(
		"No such file"
	) || text.contains("failed to start ACP agent") || text.contains("command not found"))
	{
		if (session.agent_id.compare_to("opencode") == 0)
		{
			return "Install OpenCode or set the ACP agent command in Settings > Integrations > AI.";
		}
		return "Install the ACP agent or set the ACP agent command in Settings > Integrations > AI.";
	}
	if (text.contains(
		"auth"
	) || text.contains(
		"Auth"
	) || text.contains(
		"login"
	) || text.contains(
		"Login"
	) || text.contains(
		"credential"
	) || text.contains("Credential") || text.contains("Unauthorized") || text.contains("unauthorized"))
	{
		if (session.agent_id.compare_to("opencode") == 0)
		{
			return "If OpenCode needs login, run `opencode auth login` in the console, then Retry.";
		}
		return "Check the agent login in its native CLI, then Retry.";
	}
	return "";
}

fn void AiPanel.add_error(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	String shown = text;
	String hint  = ai_panel_agent_error_hint(session, text);
	if (hint.len > 0)
	{
		shown = string::format(self.allocator, "%s\n%s", text, hint);
	}
	ai_panel_safe_set(&session.error, self.allocator, shown);
	self.set_session_status(session_index, "Error");
	(void)ai_panel_session_add_entry(self.allocator, session, AiPanelEntryKind.ERROR, shown);
	if (hint.len > 0) shown.free(self.allocator);
}

fn void AiPanel.set_session_status(&self, int session_index, String text)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	ai_panel_safe_set(&session.status, self.allocator, text);
}

fn void AiPanel.clear_session_status(&self, int session_index)
{
	AiPanelSession* session = self.session_at(session_index);
	if (!session) return;
	ai_str_clear(&session.status, self.allocator);
	ai_str_clear(&session.error, self.allocator);
}

fn bool ai_panel_session_active_work(AiPanelSession* session)
{
	if (!session) return false;
	return session.streaming || session.awaiting_session || session.awaiting_acp_init || session.has_pending_prompt
		|| session.request.active()
		|| session.session_request.active()
		|| session.config_request.active();
}

fn bool AiPanel.has_active_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if (ai_panel_session_active_work(self.sessions.get_ref(i))) return true;
	}
	return self.permissions.len() > 0;
}

fn bool AiPanel.has_model_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.MODEL && (session.streaming || session.request.active())) return true;
	}
	return false;
}

fn bool AiPanel.has_other_model_work(&self, int session_index)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		if ((int)i == session_index) continue;
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.MODEL && (session.streaming || session.request.active())) return true;
	}
	return false;
}

fn bool AiPanel.has_agent_work(&self)
{
	for (sz i = 0; i < self.sessions.len(); i++)
	{
		AiPanelSession* session = self.sessions.get_ref(i);
		if (session.mode == AiPanelMode.AGENT && ai_panel_session_active_work(session)) return true;
	}
	return self.permissions.len() > 0;
}
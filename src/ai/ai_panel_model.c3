module yun::ai;

import std::collections::list;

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
	RESUME,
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
	bool collapsed;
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
	bool resume_only;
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
	bool transcript_selecting;
	bool transcript_selection_dragging;
	bool transcript_has_selection;
	bool transcript_text_focused;
	usz transcript_sel_anchor;
	usz transcript_sel_focus;
	float transcript_preferred_x;
	bool transcript_has_preferred_x;
	float transcript_drag_x;
	float transcript_drag_y;
	bool transcript_drag_moved;
	ulong transcript_selection_hash;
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
	float chooser_wheel_accum;
	float chooser_x;
	float chooser_y;
	String chooser_filter;
	int slash_selected;
	int slash_scroll;
	float slash_wheel_accum;
	bool slash_dismissed;
	usz slash_dismissed_start;
	bool persist_dirty;
	long persist_last_ms;
	AiSessionCatalog session_catalog;
	bool pending_resume_project_switch;
	String pending_resume_id;
	String pending_resume_project;
	String pending_resume_agent;
	String pending_resume_title;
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

fn bool ai_panel_entry_collapsible(AiPanelEntryKind kind)
{
	return kind == AiPanelEntryKind.THOUGHT || kind == AiPanelEntryKind.TOOL || kind == AiPanelEntryKind.PLAN
		|| kind == AiPanelEntryKind.STATUS;
}

fn void AiPanelEntry.init(&self, Allocator allocator, AiPanelEntryKind kind)
{
	*self = { };
	self.kind = kind;
	self.streaming = kind == AiPanelEntryKind.ASSISTANT || kind == AiPanelEntryKind.THOUGHT
		|| kind == AiPanelEntryKind.USER;
	self.collapsed = ai_panel_entry_collapsible(kind);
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
	self.resume_only = false;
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
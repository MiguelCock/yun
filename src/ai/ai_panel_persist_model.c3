module yun::ai;

import std::collections::list;
import std::core::mem::alloc;

const String AI_SESSIONS_VERSION                  = "1";
const String AI_SESSIONS_DIR                      = ".yun";
const String AI_SESSIONS_FILE                     = "ai-sessions.json";
const String AI_SESSIONS_TMP                      = "ai-sessions.tmp";
const usz AI_SESSIONS_MAX_FILE_BYTES              = 2 * 1024 * 1024;
const usz AI_PERSIST_TITLE_BYTES                  = 256;
const usz AI_PERSIST_ID_BYTES                     = 256;
const usz AI_PERSIST_STATUS_BYTES                 = 512;
const usz AI_PERSIST_ERROR_BYTES                  = 4096;
const usz AI_PERSIST_PROMPT_BYTES                 = AI_PANEL_MAX_PROMPT_BYTES;
const usz AI_PERSIST_HISTORY_ENTRY_BYTES          = 4096;
const usz AI_PERSIST_HISTORY_TOTAL_BYTES          = 32 * 1024;
const usz AI_PERSIST_CHIP_LABEL_BYTES             = 256;
const usz AI_PERSIST_CHIP_PATH_BYTES              = 512;
const usz AI_PERSIST_CONFIG_TOTAL_BYTES           = 32 * 1024;
const int AI_PERSIST_MAX_CONFIG_VALUES_PER_OPTION = 32;
const usz AI_PERSIST_PROPOSAL_TITLE_BYTES         = 256;
const usz AI_PERSIST_PROPOSAL_PATH_BYTES          = 512;
const int AI_PERSIST_MAX_PROPOSAL_PATHS           = 32;

struct AiPersistedUsage
{
	ulong input_tokens;
	ulong output_tokens;
	ulong total_tokens;
	ulong context_used;
	ulong context_size;
	double cost_amount;
	String cost_currency;
}

struct AiPersistedEntry
{
	AiPanelEntryKind kind;
	bool expanded;
	String text;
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
}

struct AiPersistedChip
{
	String label;
	AiContextKind kind;
	String path;
	uint start_line;
	uint end_line;
}

struct AiPersistedConfigValue
{
	String value;
	String name;
	String description;
}

struct AiPersistedConfigOption
{
	String id;
	String name;
	String description;
	String category;
	String type;
	String current_value;
	AiPersistedConfigValue[] values;
}

struct AiPersistedProposal
{
	String title;
	AiProposalStatus status;
	String[] paths;
}

struct AiPersistedSession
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
	bool active;
	String last_prompt;
	bool quick_expect_edit;
	int quick_action_id;
	String quick_title;
	String status;
	String error;
	bool has_usage;
	AiPersistedUsage usage;
	bool has_duration;
	double elapsed_ms;
	String[] history;
	AiPersistedChip[] chips;
	AiPersistedEntry[] entries;
	AiPersistedConfigOption[] config_options;
	AiPersistedProposal[] proposals;
}

struct AiPersistedState
{
	String version;
	int selected_session;
	double transcript_scroll;
	bool transcript_pinned;
	AiPersistedSession[] sessions;
}
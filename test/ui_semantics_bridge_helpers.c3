module yun::test_semantics_bridge;

import yun::accessibility;
import yun::ui;

struct RecordingAdapterState
{
	bool fail_connect;
	bool fail_update;
	bool connected;
	bool disconnected;
	int updates;
	int update_attempts;
	int announces;
	int focuses;
	int last_nodes;
	int last_actionable;
	ulong last_revision;
	ulong last_signature;
	char[256] last_message;
	int last_message_len;
	char[128] last_json;
	int last_json_len;
}

RecordingAdapterState g_recording;

fn bool recording_connect(void* ctx, AccessibilityCapabilities capabilities)
{
	RecordingAdapterState* state = (RecordingAdapterState*)ctx;
	(void)capabilities;
	if (state.fail_connect) return false;
	state.connected = true;
	return true;
}

fn void recording_disconnect(void* ctx)
{
	RecordingAdapterState* state = (RecordingAdapterState*)ctx;
	state.disconnected = true;
	state.connected = false;
}

fn bool recording_update(
	void* ctx,
	ulong revision,
	ulong signature,
	String tree_json,
	int node_count,
	int actionable_count
)
{
	RecordingAdapterState* state = (RecordingAdapterState*)ctx;
	state.update_attempts++;
	state.last_revision = revision;
	state.last_signature = signature;
	if (state.fail_update) return false;
	state.updates++;
	state.last_nodes = node_count;
	state.last_actionable = actionable_count;
	state.last_json_len = 0;
	int limit = (int)tree_json.len;
	if (limit > 127) limit = 127;
	for (int i = 0; i < limit; i++) state.last_json[i] = tree_json[(usz)i];
	state.last_json_len = limit;
	return true;
}

fn bool recording_announce(void* ctx, String message)
{
	RecordingAdapterState* state = (RecordingAdapterState*)ctx;
	state.announces++;
	state.last_message_len = 0;
	int limit = (int)message.len;
	if (limit > 255) limit = 255;
	for (int i = 0; i < limit; i++) state.last_message[i] = message[(usz)i];
	state.last_message_len = limit;
	return true;
}

fn bool recording_focus(void* ctx, ui::WidgetId id)
{
	RecordingAdapterState* state = (RecordingAdapterState*)ctx;
	(void)id;
	state.focuses++;
	return true;
}

fn void reset_recording(RecordingAdapterState* state)
{
	state.connected = false;
	state.disconnected = false;
	state.fail_update = false;
	state.updates = 0;
	state.update_attempts = 0;
	state.announces = 0;
	state.focuses = 0;
	state.last_nodes = 0;
	state.last_actionable = 0;
	state.last_revision = 0;
	state.last_signature = 0;
	state.last_message_len = 0;
	state.last_json_len = 0;
}

fn AccessibilityAdapter recording_adapter(RecordingAdapterState* state, String name = "recording")
{
	reset_recording(state);
	return {
		.ctx = state,
		.name = name,
		.platform = accessibility::accessibility_platform_current(),
		.connect = &recording_connect,
		.disconnect = &recording_disconnect,
		.update = &recording_update,
		.announce = &recording_announce,
		.focus = &recording_focus,
	};
}
module yun::ai;

import std::collections::list;
import std::collections::object;

struct AiProviderStreamState
{
	Allocator allocator;
	AiProviderKind kind;
	long request_id;
	long generation;
	bool done;
	bool saw_event;
	bool has_usage;
	bool usage_emitted;
	ulong input_tokens;
	ulong output_tokens;
	ulong total_tokens;
	double cost_amount;
	String cost_currency;
	String stop_reason;
}

fn void AiProviderStreamState.init(&self, Allocator allocator, AiProviderKind kind, long request_id, long generation)
{
	self.allocator = allocator;
	self.kind = kind;
	self.request_id = request_id;
	self.generation = generation;
	self.done = false;
	self.saw_event = false;
	self.has_usage = false;
	self.usage_emitted = false;
	self.input_tokens = 0;
	self.output_tokens = 0;
	self.total_tokens = 0;
	self.cost_amount = 0;
	self.cost_currency = "";
	self.stop_reason = "";
}

fn void AiProviderStreamState.destroy(&self)
{
	if (self.cost_currency.len > 0) self.cost_currency.free(self.allocator);
	if (self.stop_reason.len > 0) self.stop_reason.free(self.allocator);
	self.cost_currency = "";
	self.stop_reason = "";
}

fn void ai_stream_set_stop_reason(AiProviderStreamState* state, String reason)
{
	if (reason.len == 0) return;
	ai_str_set(&state.stop_reason, state.allocator, reason);
}

fn bool ai_stream_parse_cost(AiProviderStreamState* state, Object* obj)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object* cost = acp_obj_map(obj, "cost");
	double amount;
	bool found   = false;
	if (cost)
	{
		if (acp_obj_double(cost, "amount", &amount))
		{
			state.cost_amount = amount;
			state.has_usage = true;
			found = true;
		}
		String currency;
		if (acp_obj_string(cost, "currency", &currency))
		{
			ai_str_set(&state.cost_currency, state.allocator, currency);
			state.has_usage = true;
			found = true;
		}
		return found;
	}
	if (acp_obj_double(obj, "cost_amount", &amount))
	{
		state.cost_amount = amount;
		state.has_usage = true;
		found = true;
	}
	String currency;
	if (acp_obj_string(obj, "cost_currency", &currency))
	{
		ai_str_set(&state.cost_currency, state.allocator, currency);
		state.has_usage = true;
		found = true;
	}
	return found;
}

fn void ai_stream_emit_usage(AiProviderStreamState* state, List{AiEvent}* out)
{
	if (!state.has_usage) return;
	AiEvent event = ai_event_make(AiEventKind.USAGE);
	event.request_id = state.request_id;
	event.generation = state.generation;
	event.has_usage = true;
	event.usage.input_tokens = state.input_tokens;
	event.usage.output_tokens = state.output_tokens;
	ulong total = state.total_tokens;
	if (total == 0 && (state.input_tokens > 0 || state.output_tokens > 0))
	{
		total = state.input_tokens + state.output_tokens;
	}
	event.usage.total_tokens = total;
	event.usage.cost_amount = state.cost_amount;
	if (state.cost_currency.len > 0)
	{
		event.usage.cost_currency = state.cost_currency.copy(state.allocator);
	}
	out.push(event);
	state.usage_emitted = true;
}

fn void ai_stream_emit_done(AiProviderStreamState* state, String default_reason, List{AiEvent}* out)
{
	if (state.done) return;
	if (state.has_usage && !state.usage_emitted) ai_stream_emit_usage(state, out);
	AiEvent event = ai_event_make(AiEventKind.PROMPT_DONE);
	event.request_id = state.request_id;
	event.generation = state.generation;
	String reason = state.stop_reason.len > 0 ? state.stop_reason : default_reason;
	event.stop_reason = reason.len > 0 ? reason.copy(state.allocator) : "";
	out.push(event);
	state.done = true;
}

fn void ai_stream_push_text(AiProviderStreamState* state, List{AiEvent}* out, AiEventKind kind, String text)
{
	if (text.len == 0) return;
	AiEvent event = ai_event_make(kind);
	event.request_id = state.request_id;
	event.generation = state.generation;
	event.text = text.copy(state.allocator);
	out.push(event);
}

fn void ai_stream_push_error_event(AiProviderStreamState* state, List{AiEvent}* out, AiError* error)
{
	AiEvent event = ai_event_make(AiEventKind.ERROR);
	event.request_id = state.request_id;
	event.generation = state.generation;
	event.error = *error;
	*error = { };
	out.push(event);
	state.done = true;
}

fn void ai_stream_push_error(
	AiProviderStreamState* state,
	List{AiEvent}* out,
	AiErrorKind kind,
	int rpc_code,
	bool retryable,
	String message
)
{
	AiError error = { };
	error.set(state.allocator, kind, rpc_code, retryable, message);
	ai_stream_push_error_event(state, out, &error);
}
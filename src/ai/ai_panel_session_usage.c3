module yun::ai;

import std::core::dstring;

fn void ai_panel_session_set_usage(AiPanelSession* session, Allocator allocator, AiUsage* usage)
{
	if (!usage
		|| usage.context_size == 0 && usage.context_used == 0 && usage.input_tokens == 0 && usage.output_tokens == 0
			&& usage.total_tokens == 0
			&& usage.cost_amount == 0.0
			&& usage.cost_currency.len == 0)
	{
		return;
	}
	session.has_usage = true;
	if (usage.input_tokens > 0) session.usage.input_tokens = usage.input_tokens;
	if (usage.output_tokens > 0) session.usage.output_tokens = usage.output_tokens;
	if (usage.total_tokens > 0)
	{
		session.usage.total_tokens = usage.total_tokens;
	}
	else if (session.usage.input_tokens > 0 || session.usage.output_tokens > 0)
	{
		session.usage.total_tokens = session.usage.input_tokens + session.usage.output_tokens;
	}
	if (usage.context_size > 0 || usage.context_used > 0)
	{
		session.usage.context_used = usage.context_used;
		session.usage.context_size = usage.context_size;
	}
	if (usage.cost_amount != 0.0 || usage.cost_currency.len > 0)
	{
		session.usage.cost_amount = usage.cost_amount;
		String currency = ai_panel_bounded_safe_copy(allocator, usage.cost_currency, 32);
		ai_str_set(&session.usage.cost_currency, allocator, currency);
		currency.free(allocator);
	}
}

fn bool ai_panel_session_has_usage(AiPanelSession* session)
{
	if (!session || !session.has_usage) return false;
	return session.usage.input_tokens > 0 || session.usage.output_tokens > 0 || session.usage.context_size > 0
		|| session.usage.cost_currency.len > 0
		|| session.usage.cost_amount != 0.0
		|| session.has_duration;
}

fn String ai_panel_session_usage_text(Allocator allocator, AiPanelSession* session)
{
	if (!session || !session.has_usage) return "";
	DString out;
	out.init(allocator, 96);
	bool has_part = false;
	if (session.usage.input_tokens > 0 || session.usage.output_tokens > 0)
	{
		(void)out.appendf("tokens %d/%d", (long)session.usage.input_tokens, (long)session.usage.output_tokens);
		has_part = true;
	}
	if (session.usage.context_size > 0)
	{
		if (has_part) out.append_string(" | ");
		(void)out.appendf("context %d/%d", (long)session.usage.context_used, (long)session.usage.context_size);
		has_part = true;
	}
	if (session.usage.cost_currency.len > 0 || session.usage.cost_amount != 0.0)
	{
		if (has_part) out.append_string(" | ");
		if (session.usage.cost_currency.len > 0)
		{
			(void)out.appendf("cost %.4f %s", (double)session.usage.cost_amount, session.usage.cost_currency);
		}
		else
		{
			(void)out.appendf("cost %.4f", (double)session.usage.cost_amount);
		}
		has_part = true;
	}
	if (session.has_duration)
	{
		if (has_part) out.append_string(" | ");
		(void)out.appendf("%.1fs", (double)(session.elapsed_ms / 1000.0));
		has_part = true;
	}
	if (!has_part)
	{
		out.free();
		return "";
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}
module yun::ai;

import std::collections::list;
import std::core::dstring;
import std::io::path;
import std::os::env;

struct AiRegistry
{
	Allocator allocator;
	List{AiProviderInfo} providers;
	List{AiModelInfo} models;
	List{AiAgentProfile} agents;
}

fn void AiRegistry.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.providers.init(allocator);
	self.models.init(allocator);
	self.agents.init(allocator);
}

fn void ai_provider_info_destroy(AiProviderInfo* info, Allocator allocator)
{
	ai_str_clear(&info.id, allocator);
	ai_str_clear(&info.display_name, allocator);
	ai_str_clear(&info.default_endpoint, allocator);
	ai_str_clear(&info.secret_env, allocator);
	ai_str_clear(&info.default_model, allocator);
}

fn void ai_model_info_destroy(AiModelInfo* info, Allocator allocator)
{
	ai_str_clear(&info.provider_id, allocator);
	ai_str_clear(&info.id, allocator);
	ai_str_clear(&info.display_name, allocator);
}

fn void ai_agent_profile_destroy(AiAgentProfile* info, Allocator allocator)
{
	ai_str_clear(&info.id, allocator);
	ai_str_clear(&info.display_name, allocator);
	ai_str_clear(&info.command, allocator);
}

fn void AiRegistry.destroy(&self)
{
	for (sz i = 0; i < self.providers.len(); i++)
	{
		ai_provider_info_destroy(&self.providers[i], self.allocator);
	}
	self.providers.free();
	for (sz i = 0; i < self.models.len(); i++)
	{
		ai_model_info_destroy(&self.models[i], self.allocator);
	}
	self.models.free();
	for (sz i = 0; i < self.agents.len(); i++)
	{
		ai_agent_profile_destroy(&self.agents[i], self.allocator);
	}
	self.agents.free();
}

fn void AiRegistry.add_provider(
	&self,
	String id,
	String display_name,
	AiProviderKind kind,
	AiCapabilities capabilities,
	String default_endpoint,
	String secret_env,
	String default_model,
	bool requires_secret
)
{
	AiProviderInfo info = {
		.id = ai_str_copy(self.allocator, id),
		.display_name = ai_str_copy(self.allocator, display_name),
		.kind = kind,
		.capabilities = capabilities,
		.default_endpoint = ai_str_copy(self.allocator, default_endpoint),
		.secret_env = ai_str_copy(self.allocator, secret_env),
		.default_model = ai_str_copy(self.allocator, default_model),
		.requires_secret = requires_secret,
	};
	self.providers.push(info);
}

fn void AiRegistry.add_model(
	&self,
	String provider_id,
	String id,
	String display_name,
	AiCapabilities capabilities,
	uint context_window,
	uint max_output_tokens
)
{
	AiModelInfo info = {
		.provider_id = ai_str_copy(self.allocator, provider_id),
		.id = ai_str_copy(self.allocator, id),
		.display_name = ai_str_copy(self.allocator, display_name),
		.capabilities = capabilities,
		.context_window = context_window,
		.max_output_tokens = max_output_tokens,
	};
	self.models.push(info);
}

fn void AiRegistry.add_agent(
	&self,
	String id,
	String display_name,
	String command,
	AiCapabilities capabilities,
	bool configurable_command
)
{
	AiAgentProfile info = {
		.id = ai_str_copy(self.allocator, id),
		.display_name = ai_str_copy(self.allocator, display_name),
		.command = ai_str_copy(self.allocator, command),
		.capabilities = capabilities,
		.configurable_command = configurable_command,
	};
	self.agents.push(info);
}

fn void AiRegistry.register_defaults(&self)
{
	AiCapabilities full = ai_capabilities_full();
	self.add_provider(
		"anthropic",
		"Anthropic",
		AiProviderKind.ANTHROPIC,
		full,
		"https://api.anthropic.com",
		"ANTHROPIC_API_KEY",
		"",
		true
	);
	self.add_provider(
		"openai",
		"OpenAI",
		AiProviderKind.OPENAI,
		full,
		"https://api.openai.com/v1",
		"OPENAI_API_KEY",
		"",
		true
	);
	self.add_provider(
		"gemini",
		"Google Gemini",
		AiProviderKind.GEMINI,
		full,
		"https://generativelanguage.googleapis.com",
		"GEMINI_API_KEY",
		"",
		true
	);
	self.add_provider(
		"openai-compatible",
		"OpenAI-compatible (Ollama/LM Studio/vLLM)",
		AiProviderKind.OPENAI_COMPATIBLE,
		full,
		"http://127.0.0.1:11434/v1",
		"OPENAI_COMPATIBLE_API_KEY",
		"",
		false
	);

	AiCapabilities agent = ai_capabilities_agent();
	self.add_agent("opencode", "OpenCode", "opencode acp", agent, true);
	self.add_agent("copilot", "GitHub Copilot CLI", "copilot --acp --stdio", agent, true);
	self.add_agent("claude", "Claude Code (ACP adapter)", "claude-agent-acp", agent, true);
	self.add_agent("codex", "Codex CLI (ACP adapter)", "codex-acp", agent, true);
	self.add_agent("gemini", "Gemini CLI", "gemini --acp", agent, true);
	self.add_agent("custom", "Custom ACP agent", "", agent, true);
}

fn AiProviderInfo* AiRegistry.find_provider(&self, String id)
{
	for (sz i = 0; i < self.providers.len(); i++)
	{
		if (self.providers[i].id.compare_to(id) == 0) return &self.providers[i];
	}
	return null;
}

fn AiModelInfo* AiRegistry.find_model(&self, String provider_id, String model_id)
{
	for (sz i = 0; i < self.models.len(); i++)
	{
		if (self.models[i].provider_id.compare_to(provider_id) == 0 && self.models[i].id.compare_to(model_id) == 0)
		{
			return &self.models[i];
		}
	}
	return null;
}

fn AiAgentProfile* AiRegistry.find_agent(&self, String id)
{
	for (sz i = 0; i < self.agents.len(); i++)
	{
		if (self.agents[i].id.compare_to(id) == 0) return &self.agents[i];
	}
	return null;
}

fn bool AiRegistry.resolve_agent_command(&self, String id, String override, Allocator allocator, String* out)
{
	if (override.len > 0)
	{
		ai_str_set(out, allocator, override);
		return true;
	}
	AiAgentProfile* profile = self.find_agent(id);
	if (!profile || profile.command.len == 0) return false;
	ai_str_set(out, allocator, profile.command);
	return true;
}

fn bool AiRegistry.agent_available(&self, String id)
{
	AiAgentProfile* profile = self.find_agent(id);
	if (!profile || profile.command.len == 0) return false;
	return ai_command_available(profile.command);
}

fn void ai_split_command(Allocator allocator, String command, List{String}* out)
{
	DString current;
	current.init(allocator, command.len);
	bool has_current = false;

	usz i = 0;
	while (i < command.len)
	{
		char c = command[i];
		if (c == ' ' || c == '\t' || c == '\n' || c == '\r')
		{
			if (has_current)
			{
				out.push(current.str_view().copy(allocator));
				current.clear();
				has_current = false;
			}
			i++;
			continue;
		}
		if (c == '"' || c == '\'')
		{
			char quote = c;
			has_current = true;
			i++;
			while (i < command.len && command[i] != quote)
			{
				char ch = command[i];
				if (ch == '\\' && quote == '"' && i + 1 < command.len)
				{
					i++;
					ch = command[i];
				}
				current.append_char(ch);
				i++;
			}
			if (i < command.len) i++;
			continue;
		}
		has_current = true;
		current.append_char(c);
		i++;
	}

	if (has_current)
	{
		out.push(current.str_view().copy(allocator));
	}
	current.free();
}

fn bool ai_try_executable_path(Allocator allocator, String candidate, String* out_path)
{
	if (candidate.len == 0) return false;
	if (path::is_file((Path)candidate))
	{
		ai_str_set(out_path, allocator, candidate);
		return true;
	}
	$if env::WIN32:
		const String[] EXTS = { ".exe", ".cmd", ".bat", ".com" };
		bool found          = false;
		@pool()
		{
			foreach (String ext : EXTS)
			{
				String full = string::format(tmem, "%s%s", candidate, ext);
				if (path::is_file((Path)full))
				{
					ai_str_set(out_path, allocator, full);
					found = true;
					break;
				}
			}
		};
		if (found) return true;
	$endif
	return false;
}

fn bool ai_find_executable_in_path(Allocator allocator, String executable, String search_path, String* out_path)
{
	if (executable.len == 0) return false;
	bool has_separator = false;
	for (usz i = 0; i < executable.len; i++)
	{
		char c = executable[i];
		if (c == '/' || c == '\\' || (c == ':' && i == 1))
		{
			has_separator = true;
			break;
		}
	}
	if (has_separator)
	{
		return ai_try_executable_path(allocator, executable, out_path);
	}

	char path_sep = ':';
	char join_sep = '/';
	$if env::WIN32:
		path_sep = ';';
		join_sep = '\\';
	$endif

	bool found = false;
	@pool()
	{
		usz start = 0;
		while (start <= search_path.len)
		{
			usz end = start;
			while (end < search_path.len && search_path[end] != path_sep)
			{
				end++;
			}
			if (end > start)
			{
				String dir       = search_path[start:end - start];
				String candidate = string::format(tmem, "%s%c%s", dir, join_sep, executable);
				if (ai_try_executable_path(allocator, candidate, out_path))
				{
					found = true;
					break;
				}
			}
			if (end >= search_path.len) break;
			start = end + 1;
		}
	};
	return found;
}

fn bool ai_find_executable(Allocator allocator, String executable, String* out_path)
{
	bool found = false;
	@pool()
	{
		String? path_value = env::get_var(tmem, "PATH");
		if (try path_var = path_value)
		{
			found = ai_find_executable_in_path(allocator, executable, path_var, out_path);
		}
	};
	return found;
}

fn bool ai_command_available(String command)
{
	bool found = false;
	@pool()
	{
		List{String} argv;
		ai_split_command(tmem, command, &argv);
		if (argv.len() > 0)
		{
			String found_path = "";
			found = ai_find_executable(tmem, argv[0], &found_path);
			if (found_path.len > 0) found_path.free(tmem);
		}
	};
	return found;
}

fn bool ai_command_first_token(Allocator allocator, String command, String* out)
{
	bool ok = false;
	@pool()
	{
		List{String} argv;
		ai_split_command(tmem, command, &argv);
		if (argv.len() > 0)
		{
			ai_str_set(out, allocator, argv[0]);
			ok = true;
		}
	};
	return ok;
}
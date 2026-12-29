module yun::ai;

import std::collections::object;
import std::core::dstring;
import yun::version;

struct AcpAgentCapabilities
{
	int protocol_version;
	String agent_name;
	String agent_title;
	String agent_version;
	bool load_session;
	bool prompt_image;
	bool prompt_audio;
	bool prompt_embedded_context;
	bool mcp_http;
	bool mcp_sse;
	bool session_resume;
	bool session_close;
	bool session_list;
	bool session_delete;
	bool has_auth_methods;
	sz auth_method_count;
}

fn void AcpAgentCapabilities.init(&self)
{
	*self = { };
}

fn void AcpAgentCapabilities.destroy(&self, Allocator allocator)
{
	ai_str_clear(&self.agent_name, allocator);
	ai_str_clear(&self.agent_title, allocator);
	ai_str_clear(&self.agent_version, allocator);
}

fn Object* acp_initialize_params(Allocator allocator)
{
	Object* root = object::new_obj(allocator);
	root.set("protocolVersion", (long)ACP_PROTOCOL_VERSION);
	Object* caps = root.get_or_create_obj("clientCapabilities");
	Object* fs   = caps.get_or_create_obj("fs");
	fs.set("readTextFile", false);
	fs.set("writeTextFile", false);
	caps.set("terminal", false);
	Object* info = root.get_or_create_obj("clientInfo");
	info.set("name", "Yun");
	info.set("title", "Yun");
	info.set("version", version::APP_VERSION);
	return root;
}

fn bool acp_parse_initialize_result(Allocator allocator, Object* result, AcpAgentCapabilities* caps)
{
	if (!result || !result.is_map() || result.is_null()) return false;
	long protocol_version = 0;
	if (!acp_obj_long(result, "protocolVersion", &protocol_version)) return false;
	if (protocol_version < 0 || protocol_version > (long)int::max) return false;
	caps.protocol_version = (int)protocol_version;

	Object* agent_caps = acp_obj_map(result, "agentCapabilities");
	if (agent_caps)
	{
		bool flag = false;
		if (acp_obj_bool(agent_caps, "loadSession", &flag)) caps.load_session = flag;
		Object* prompt_caps = acp_obj_map(agent_caps, "promptCapabilities");
		if (prompt_caps)
		{
			if (acp_obj_bool(prompt_caps, "image", &flag)) caps.prompt_image = flag;
			if (acp_obj_bool(prompt_caps, "audio", &flag)) caps.prompt_audio = flag;
			if (acp_obj_bool(prompt_caps, "embeddedContext", &flag)) caps.prompt_embedded_context = flag;
		}
		Object* mcp_caps = acp_obj_map(agent_caps, "mcpCapabilities");
		if (mcp_caps)
		{
			if (acp_obj_bool(mcp_caps, "http", &flag)) caps.mcp_http = flag;
			if (acp_obj_bool(mcp_caps, "sse", &flag)) caps.mcp_sse = flag;
		}
		Object* session_caps = acp_obj_map(agent_caps, "sessionCapabilities");
		if (session_caps)
		{
			caps.session_resume = acp_obj_capability(session_caps, "resume");
			caps.session_close = acp_obj_capability(session_caps, "close");
			caps.session_list = acp_obj_capability(session_caps, "list");
			caps.session_delete = acp_obj_capability(session_caps, "delete");
		}
	}

	Object* info = acp_obj_map(result, "agentInfo");
	if (info)
	{
		String value = "";
		if (acp_obj_string(info, "name", &value)) ai_str_set(&caps.agent_name, allocator, value);
		if (acp_obj_string(info, "title", &value)) ai_str_set(&caps.agent_title, allocator, value);
		if (acp_obj_string(info, "version", &value)) ai_str_set(&caps.agent_version, allocator, value);
	}

	Object* auth_methods = acp_obj_array(result, "authMethods");
	if (auth_methods)
	{
		caps.auth_method_count = auth_methods.get_len();
		caps.has_auth_methods = caps.auth_method_count > 0;
	}
	return true;
}

fn Object* acp_new_session_params(Allocator allocator, String cwd)
{
	Object* root = object::new_obj(allocator);
	root.set("cwd", cwd);
	root.set("mcpServers", object::new_array(allocator));
	return root;
}

fn Object* acp_load_session_params(Allocator allocator, String session_id, String cwd)
{
	Object* root = object::new_obj(allocator);
	root.set("sessionId", session_id);
	root.set("cwd", cwd);
	root.set("mcpServers", object::new_array(allocator));
	return root;
}

fn Object* acp_cancel_params(Allocator allocator, String session_id)
{
	Object* root = object::new_obj(allocator);
	root.set("sessionId", session_id);
	return root;
}

fn bool acp_uri_unreserved(char c)
{
	return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_'
		|| c == '.'
		|| c == '~';
}

fn void acp_append_percent(DString* out, char c)
{
	const char[] HEX_DIGITS = "0123456789ABCDEF";
	int b                   = ((int)c) & 0xFF;
	out.append_char('%');
	out.append_char(HEX_DIGITS[(b >> 4) & 0xF]);
	out.append_char(HEX_DIGITS[b & 0xF]);
}

fn String acp_file_uri(Allocator allocator, String abs_path)
{
	DString out;
	out.init(allocator, (sz)abs_path.len + 8);
	out.append_string("file://");
	for (usz i = 0; i < abs_path.len; i++)
	{
		char c = abs_path[i];
		if (acp_uri_unreserved(c) || c == '/')
		{
			out.append_char(c);
		}
		else
		{
			acp_append_percent(&out, c);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String acp_path_basename(Allocator allocator, String path)
{
	sz slash = -1;
	for (sz i = (sz)path.len; i > 0; i--)
	{
		char c = path[(usz)(i - 1)];
		if (c == '/' || c == '\\')
		{
			slash = i - 1;
			break;
		}
	}
	if (slash < 0) return ai_str_copy(allocator, path);
	String base = path[(usz)slash + 1:path.len - (usz)slash - 1];
	return ai_str_copy(allocator, base);
}

fn void acp_push_resource_link(Allocator allocator, Object* prompt, String path)
{
	Object* block = object::new_obj(allocator);
	block.set("type", "resource_link");
	@pool()
	{
		String uri = acp_file_uri(tmem, path);
		block.set("uri", uri);
		String name = acp_path_basename(tmem, path);
		block.set("name", name);
	};
	prompt.push(block);
}

fn Object* acp_prompt_params(
	Allocator allocator,
	String session_id,
	String text,
	AiContextItem[] context,
	AcpAgentCapabilities* caps
)
{
	Object* root = object::new_obj(allocator);
	root.set("sessionId", session_id);
	Object* prompt = object::new_array(allocator);
	root.set("prompt", prompt);

	Object* text_block = object::new_obj(allocator);
	text_block.set("type", "text");
	text_block.set("text", text);
	prompt.push(text_block);

	bool embedded = caps != null && caps.prompt_embedded_context;
	for (usz i = 0; i < context.len; i++)
	{
		AiContextItem item = context[i];
		bool file_kind     = item.kind == AiContextKind.FILE || item.kind == AiContextKind.OPEN_FILE;
		if (item.path.len > 0 && file_kind)
		{
			if (item.content.len > 0 && embedded)
			{
				Object* block = object::new_obj(allocator);
				block.set("type", "resource");
				Object* resource = object::new_obj(allocator);
				@pool()
				{
					String uri = acp_file_uri(tmem, item.path);
					resource.set("uri", uri);
				};
				resource.set("text", item.content);
				block.set("resource", resource);
				prompt.push(block);
			}
			else
			{
				acp_push_resource_link(allocator, prompt, item.path);
			}
		}
		else if (item.content.len > 0)
		{
			Object* block = object::new_obj(allocator);
			block.set("type", "text");
			block.set("text", item.content);
			prompt.push(block);
		}
		else if (item.path.len > 0)
		{
			acp_push_resource_link(allocator, prompt, item.path);
		}
	}
	return root;
}

fn String? acp_result_session_id(Allocator allocator, Object* result)
{
	if (!result || !result.is_map() || result.is_null()) return ACP_MALFORMED~;
	String session_id = "";
	if (!acp_obj_string(result, "sessionId", &session_id) || session_id.len == 0) return ACP_MALFORMED~;
	return session_id.copy(allocator);
}

fn String? acp_result_stop_reason(Allocator allocator, Object* result)
{
	if (!result || !result.is_map() || result.is_null()) return ACP_MALFORMED~;
	String reason = "";
	if (!acp_obj_string(result, "stopReason", &reason) || reason.len == 0) return ACP_MALFORMED~;
	return reason.copy(allocator);
}

fn void acp_available_command_clear(AcpAvailableCommand* command, Allocator allocator)
{
	ai_str_clear(&command.name, allocator);
	ai_str_clear(&command.description, allocator);
	ai_str_clear(&command.input_hint, allocator);
}

fn void acp_available_commands_init(AcpAvailableCommands* self, Allocator allocator)
{
	*self = (AcpAvailableCommands) { };
	self.allocator = allocator;
	self.commands.init(allocator);
}

fn AcpAvailableCommands* acp_available_commands_new(Allocator allocator)
{
	AcpAvailableCommands* commands = alloc::new(allocator, AcpAvailableCommands);
	acp_available_commands_init(commands, allocator);
	return commands;
}

fn void acp_available_commands_clear(AcpAvailableCommands* self)
{
	if (!self) return;
	for (sz i = 0; i < self.commands.len(); i++)
	{
		AcpAvailableCommand* command = self.commands.get_ref(i);
		acp_available_command_clear(command, self.allocator);
	}
	self.commands.clear();
}

fn void acp_available_commands_destroy(AcpAvailableCommands* self)
{
	if (!self) return;
	acp_available_commands_clear(self);
	self.commands.free();
}

fn void acp_available_commands_free(AcpAvailableCommands* self)
{
	if (!self) return;
	Allocator allocator = self.allocator;
	acp_available_commands_destroy(self);
	alloc::free(allocator, self);
}

fn bool acp_command_name_valid(String name)
{
	if (name.len == 0 || name.len > ACP_AVAILABLE_COMMAND_NAME_BYTES) return false;
	for (usz i = 0; i < name.len; i++)
	{
		int c = ((int)name[i]) & 0xFF;
		if (c <= 0x20 || c == 0x7F) return false;
	}
	return true;
}

fn void acp_parse_available_command_list(AcpAvailableCommands* commands, Object* array)
{
	if (!commands || !array || !array.is_array() || array.is_null()) return;
	sz count = array.get_len();
	if (count > (sz)ACP_MAX_AVAILABLE_COMMANDS) count = (sz)ACP_MAX_AVAILABLE_COMMANDS;
	for (sz i = 0; i < count; i++)
	{
		Object* item = array.get_at(i);
		if (!item || !item.is_map() || item.is_null()) continue;
		String name = "";
		if (!acp_obj_string(item, "name", &name) || name.len == 0) continue;
		if (name[0] == '/') name = name[1:name.len - 1];
		if (!acp_command_name_valid(name)) continue;
		AcpAvailableCommand command = {
			.name = acp_bounded_copy(commands.allocator, name, ACP_AVAILABLE_COMMAND_NAME_BYTES)
		};
		String description = "";
		(void)acp_obj_string(item, "description", &description);
		command.description = acp_bounded_copy(commands.allocator, description, ACP_AVAILABLE_COMMAND_DESC_BYTES);
		String hint   = "";
		Object* input = acp_obj_map(item, "input");
		if (input)
		{
			(void)acp_obj_string(input, "hint", &hint);
		}
		else if (!acp_obj_string(item, "inputHint", &hint))
		{
			Object*? input_opt = item.get("input");
			if (try value = input_opt)
			{
				if (value.is_string()) hint = value.s;
			}
		}
		command.input_hint = acp_bounded_copy(commands.allocator, hint, ACP_AVAILABLE_COMMAND_HINT_BYTES);
		commands.commands.push(command);
	}
}

fn AcpAvailableCommand* acp_available_commands_add(
	AcpAvailableCommands* self,
	String name,
	String description,
	String input_hint
)
{
	if (!self || self.commands.len() >= (sz)ACP_MAX_AVAILABLE_COMMANDS || !acp_command_name_valid(name))
	{
		return null;
	}
	AcpAvailableCommand command = {
		.name = acp_bounded_copy(self.allocator, name, ACP_AVAILABLE_COMMAND_NAME_BYTES),
		.description = acp_bounded_copy(self.allocator, description, ACP_AVAILABLE_COMMAND_DESC_BYTES),
		.input_hint = acp_bounded_copy(self.allocator, input_hint, ACP_AVAILABLE_COMMAND_HINT_BYTES),
	};
	self.commands.push(command);
	return self.commands.get_ref(self.commands.len() - 1);
}

fn AcpAvailableCommands* acp_parse_available_commands_update(Allocator allocator, Object* update)
{
	if (!update || !update.is_map() || update.is_null()) return null;
	Object* array = acp_obj_array(update, "availableCommands");
	if (!array) return null;
	AcpAvailableCommands* commands = acp_available_commands_new(allocator);
	acp_parse_available_command_list(commands, array);
	return commands;
}

fn void acp_available_commands_copy(AcpAvailableCommands* dest, AcpAvailableCommands* source)
{
	if (!dest) return;
	acp_available_commands_clear(dest);
	if (!source) return;
	for (sz i = 0; i < source.commands.len(); i++)
	{
		AcpAvailableCommand src = source.commands.get(i);
		AcpAvailableCommand command = {
			.name = ai_str_copy(dest.allocator, src.name),
			.description = ai_str_copy(dest.allocator, src.description),
			.input_hint = ai_str_copy(dest.allocator, src.input_hint),
		};
		dest.commands.push(command);
	}
}

fn Object* acp_set_config_option_params(Allocator allocator, String session_id, String config_id, String value)
{
	Object* root = object::new_obj(allocator);
	root.set("sessionId", session_id);
	root.set("configId", config_id);
	root.set("value", value);
	return root;
}
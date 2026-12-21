module yun::ai;

import std::collections::list;
import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import std::encoding::json;
import yun::version;

faultdef ACP_MALFORMED;

struct AcpRpcId
{
	bool is_string;
	long number;
	String text;
}

fn AcpRpcId acp_rpc_id_number(long number)
{
	return { .is_string = false, .number = number, .text = "" };
}

fn void AcpRpcId.clear(&self, Allocator allocator)
{
	ai_str_clear(&self.text, allocator);
	self.is_string = false;
	self.number = 0;
}

fn bool acp_rpc_id_parse(Allocator allocator, Object* obj, AcpRpcId* out)
{
	if (!obj || obj.is_null()) return false;
	if (obj.is_int())
	{
		long? parsed = obj.to_value(long);
		if (try value = parsed)
		{
			out.is_string = false;
			out.number = value;
			out.text = "";
			return true;
		}
		return false;
	}
	if (obj.is_string())
	{
		if (obj.s.len == 0) return false;
		out.is_string = true;
		out.number = 0;
		out.text = ai_str_copy(allocator, obj.s);
		return true;
	}
	return false;
}

fn bool acp_rpc_id_equals(AcpRpcId a, AcpRpcId b)
{
	if (a.is_string != b.is_string) return false;
	if (a.is_string) return a.text.compare_to(b.text) == 0;
	return a.number == b.number;
}

fn Object* acp_rpc_id_to_object(Allocator allocator, AcpRpcId id)
{
	if (id.is_string) return object::new_string(allocator, id.text);
	return object::new_int(allocator, (int128)id.number);
}

fn String acp_jsonrpc_request(Allocator allocator, long id, String method, Object* params)
{
	Object* root = object::new_obj(allocator);
	root.set("jsonrpc", "2.0");
	root.set("id", id);
	root.set("method", method);
	if (params != null)
	{
		root.set("params", params);
	}
	else
	{
		root.set("params", object::new_obj(allocator));
	}
	String encoded = json::marshal(allocator, root, JsonIndent.NONE);
	if (allocator != tmem) root.free();
	return encoded;
}

fn String acp_jsonrpc_notification(Allocator allocator, String method, Object* params)
{
	Object* root = object::new_obj(allocator);
	root.set("jsonrpc", "2.0");
	root.set("method", method);
	if (params != null)
	{
		root.set("params", params);
	}
	else
	{
		root.set("params", object::new_obj(allocator));
	}
	String encoded = json::marshal(allocator, root, JsonIndent.NONE);
	if (allocator != tmem) root.free();
	return encoded;
}

fn String acp_jsonrpc_result(Allocator allocator, AcpRpcId id, Object* result)
{
	Object* root = object::new_obj(allocator);
	root.set("jsonrpc", "2.0");
	root.set("id", acp_rpc_id_to_object(allocator, id));
	if (result != null)
	{
		root.set("result", result);
	}
	else
	{
		root.set("result", object::new_obj(allocator));
	}
	String encoded = json::marshal(allocator, root, JsonIndent.NONE);
	if (allocator != tmem) root.free();
	return encoded;
}

fn String acp_jsonrpc_error(Allocator allocator, AcpRpcId id, int code, String message)
{
	Object* root = object::new_obj(allocator);
	root.set("jsonrpc", "2.0");
	root.set("id", acp_rpc_id_to_object(allocator, id));
	Object* error = object::new_obj(allocator);
	error.set("code", (long)code);
	error.set("message", message.len > 0 ? message : "Error");
	root.set("error", error);
	String encoded = json::marshal(allocator, root, JsonIndent.NONE);
	if (allocator != tmem) root.free();
	return encoded;
}

fn bool acp_obj_string(Object* obj, String key, String* out)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_string())
		{
			*out = value.s;
			return true;
		}
	}
	return false;
}

fn bool acp_obj_bool(Object* obj, String key, bool* out)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_bool())
		{
			*out = value.b;
			return true;
		}
	}
	return false;
}

fn bool acp_obj_long(Object* obj, String key, long* out)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_int())
		{
			long? parsed = value.to_value(long);
			if (try parsed_value = parsed)
			{
				*out = parsed_value;
				return true;
			}
		}
	}
	return false;
}

fn bool acp_obj_double(Object* obj, String key, double* out)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_float())
		{
			*out = value.f;
			return true;
		}
		if (value.is_int())
		{
			*out = (double)value.i;
			return true;
		}
	}
	return false;
}

fn Object* acp_obj_map(Object* obj, String key)
{
	if (!obj || !obj.is_map() || obj.is_null()) return null;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_map() && !value.is_null()) return value;
	}
	return null;
}

fn Object* acp_obj_array(Object* obj, String key)
{
	if (!obj || !obj.is_map() || obj.is_null()) return null;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_array() && !value.is_null()) return value;
	}
	return null;
}

fn bool acp_obj_capability(Object* obj, String key)
{
	if (!obj || !obj.is_map() || obj.is_null()) return false;
	Object*? opt = obj.get(key);
	if (try value = opt)
	{
		if (value.is_null()) return false;
		if (value.is_map()) return true;
		if (value.is_bool()) return value.b;
	}
	return false;
}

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

const int ACP_MAX_CONFIG_OPTIONS           = 32;
const int ACP_MAX_CONFIG_OPTION_VALUES     = 256;
const int ACP_MAX_AVAILABLE_COMMANDS       = 64;
const usz ACP_CONFIG_OPTION_ID_BYTES       = 128;
const usz ACP_CONFIG_OPTION_NAME_BYTES     = 256;
const usz ACP_CONFIG_OPTION_DESC_BYTES     = 1024;
const usz ACP_CONFIG_OPTION_CATEGORY_BYTES = 64;
const usz ACP_CONFIG_OPTION_TYPE_BYTES     = 64;
const usz ACP_CONFIG_OPTION_VALUE_BYTES    = 512;
const usz ACP_AVAILABLE_COMMAND_NAME_BYTES = 128;
const usz ACP_AVAILABLE_COMMAND_DESC_BYTES = 1024;
const usz ACP_AVAILABLE_COMMAND_HINT_BYTES = 512;

struct AcpConfigOptionValue
{
	String value;
	String name;
	String description;
}

struct AcpConfigOption
{
	String id;
	String name;
	String description;
	String category;
	String type;
	String current_value;
	List{AcpConfigOptionValue} values;
}

struct AcpConfigOptions
{
	Allocator allocator;
	List{AcpConfigOption} options;
}

struct AcpAvailableCommand
{
	String name;
	String description;
	String input_hint;
}

struct AcpAvailableCommands
{
	Allocator allocator;
	List{AcpAvailableCommand} commands;
}

fn bool acp_str_equals_ci(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (ai_redact_lower(a[i]) != ai_redact_lower(b[i])) return false;
	}
	return true;
}

fn bool acp_str_starts_with_ci(String text, String prefix)
{
	if (prefix.len > text.len) return false;
	for (usz i = 0; i < prefix.len; i++)
	{
		if (ai_redact_lower(text[i]) != ai_redact_lower(prefix[i])) return false;
	}
	return true;
}

fn String acp_bounded_copy(Allocator allocator, String text, usz max_bytes)
{
	if (text.len == 0 || max_bytes == 0) return "";
	if (text.len <= max_bytes) return text.copy(allocator);
	usz cut = ai_utf8_prefix_len_safe(text, max_bytes);
	return text[0:cut].copy(allocator);
}

fn void acp_config_option_value_clear(AcpConfigOptionValue* value, Allocator allocator)
{
	ai_str_clear(&value.value, allocator);
	ai_str_clear(&value.name, allocator);
	ai_str_clear(&value.description, allocator);
}

fn void acp_config_option_clear(AcpConfigOption* option, Allocator allocator)
{
	ai_str_clear(&option.id, allocator);
	ai_str_clear(&option.name, allocator);
	ai_str_clear(&option.description, allocator);
	ai_str_clear(&option.category, allocator);
	ai_str_clear(&option.type, allocator);
	ai_str_clear(&option.current_value, allocator);
	for (sz i = 0; i < option.values.len(); i++)
	{
		AcpConfigOptionValue* value = option.values.get_ref(i);
		acp_config_option_value_clear(value, allocator);
	}
	option.values.clear();
	option.values.free();
}

fn void acp_config_options_init(AcpConfigOptions* self, Allocator allocator)
{
	*self = (AcpConfigOptions) { };
	self.allocator = allocator;
	self.options.init(allocator);
}

fn AcpConfigOptions* acp_config_options_new(Allocator allocator)
{
	AcpConfigOptions* options = alloc::new(allocator, AcpConfigOptions);
	acp_config_options_init(options, allocator);
	return options;
}

fn void acp_config_options_clear(AcpConfigOptions* self)
{
	if (!self) return;
	for (sz i = 0; i < self.options.len(); i++)
	{
		AcpConfigOption* option = self.options.get_ref(i);
		acp_config_option_clear(option, self.allocator);
	}
	self.options.clear();
}

fn void acp_config_options_destroy(AcpConfigOptions* self)
{
	if (!self) return;
	acp_config_options_clear(self);
	self.options.free();
}

fn void acp_config_options_free(AcpConfigOptions* self)
{
	if (!self) return;
	Allocator allocator = self.allocator;
	acp_config_options_destroy(self);
	alloc::free(allocator, self);
}

fn AcpConfigOption* acp_config_options_add(
	AcpConfigOptions* self,
	String id,
	String name,
	String description,
	String category,
	String type,
	String current_value
)
{
	if (!self || id.len == 0 || self.options.len() >= (sz)ACP_MAX_CONFIG_OPTIONS) return null;
	AcpConfigOption option;
	option.id = acp_bounded_copy(self.allocator, id, ACP_CONFIG_OPTION_ID_BYTES);
	option.name = acp_bounded_copy(self.allocator, name, ACP_CONFIG_OPTION_NAME_BYTES);
	option.description = acp_bounded_copy(self.allocator, description, ACP_CONFIG_OPTION_DESC_BYTES);
	option.category = acp_bounded_copy(self.allocator, category, ACP_CONFIG_OPTION_CATEGORY_BYTES);
	option.type = acp_bounded_copy(self.allocator, type, ACP_CONFIG_OPTION_TYPE_BYTES);
	option.current_value = acp_bounded_copy(self.allocator, current_value, ACP_CONFIG_OPTION_VALUE_BYTES);
	option.values.init(self.allocator);
	self.options.push(option);
	return self.options.get_ref(self.options.len() - 1);
}

fn void acp_config_option_add_value(
	AcpConfigOption* option,
	Allocator allocator,
	String value,
	String name,
	String description
)
{
	if (!option || value.len == 0 || option.values.len() >= (sz)ACP_MAX_CONFIG_OPTION_VALUES) return;
	AcpConfigOptionValue item = {
		.value = acp_bounded_copy(allocator, value, ACP_CONFIG_OPTION_VALUE_BYTES),
		.name = acp_bounded_copy(allocator, name, ACP_CONFIG_OPTION_NAME_BYTES),
		.description = acp_bounded_copy(allocator, description, ACP_CONFIG_OPTION_DESC_BYTES),
	};
	option.values.push(item);
}

fn AcpConfigOption* acp_config_options_find(AcpConfigOptions* self, String id)
{
	if (!self || id.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (self.options.get_ref(i).id.compare_to(id) == 0) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_ci_id(AcpConfigOptions* self, String id)
{
	if (!self || id.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (acp_str_equals_ci(self.options.get_ref(i).id, id)) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_category(AcpConfigOptions* self, String category)
{
	if (!self || category.len == 0) return null;
	for (sz i = 0; i < self.options.len(); i++)
	{
		if (acp_str_equals_ci(self.options.get_ref(i).category, category)) return self.options.get_ref(i);
	}
	return null;
}

fn AcpConfigOption* acp_config_options_find_model(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "model");
	if (option) return option;
	return acp_config_options_find_category(self, "model");
}

fn AcpConfigOption* acp_config_options_find_variant(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "effort");
	if (option) return option;
	option = acp_config_options_find_ci_id(self, "thought_level");
	if (option) return option;
	option = acp_config_options_find_ci_id(self, "reasoning_effort");
	if (option) return option;
	option = acp_config_options_find_category(self, "effort");
	if (option) return option;
	option = acp_config_options_find_category(self, "thought_level");
	if (option) return option;
	return acp_config_options_find_category(self, "reasoning");
}

fn AcpConfigOption* acp_config_options_find_mode(AcpConfigOptions* self)
{
	if (!self) return null;
	AcpConfigOption* option = acp_config_options_find_ci_id(self, "mode");
	if (option) return option;
	return acp_config_options_find_category(self, "mode");
}

fn void acp_config_options_copy(AcpConfigOptions* dest, AcpConfigOptions* source)
{
	if (!dest) return;
	acp_config_options_clear(dest);
	if (!source) return;
	for (sz i = 0; i < source.options.len(); i++)
	{
		AcpConfigOption* src = source.options.get_ref(i);
		AcpConfigOption* out = acp_config_options_add(
			dest,
			src.id,
			src.name,
			src.description,
			src.category,
			src.type,
			src.current_value
		);
		if (!out) break;
		for (sz v = 0; v < src.values.len(); v++)
		{
			AcpConfigOptionValue item = src.values.get(v);
			acp_config_option_add_value(out, dest.allocator, item.value, item.name, item.description);
		}
	}
}

fn void acp_parse_config_option_list(AcpConfigOptions* options, Object* array)
{
	if (!options || !array || !array.is_array() || array.is_null()) return;
	sz count = array.get_len();
	if (count > (sz)ACP_MAX_CONFIG_OPTIONS) count = (sz)ACP_MAX_CONFIG_OPTIONS;
	for (sz i = 0; i < count; i++)
	{
		Object* item = array.get_at(i);
		if (!item || !item.is_map() || item.is_null()) continue;
		String id = "";
		if (!acp_obj_string(item, "id", &id) || id.len == 0) continue;
		if (acp_config_options_find(options, id) != null) continue;
		String name        = "";
		String description = "";
		String category    = "";
		String type        = "";
		String current     = "";
		(void)acp_obj_string(item, "name", &name);
		(void)acp_obj_string(item, "description", &description);
		(void)acp_obj_string(item, "category", &category);
		(void)acp_obj_string(item, "type", &type);
		(void)acp_obj_string(item, "currentValue", &current);
		AcpConfigOption* option = acp_config_options_add(options, id, name, description, category, type, current);
		if (!option) break;
		Object* values = acp_obj_array(item, "options");
		if (values)
		{
			sz value_count = values.get_len();
			if (value_count > (sz)ACP_MAX_CONFIG_OPTION_VALUES) value_count = (sz)ACP_MAX_CONFIG_OPTION_VALUES;
			for (sz v = 0; v < value_count; v++)
			{
				Object* value_obj = values.get_at(v);
				if (!value_obj || !value_obj.is_map() || value_obj.is_null()) continue;
				String value = "";
				if (!acp_obj_string(value_obj, "value", &value) || value.len == 0) continue;
				String value_name = "";
				String value_desc = "";
				(void)acp_obj_string(value_obj, "name", &value_name);
				(void)acp_obj_string(value_obj, "description", &value_desc);
				acp_config_option_add_value(option, options.allocator, value, value_name, value_desc);
			}
		}
		if (option.current_value.len == 0 && option.values.len() > 0)
		{
			ai_str_set(&option.current_value, options.allocator, option.values.get_ref(0).value);
		}
	}
}

fn void acp_parse_legacy_models(AcpConfigOptions* options, Object* result)
{
	if (!options || !result || !result.is_map() || result.is_null()) return;
	Object* models = acp_obj_map(result, "models");
	if (!models) return;
	if (acp_config_options_find(options, "model") != null) return;
	String current = "";
	(void)acp_obj_string(models, "currentModelId", &current);
	Object* available = acp_obj_array(models, "availableModels");
	if (!available && current.len == 0) return;
	AcpConfigOption* option = acp_config_options_add(options, "model", "Model", "", "model", "select", current);
	if (!option) return;
	if (available)
	{
		sz count = available.get_len();
		if (count > (sz)ACP_MAX_CONFIG_OPTION_VALUES) count = (sz)ACP_MAX_CONFIG_OPTION_VALUES;
		for (sz i = 0; i < count; i++)
		{
			Object* item = available.get_at(i);
			if (!item || !item.is_map() || item.is_null()) continue;
			String value = "";
			if (!acp_obj_string(item, "modelId", &value) || value.len == 0) continue;
			String name        = "";
			String description = "";
			(void)acp_obj_string(item, "name", &name);
			(void)acp_obj_string(item, "description", &description);
			acp_config_option_add_value(option, options.allocator, value, name, description);
		}
	}
	if (option.current_value.len == 0 && option.values.len() > 0)
	{
		ai_str_set(&option.current_value, options.allocator, option.values.get_ref(0).value);
	}
}

fn bool acp_result_has_config_options(Object* result)
{
	if (!result || !result.is_map() || result.is_null()) return false;
	if (acp_obj_array(result, "configOptions")) return true;
	if (acp_obj_map(result, "models")) return true;
	return false;
}

fn AcpConfigOptions* acp_parse_result_config_options(Allocator allocator, Object* result)
{
	if (!acp_result_has_config_options(result)) return null;
	AcpConfigOptions* options = acp_config_options_new(allocator);
	Object* array             = acp_obj_array(result, "configOptions");
	if (array) acp_parse_config_option_list(options, array);
	acp_parse_legacy_models(options, result);
	return options;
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
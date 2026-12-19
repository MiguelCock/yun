module yun::ai;

import std::collections::object;
import std::core::dstring;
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
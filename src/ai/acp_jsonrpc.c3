module yun::ai;

import std::collections::object;
import std::encoding::json;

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
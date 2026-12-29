module yun::lsp;

import std::collections::object;
import std::core::dstring;
import std::core::mem::alloc;
import std::encoding::json;
import std::io;

fn void LspClient.pump(&self)
{
	if (self.incoming)
	{
		while (true)
		{
			String? raw = self.incoming.try_pop();
			if (catch err = raw) break;
			self.handle_message(raw);
			raw.free(mem);
		}
	}
	if (self.errors)
	{
		while (true)
		{
			String? line = self.errors.try_pop();
			if (catch err = line) break;
			if (lsp_debug()) io::eprintfn("LSP[%s] %s", self.language, line);
			self.set_last_error(line);
			line.free(mem);
		}
	}
}

fn long? lsp_message_id(Object* id_obj)
{
	if (!id_obj.is_int()) return TYPE_MISMATCH~;
	if (id_obj.i > long::max || id_obj.i < long::min) return TYPE_MISMATCH~;
	return id_obj.to_value(long);
}

fn void LspClient.resolve_pending(&self, int id, Object* message)
{
	sz pending_index = -1;
	for (sz i = 0; i < self.pending.len(); i++)
	{
		if (self.pending[i].id != id) continue;
		if (self.pending[i].generation != self.generation)
		{
			io::eprintfn("LSP: %s ignoring response #%d from stale server generation", self.language, id);
			message.free();
			return;
		}
		pending_index = i;
		break;
	}
	if (pending_index < 0)
	{
		io::eprintfn("LSP: %s ignoring response for unknown request #%d", self.language, id);
		message.free();
		return;
	}
	String method = self.pending[pending_index].method;

	if (message.has_key("error"))
	{
		String msg       = "";
		int code         = 0;
		Object*? err_opt = message.get("error");
		if (try err = err_opt)
		{
			if (err.is_map())
			{
				Object*? code_opt = err.get("code");
				if (try code_obj = code_opt)
				{
					int? parsed = code_obj.to_value(int);
					if (try value = parsed) code = value;
				}
				Object*? m_opt = err.get("message");
				if (try m = m_opt)
				{
					if (m.is_string()) msg = m.s;
				}
			}
		}
		io::eprintfn("LSP: %s %s error (%d): %s", self.language, method, code, msg);
		@pool()
		{
			String detail = string::format(tmem, "%s error (%d): %s", method, code, msg);
			self.set_last_error(detail);
		};
		if (method.compare_to("initialize") == 0)
		{
			self.status = LspStatus.ERROR;
			self.init_failures++;
			self.restart_scheduled = false;
			self.handshake_done = false;
			message.free();
		}
		else
		{
			self.responses.push(
				{
					.id = id,
					.generation = self.generation,
					.method = method.copy(self.allocator),
					.message = message,
					.is_error = true,
				}
			);
		}
	}
	else if (method.compare_to("initialize") == 0)
	{
		Object*? result_opt = message.get("result");
		if (try result = result_opt)
		{
			lsp_parse_capabilities(self.allocator, result, &self.caps);
		}
		io::eprintfn(
			"LSP: %s ready (hover=%b definition=%b completion=%b)",
			self.language,
			self.caps.hover,
			self.caps.definition,
			self.caps.completion
		);
		self.handshake_done = true;
		message.free();
	}
	else
	{
		self.responses.push(
			{
				.id = id,
				.generation = self.generation,
				.method = method.copy(self.allocator),
				.message = message,
			}
		);
	}

	self.pending[pending_index].method.free(self.allocator);
	self.pending.remove_at(pending_index);
}

fn void LspClient.handle_server_request(&self, long id, String method, Object* message)
{
	@pool()
	{
		if (method.compare_to("workspace/configuration") == 0)
		{
			int count           = 0;
			Object*? params_opt = message.get("params");
			if (try params = params_opt)
			{
				if (params.is_map())
				{
					Object*? items_opt = params.get("items");
					if (try items = items_opt)
					{
						if (items.is_array()) count = (int)items.get_len();
					}
				}
			}
			DString out;
			out.init(tmem, (usz)count * 5 + 3);
			out.append_char('[');
			for (int i = 0; i < count; i++)
			{
				if (i > 0) out.append_char(',');
				out.append_string("{}");
			}
			out.append_char(']');
			self.send_response(id, out.str_view());
			out.free();
		}
		else if (method.compare_to("workspace/applyEdit") == 0)
		{
			self.send_response(id, "{\"applied\":false}");
		}
		else
		{
			self.send_response(id, "null");
		}
	};
	message.free();
}

fn void LspClient.handle_message(&self, String json)
{
	Object*? parsed = json::parse(self.allocator, json);
	if (catch err = parsed) return;
	Object* message = parsed;
	if (!message.is_map())
	{
		message.free();
		return;
	}

	if (lsp_debug())
	{
		Object*? method_opt = message.get("method");
		if (try method = method_opt)
		{
			if (method.is_string()) io::eprintfn("LSP[%s] <- %s", self.language, method.s);
		}
		else
		{
			Object*? id_opt = message.get("id");
			if (try id_obj = id_opt)
			{
				long? id = lsp_message_id(id_obj);
				if (try value = id)
				{
					io::eprintfn("LSP[%s] <- response #%d", self.language, value);
				}
			}
		}
	}

	Object*? method_opt = message.get("method");
	if (try method = method_opt)
	{
		if (!method.is_string())
		{
			message.free();
			return;
		}
		Object*? id_opt = message.get("id");
		if (try id_obj = id_opt)
		{
			long? id = lsp_message_id(id_obj);
			if (try value = id)
			{
				self.handle_server_request(value, method.s, message);
				return;
			}
		}
		self.notifications.push({ .method = method.s.copy(self.allocator), .message = message });
		return;
	}

	Object*? id_opt = message.get("id");
	if (try id_obj = id_opt)
	{
		long? id = lsp_message_id(id_obj);
		if (try value = id)
		{
			if (value < int::min || value > int::max)
			{
				io::eprintfn("LSP: %s ignoring response with out-of-range id", self.language);
			}
			else
			{
				self.resolve_pending((int)value, message);
				return;
			}
		}
		else
		{
			io::eprintfn("LSP: %s ignoring response with non-numeric id", self.language);
		}
	}
	message.free();
}
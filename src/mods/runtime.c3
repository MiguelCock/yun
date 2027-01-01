module yun::mods;

import libc;
import lua54::lua;
import raylib6::rl;
import std::core::mem;
import std::core::mem::alloc;
import std::io;
import yun::image;
import yun::render;

fn void* mod_alloc(void* ud, void* ptr, usz osize, usz nsize)
{
	ModRuntime* runtime = (ModRuntime*)ud;
	if (!runtime) return null;
	if (nsize == 0)
	{
		if (ptr) libc::free(ptr);
		runtime.used = runtime.used >= osize ? runtime.used - osize : 0;
		return null;
	}
	usz base = ptr ? osize : 0;
	usz held = runtime.used >= base ? runtime.used - base : 0;
	if (nsize > runtime.cap || held > runtime.cap - nsize)
	{
		runtime.alloc_failed = true;
		return null;
	}
	void* result = ptr ? libc::realloc(ptr, nsize) : libc::malloc(nsize);
	if (!result)
	{
		runtime.alloc_failed = true;
		return null;
	}
	runtime.used = held + nsize;
	return result;
}

fn void mod_hook(LuaState* l, LuaDebug* ar)
{
	(void)ar;
	void* ud;
	lua::getallocf(l, &ud);
	ModRuntime* runtime = (ModRuntime*)ud;
	if (!runtime) return;
	runtime.hook_ticks++;
	if (runtime.hook_ticks > runtime.hook_limit)
	{
		runtime.hook_ticks = runtime.hook_limit;
		(void)lua::l_error(l, "instruction budget exceeded");
	}
}

fn int mod_traceback(LuaState* l)
{
	ZString message = lua::tostring(l, 1);
	if (!message) message = (ZString)"(error)";
	lua::l_traceback(l, l, message, 1);
	return 1;
}

fn ZString metadata_string(LuaState* l, int index, usz* len)
{
	if (!lua::isstring(l, index)) return null;
	ZString text = lua::tolstring(l, index, len);
	if (!text || *len == 0 || *len > 256) return null;
	return text;
}

fn int mod_extract_metadata(LuaState* l)
{
	int result       = lua::absindex(l, 1);
	bool has_table   = lua::type(l, result) == lua::TTABLE;
	int version_slot = lua::gettop(l) + 1;
	lua::pushnil(l);
	int name_slot = lua::gettop(l) + 1;
	lua::pushnil(l);
	bool have_version = false;
	if (has_table)
	{
		lua::getfield(l, result, "version");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text && ((String)text[0:len]).compare_to("unknown") != 0)
		{
			lua::replace(l, version_slot);
			have_version = true;
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	if (!have_version)
	{
		lua::getglobal(l, "MOD_VERSION");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text)
		{
			lua::replace(l, version_slot);
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	if (has_table)
	{
		lua::getfield(l, result, "name");
		usz len;
		ZString text = metadata_string(l, -1, &len);
		if (text)
		{
			lua::replace(l, name_slot);
		}
		else
		{
			lua::pop(l, 1);
		}
	}
	lua::getglobal(l, "MOD_NAME");
	usz len;
	ZString text = metadata_string(l, -1, &len);
	if (text)
	{
		lua::replace(l, name_slot);
	}
	else
	{
		lua::pop(l, 1);
	}
	lua::remove(l, 1);
	return 2;
}

fn void apply_metadata_string(Mods* host, LuaState* l, int index, String* target)
{
	if (!lua::isstring(l, index)) return;
	usz len;
	ZString text = lua::tolstring(l, index, &len);
	if (!text || len == 0 || len > 256) return;
	if (target.len) target.free(host.allocator);
	*target = ((String)text[0:len]).copy(host.allocator);
}

fn ModRuntime* current_runtime(LuaState* l)
{
	void* ud;
	lua::getallocf(l, &ud);
	return (ModRuntime*)ud;
}

fn LuaMod* runtime_mod(ModRuntime* runtime)
{
	if (!runtime || !runtime.host) return null;
	if (runtime.mod_index < 0 || runtime.mod_index >= (int)runtime.host.mods.len()) return null;
	return runtime.host.mods[runtime.mod_index];
}

fn bool mod_render_allowed(ModRuntime* runtime)
{
	return runtime && runtime.host && runtime.host.allow_render;
}

fn bool mod_input_allowed(ModRuntime* runtime)
{
	return runtime && runtime.host && runtime.host.allow_input;
}

fn String lua_string(LuaState* l, int index, ZString what)
{
	usz len;
	ZString text = lua::tolstring(l, index, &len);
	if (!text)
	{
		(void)lua::l_error(l, what);
		return "";
	}
	return (String)text[0:len];
}

fn void open_restricted_libs(LuaState* l)
{
	lua::open_base(l);
	lua::pop(l, 1);
	lua::open_string(l);
	lua::setglobal(l, "string");
	lua::open_table(l);
	lua::setglobal(l, "table");
	lua::open_math(l);
	lua::setglobal(l, "math");
	lua::open_utf8(l);
	lua::setglobal(l, "utf8");
	lua::pushnil(l);
	lua::setglobal(l, "io");
	lua::pushnil(l);
	lua::setglobal(l, "os");
	lua::pushnil(l);
	lua::setglobal(l, "package");
	lua::pushnil(l);
	lua::setglobal(l, "debug");
	lua::pushnil(l);
	lua::setglobal(l, "require");
	lua::pushnil(l);
	lua::setglobal(l, "dofile");
	lua::pushnil(l);
	lua::setglobal(l, "loadfile");
	lua::pushnil(l);
	lua::setglobal(l, "load");
	lua::pushnil(l);
	lua::setglobal(l, "print");
	lua::pushnil(l);
	lua::setglobal(l, "warn");
}

fn void LuaMod.init(&self, Mods* owner, String name, String version_text, String path, ModSource source)
{
	self.name = name;
	self.version = version_text;
	self.path = path;
	self.dir = path_parent(path).copy(owner.allocator);
	self.source = source;
	self.handlers.init(owner.allocator);
	self.textures.init(owner.allocator);
	self.overlay = ModOverlay.ABOVE;
	self.runtime.cap = owner.memory_cap;
}

fn void LuaMod.destroy(&self, Mods* owner)
{
	if (self.state)
	{
		for (sz i = 0; i < self.textures.len(); i++)
		{
			if (self.textures[i].texture != 0) (void)render::render_texture_destroy(self.textures[i].texture);
			if (self.textures[i].pending_pixels.ptr != null)
			{
				alloc::free(owner.allocator, self.textures[i].pending_pixels.ptr);
			}
			if (self.textures[i].path.len) self.textures[i].path.free(owner.allocator);
		}
		lua::sethook(self.state, null, 0, 0);
		lua::close(self.state);
		self.state = null;
	}
	self.textures.clear();
	self.textures.free();
	self.handlers.clear();
	self.handlers.free();
	if (self.runtime.used != 0)
	{
		@pool()
		{
			io::printfn("mods: %s leaked %d bytes after close", self.name.zstr_tcopy(), (long)self.runtime.used);
		};
	}
	if (self.name.len) self.name.free(owner.allocator);
	if (self.version.len) self.version.free(owner.allocator);
	if (self.path.len) self.path.free(owner.allocator);
	if (self.dir.len) self.dir.free(owner.allocator);
	mem::free(self);
}

fn ModTexture* texture_for(LuaState* l, ModRuntime* runtime, LuaMod* mod, int path_index)
{
	String requested = lua_string(l, path_index, "asset path must be a string");
	if (!valid_asset_path(requested))
	{
		(void)lua::l_error(l, "asset path must stay inside the mod folder");
		return null;
	}
	Path? resolved = ((Path)mod.dir).append(runtime.host.allocator, requested);
	if (catch err = resolved)
	{
		(void)lua::l_error(l, "invalid asset path");
		return null;
	}
	String full = (String)resolved;
	for (sz i = 0; i < mod.textures.len(); i++)
	{
		if (mod.textures[i].path.compare_to(full) != 0) continue;
		full.free(runtime.host.allocator);
		if (mod.textures[i].failed || (mod.textures[i].texture == 0 && mod.textures[i].pending_pixels.ptr == null))
		{
			if (mod.textures[i].texture != 0)
			{
				(void)render::render_texture_destroy(mod.textures[i].texture);
			}
			if (mod.textures[i].pending_pixels.ptr != null)
			{
				alloc::free(runtime.host.allocator, mod.textures[i].pending_pixels.ptr);
			}
			if (mod.textures[i].path.len > 0) mod.textures[i].path.free(runtime.host.allocator);
			mod.textures.remove_at(i);
			(void)lua::l_error(l, "could not load asset");
			return null;
		}
		return &mod.textures[i];
	}
	if (mod.textures.len() >= (sz)MOD_MAX_TEXTURES)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "too many mod textures");
		return null;
	}
	if (!path::is_file((Path)full))
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "asset not found");
		return null;
	}
	image::DecodedImage? decoded = image::load_still(full);
	if (catch err = decoded)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	image::DecodedImage source = decoded;
	defer source.free();
	image::PreparedFrame? prepared = image::prepare_frame(source.image, 0);
	if (catch err2 = prepared)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	image::PreparedFrame frame = prepared;
	int width                  = frame.width;
	int height                 = frame.height;
	if (width <= 0 || height <= 0 || frame.row_stride < (usz)width * 4)
	{
		frame.free();
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "could not load asset");
		return null;
	}
	char[] pixels = alloc::alloc_array(runtime.host.allocator, char, (sz)((usz)width * (usz)height * 4));
	for (int row = 0; row < height; row++)
	{
		mem::copy(
			pixels.ptr + (usz)row * (usz)width * 4,
			frame.pixels + (usz)row * frame.row_stride,
			(sz)((usz)width * 4)
		);
	}
	frame.free();
	mod.textures.push(
		{
			.path = full,
			.texture = 0,
			.pending_pixels = pixels,
			.width = width,
			.height = height,
		}
	);
	return &mod.textures[mod.textures.len() - 1];
}

fn void Mods.prepare_draw(&self)
{
	if (!render::render_initialized() || render::render_frame_active()) return;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!mod) continue;
		for (sz i = 0; i < mod.textures.len(); i++)
		{
			ModTexture* entry = &mod.textures[i];
			if (entry.texture != 0) continue;
			if (entry.failed) continue;
			if (entry.pending_pixels.ptr == null || entry.width <= 0 || entry.height <= 0)
			{
				if (entry.pending_pixels.ptr != null)
				{
					alloc::free(self.allocator, entry.pending_pixels.ptr);
					entry.pending_pixels = { };
				}
				entry.failed = true;
				continue;
			}
			render::RenderError error;
			render::RenderTexture texture = render::render_texture_create(
				{
					.width = entry.width,
					.height = entry.height,
					.format = render::RenderPixelFormat.RGBA8,
					.filter_linear = true,
					.clamp_to_edge = false,
					.mip_levels = 1,
				},
				&error
			);
			bool uploaded = texture != 0;
			if (uploaded)
			{
				render::RenderTextureUpload upload = {
					.x = 0,
					.y = 0,
					.width = entry.width,
					.height = entry.height,
					.pixels = entry.pending_pixels.ptr,
					.row_stride = (usz)entry.width * 4,
				};
				if (self.test_fail_texture_upload)
				{
					self.test_fail_texture_upload = false;
					uploaded = false;
				}
				else
				{
					uploaded = render::render_texture_upload(texture, upload, &error);
				}
			}
			if (!uploaded)
			{
				if (texture != 0) (void)render::render_texture_destroy(texture);
				texture = 0;
			}
			alloc::free(self.allocator, entry.pending_pixels.ptr);
			entry.pending_pixels = { };
			entry.texture = texture;
			entry.failed = !uploaded;
		}
	}
}

fn bool Mods.mod_ready(&self, LuaMod* mod)
{
	return mod && !mod.disabled && mod.state;
}

fn void Mods.report_error(&self, LuaMod* mod, String what, String message)
{
	mod.error_count++;
	@pool()
	{
		io::printfn("mod %s: %s failed: %s", mod.name.zstr_tcopy(), what.zstr_tcopy(), message.zstr_tcopy());
	};
	if (mod.runtime.alloc_failed || message.starts_with(
		"not enough memory"
	) || message.starts_with("instruction budget exceeded"))
	{
		self.disable_mod(mod, "limit exceeded");
		return;
	}
	if (mod.error_count >= MOD_FAILURE_LIMIT) self.disable_mod(mod, "repeated errors");
}

fn void Mods.disable_mod(&self, LuaMod* mod, String reason)
{
	if (mod.disabled) return;
	mod.disabled = true;
	@pool()
	{
		io::printfn("mods: disabled %s (%s)", mod.name.zstr_tcopy(), reason.zstr_tcopy());
		if (self.host.notifier)
		{
			self.host.notifier.push(string::format(tmem, "Mod disabled: %s", mod.name));
		}
	};
}

fn void Mods.set_call_budget(&self, LuaMod* mod, int budget)
{
	int steps = budget / MOD_HOOK_STEP;
	if (steps < 1) steps = 1;
	mod.runtime.hook_ticks = 0;
	mod.runtime.hook_limit = steps;
}

fn bool Mods.invoke(&self, LuaMod* mod, int ref, int nargs, String what, int budget)
{
	if (!self.mod_ready(mod)) return false;
	self.set_call_budget(mod, budget);
	LuaState* l   = mod.state;
	int base      = lua::gettop(l);
	int args_from = base - nargs + 1;
	lua::pushcfunction(l, &mod_traceback);
	lua::rawgeti(l, lua::REGISTRYINDEX, ref);
	if (lua::type(l, -1) != lua::TFUNCTION)
	{
		lua::settop(l, base - nargs);
		return false;
	}
	lua::rotate(l, args_from, 2);
	int status = lua::pcall(l, nargs, 0, args_from);
	if (status != lua::OK)
	{
		usz len;
		ZString error  = lua::tolstring(l, -1, &len);
		String message = error ? (String)error[0:len] : (String)"unknown error";
		self.report_error(mod, what, message);
		lua::settop(l, base);
		return false;
	}
	lua::settop(l, base);
	return true;
}
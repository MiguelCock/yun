module yun::ai;

import libc;
import std::core::mem::alloc;
import std::encoding::json;
import std::io::file;
import std::io::path;

fn void ai_persist_drop_session(Allocator allocator, AiPersistedState* state, sz index)
{
	sz count                  = state.sessions.len;
	AiPersistedSession[] next = alloc::new_array(allocator, AiPersistedSession, count - 1);
	sz out                    = 0;
	for (sz i = 0; i < count; i++)
	{
		if (i == index) continue;
		next[out] = state.sessions[i];
		out++;
	}
	state.sessions = next;
	if (state.selected_session > (int)index) state.selected_session--;
}

fn void ai_persist_drop_entry(Allocator allocator, AiPersistedSession* session, sz index)
{
	sz count                = session.entries.len;
	AiPersistedEntry[] next = alloc::new_array(allocator, AiPersistedEntry, count - 1);
	sz out                  = 0;
	for (sz i = 0; i < count; i++)
	{
		if (i == index) continue;
		next[out] = session.entries[i];
		out++;
	}
	session.entries = next;
}

fn void ai_persist_drop_history(Allocator allocator, AiPersistedSession* session, sz index)
{
	sz count      = session.history.len;
	String[] next = alloc::new_array(allocator, String, count - 1);
	sz out        = 0;
	for (sz i = 0; i < count; i++)
	{
		if (i == index) continue;
		next[out] = session.history[i];
		out++;
	}
	session.history = next;
}

fn void ai_persist_drop_chip(Allocator allocator, AiPersistedSession* session, sz index)
{
	sz count               = session.chips.len;
	AiPersistedChip[] next = alloc::new_array(allocator, AiPersistedChip, count - 1);
	sz out                 = 0;
	for (sz i = 0; i < count; i++)
	{
		if (i == index) continue;
		next[out] = session.chips[i];
		out++;
	}
	session.chips = next;
}

fn void ai_persist_drop_config_option(Allocator allocator, AiPersistedSession* session, sz index)
{
	sz count                       = session.config_options.len;
	AiPersistedConfigOption[] next = alloc::new_array(allocator, AiPersistedConfigOption, count - 1);
	sz out                         = 0;
	for (sz i = 0; i < count; i++)
	{
		if (i == index) continue;
		next[out] = session.config_options[i];
		out++;
	}
	session.config_options = next;
}

fn bool ai_persist_prune_once(Allocator allocator, AiPersistedState* state)
{
	if (state.sessions.len > 1)
	{
		int selected = state.selected_session;
		if (selected < 0 || selected >= (int)state.sessions.len) selected = 0;
		for (sz i = 0; i < state.sessions.len; i++)
		{
			if ((int)i == selected) continue;
			ai_persist_drop_session(allocator, state, i);
			return true;
		}
	}
	for (sz i = 0; i < state.sessions.len; i++)
	{
		if (state.sessions[i].entries.len > 0)
		{
			ai_persist_drop_entry(allocator, &state.sessions[i], 0);
			return true;
		}
	}
	for (sz i = 0; i < state.sessions.len; i++)
	{
		if (state.sessions[i].history.len > 0)
		{
			ai_persist_drop_history(allocator, &state.sessions[i], 0);
			return true;
		}
	}
	for (sz i = 0; i < state.sessions.len; i++)
	{
		if (state.sessions[i].config_options.len > 0)
		{
			sz last = state.sessions[i].config_options.len - 1;
			ai_persist_drop_config_option(allocator, &state.sessions[i], last);
			return true;
		}
	}
	for (sz i = 0; i < state.sessions.len; i++)
	{
		if (state.sessions[i].chips.len > 0)
		{
			sz last = state.sessions[i].chips.len - 1;
			ai_persist_drop_chip(allocator, &state.sessions[i], last);
			return true;
		}
	}
	return false;
}

fn bool AiPanel.save_sessions(&self, String project_root)
{
	if (project_root.len == 0) return false;
	bool ok = false;
	@pool()
	{
		Path? dir = ((Path)project_root).append(tmem, AI_SESSIONS_DIR);
		if (catch err = dir) return false;
		Path? tmp_path = dir.append(tmem, AI_SESSIONS_TMP);
		if (catch err = tmp_path) return false;
		Path? target = dir.append(tmem, AI_SESSIONS_FILE);
		if (catch err = target) return false;
		AiPersistedState state = ai_panel_persist_build_state(self, tmem);
		if (state.sessions.len == 0)
		{
			(void)path::delete(target);
			self.persist_dirty = false;
			return true;
		}
		String json = "";
		while (true)
		{
			if (json.len > 0) json.free(mem);
			json = json::marshal(mem, state, JsonIndent.SPACE_2);
			if (json.len <= AI_SESSIONS_MAX_FILE_BYTES) break;
			if (!ai_persist_prune_once(tmem, &state))
			{
				json.free(mem);
				return false;
			}
		}
		if (catch err = path::mkdir(dir, recursive: true))
		{
			json.free(mem);
			return false;
		}
		if (catch err = file::save(tmp_path, json.ptr[0:json.len]))
		{
			json.free(mem);
			return false;
		}
		if (libc::rename((ZString)tmp_path.ptr, (ZString)target.ptr) != 0)
		{
			json.free(mem);
			return false;
		}
		json.free(mem);
		self.persist_dirty = false;
		ok = true;
	};
	return ok;
}

fn bool AiPanel.load_sessions(&self, String project_root)
{
	if (project_root.len == 0) return false;
	bool loaded = false;
	@pool()
	{
		Path? dir = ((Path)project_root).append(tmem, AI_SESSIONS_DIR);
		if (catch err = dir) return false;
		Path? file_path = dir.append(tmem, AI_SESSIONS_FILE);
		if (catch err = file_path) return false;
		if (!path::exists(file_path)) return false;
		long? size = path::file_size(file_path);
		if (catch err = size) return false;
		if (size < 0 || (ulong)size > (ulong)AI_SESSIONS_MAX_FILE_BYTES) return false;
		char[]? data = file::load(tmem, file_path);
		if (catch err = data) return false;
		String text = (String)data;
		if (text.len > AI_SESSIONS_MAX_FILE_BYTES) return false;
		AiPersistedState? parsed = json::unmarshal(tmem, text, AiPersistedState);
		if (catch err = parsed) return false;
		AiPersistedState state = parsed;
		if (state.version.compare_to(AI_SESSIONS_VERSION) != 0) return false;
		self.clear_all_sessions();
		ai_panel_persist_restore_state(self, &state);
		self.persist_dirty = false;
		loaded = true;
	};
	return loaded;
}
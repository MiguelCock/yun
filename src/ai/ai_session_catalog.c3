module yun::ai;

import libc;
import std::collections::list;
import std::core::mem::alloc;
import std::encoding::json;
import std::io::file;
import std::io::path;
import std::os::env;

const String AI_SESSION_CATALOG_VERSION     = "1";
const String AI_SESSION_CATALOG_DIR         = "yun";
const String AI_SESSION_CATALOG_FILE        = "ai-sessions-catalog.json";
const int AI_SESSION_CATALOG_MAX_ENTRIES    = 64;
const usz AI_SESSION_CATALOG_MAX_FILE_BYTES = 256 * 1024;
const usz AI_SESSION_CATALOG_ID_BYTES       = 256;
const usz AI_SESSION_CATALOG_AGENT_BYTES    = 256;
const usz AI_SESSION_CATALOG_ROOT_BYTES     = 1024;
const usz AI_SESSION_CATALOG_TITLE_BYTES    = 256;

struct AiSessionCatalogEntry
{
	String session_id;
	String agent_id;
	String project_root;
	String title;
	long updated_ms;
}

struct AiSessionCatalog
{
	Allocator allocator;
	List{AiSessionCatalogEntry} entries;
	bool loaded;
}

struct AiPersistedCatalogEntry
{
	String session_id;
	String agent_id;
	String project_root;
	String title;
	long updated_ms;
}

struct AiPersistedCatalog
{
	String version;
	AiPersistedCatalogEntry[] entries;
}

fn void ai_session_catalog_init(AiSessionCatalog* self, Allocator allocator)
{
	*self = { };
	self.allocator = allocator;
	self.entries.init(allocator);
	self.loaded = false;
}

fn void AiSessionCatalog.clear(&self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		AiSessionCatalogEntry* entry = self.entries.get_ref(i);
		ai_str_clear(&entry.session_id, self.allocator);
		ai_str_clear(&entry.agent_id, self.allocator);
		ai_str_clear(&entry.project_root, self.allocator);
		ai_str_clear(&entry.title, self.allocator);
	}
	self.entries.clear();
}

fn void AiSessionCatalog.destroy(&self)
{
	self.clear();
	self.entries.free();
}

fn String ai_session_catalog_normalize_root(Allocator allocator, String raw)
{
	String trimmed = raw.trim(" \t\r\n");
	if (trimmed.len == 0) return "";
	usz end = trimmed.len;
	while (end > 1 && (trimmed[end - 1] == '/' || trimmed[end - 1] == '\\')) end--;
	return ai_panel_bounded_safe_copy(allocator, trimmed[0:end], AI_SESSION_CATALOG_ROOT_BYTES);
}

fn bool ai_session_catalog_path_eq(String a, String b)
{
	usz alen = a.len;
	usz blen = b.len;
	while (alen > 1 && (a[alen - 1] == '/' || a[alen - 1] == '\\')) alen--;
	while (blen > 1 && (b[blen - 1] == '/' || b[blen - 1] == '\\')) blen--;
	if (alen != blen) return false;
	return a[0:alen].compare_to(b[0:blen]) == 0;
}

fn void ai_session_catalog_prune(AiSessionCatalog* self)
{
	while (self.entries.len() > (sz)AI_SESSION_CATALOG_MAX_ENTRIES)
	{
		AiSessionCatalogEntry* last = self.entries.get_ref(self.entries.len() - 1);
		ai_str_clear(&last.session_id, self.allocator);
		ai_str_clear(&last.agent_id, self.allocator);
		ai_str_clear(&last.project_root, self.allocator);
		ai_str_clear(&last.title, self.allocator);
		self.entries.remove_at(self.entries.len() - 1);
	}
}

fn void ai_session_catalog_sort(AiSessionCatalog* self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		for (sz j = i + 1; j < self.entries.len(); j++)
		{
			AiSessionCatalogEntry a = self.entries.get(i);
			AiSessionCatalogEntry b = self.entries.get(j);
			if (b.updated_ms > a.updated_ms)
			{
				self.entries.set(i, b);
				self.entries.set(j, a);
			}
		}
	}
}

fn bool ai_session_catalog_read_disk(AiSessionCatalog* self)
{
	bool ok = false;
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir) return false;
		Path? dir = config_dir.append(tmem, AI_SESSION_CATALOG_DIR);
		if (catch err = dir) return false;
		Path? file_path = dir.append(tmem, AI_SESSION_CATALOG_FILE);
		if (catch err = file_path) return false;
		if (!path::exists(file_path)) return false;
		long? size = path::file_size(file_path);
		if (catch err = size) return false;
		if (size < 0 || (ulong)size > (ulong)AI_SESSION_CATALOG_MAX_FILE_BYTES) return false;
		char[]? data = file::load(tmem, file_path);
		if (catch err = data) return false;
		String text = (String)data;
		if (text.len > AI_SESSION_CATALOG_MAX_FILE_BYTES) return false;
		AiPersistedCatalog? parsed = json::unmarshal(tmem, text, AiPersistedCatalog);
		if (catch err = parsed) return false;
		AiPersistedCatalog state = parsed;
		if (state.version.compare_to(AI_SESSION_CATALOG_VERSION) != 0) return false;
		usz limit = state.entries.len < (usz)AI_SESSION_CATALOG_MAX_ENTRIES
			? state.entries.len
			: (usz)AI_SESSION_CATALOG_MAX_ENTRIES;
		for (usz i = 0; i < limit; i++)
		{
			AiPersistedCatalogEntry source = state.entries[i];
			String session_id = ai_panel_bounded_safe_copy(
				self.allocator,
				source.session_id,
				AI_SESSION_CATALOG_ID_BYTES
			);
			if (session_id.len == 0) continue;
			String agent_id = ai_panel_bounded_safe_copy(
				self.allocator,
				source.agent_id,
				AI_SESSION_CATALOG_AGENT_BYTES
			);
			String root = ai_session_catalog_normalize_root(self.allocator, source.project_root);
			if (root.len == 0)
			{
				ai_str_clear(&session_id, self.allocator);
				ai_str_clear(&agent_id, self.allocator);
				continue;
			}
			String title = ai_panel_bounded_safe_copy(self.allocator, source.title, AI_SESSION_CATALOG_TITLE_BYTES);
			self.entries.push(
				{
					.session_id = session_id,
					.agent_id = agent_id,
					.project_root = root,
					.title = title,
					.updated_ms = source.updated_ms,
				}
			);
		}
		ai_session_catalog_sort(self);
		ai_session_catalog_prune(self);
		ok = true;
	};
	return ok;
}

fn void AiSessionCatalog.ensure_loaded(&self)
{
	if (self.loaded) return;
	self.loaded = true;
	(void)ai_session_catalog_read_disk(self);
}

fn bool AiSessionCatalog.save(&self)
{
	bool ok = false;
	@pool()
	{
		Path? config_dir = env::get_config_dir(tmem);
		if (catch err = config_dir) return false;
		Path? dir = config_dir.append(tmem, AI_SESSION_CATALOG_DIR);
		if (catch err = dir) return false;
		Path? file_path = dir.append(tmem, AI_SESSION_CATALOG_FILE);
		if (catch err = file_path) return false;
		if (catch err = path::mkdir(dir, recursive: true)) return false;
		AiPersistedCatalog state = { .version = AI_SESSION_CATALOG_VERSION };
		state.entries = alloc::new_array(tmem, AiPersistedCatalogEntry, self.entries.len());
		for (sz i = 0; i < self.entries.len(); i++)
		{
			AiSessionCatalogEntry entry = self.entries.get(i);
			state.entries[i] = {
				.session_id = entry.session_id,
				.agent_id = entry.agent_id,
				.project_root = entry.project_root,
				.title = entry.title,
				.updated_ms = entry.updated_ms,
			};
		}
		String json = "";
		while (true)
		{
			if (json.len > 0) json.free(mem);
			json = json::marshal(mem, state, JsonIndent.SPACE_2);
			if (json.len <= AI_SESSION_CATALOG_MAX_FILE_BYTES) break;
			if (self.entries.len() == 0)
			{
				json.free(mem);
				return false;
			}
			// The in-memory catalog is already capped; never write an oversized file.
			json.free(mem);
			return false;
		}
		if (catch err = file::save(file_path, json.ptr[0:json.len]))
		{
			json.free(mem);
			return false;
		}
		json.free(mem);
		ok = true;
	};
	return ok;
}

fn void AiSessionCatalog.upsert(
	&self,
	String session_id,
	String agent_id,
	String project_root,
	String title,
	long updated_ms
)
{
	self.ensure_loaded();
	String safe_id    = ai_panel_bounded_safe_copy(self.allocator, session_id, AI_SESSION_CATALOG_ID_BYTES);
	String safe_agent = ai_panel_bounded_safe_copy(self.allocator, agent_id, AI_SESSION_CATALOG_AGENT_BYTES);
	String safe_root  = ai_session_catalog_normalize_root(self.allocator, project_root);
	if (safe_id.len == 0 || safe_root.len == 0)
	{
		ai_str_clear(&safe_id, self.allocator);
		ai_str_clear(&safe_agent, self.allocator);
		ai_str_clear(&safe_root, self.allocator);
		return;
	}
	String safe_title = ai_panel_bounded_safe_copy(self.allocator, title, AI_SESSION_CATALOG_TITLE_BYTES);
	for (sz i = 0; i < self.entries.len(); i++)
	{
		AiSessionCatalogEntry* entry = self.entries.get_ref(i);
		if (entry.session_id.compare_to(safe_id) != 0) continue;
		if (!ai_session_catalog_path_eq(entry.project_root, safe_root)) continue;
		if (entry.agent_id.compare_to(safe_agent) != 0) continue;
		ai_str_clear(&entry.title, self.allocator);
		entry.title = safe_title;
		entry.updated_ms = updated_ms;
		ai_str_clear(&safe_id, self.allocator);
		ai_str_clear(&safe_agent, self.allocator);
		ai_str_clear(&safe_root, self.allocator);
		ai_session_catalog_sort(self);
		return;
	}
	self.entries.push(
		{
			.session_id = safe_id,
			.agent_id = safe_agent,
			.project_root = safe_root,
			.title = safe_title,
			.updated_ms = updated_ms,
		}
	);
	ai_session_catalog_sort(self);
	ai_session_catalog_prune(self);
}

fn void AiSessionCatalog.remove(&self, String session_id, String agent_id, String project_root)
{
	self.ensure_loaded();
	for (sz i = self.entries.len(); i > 0; i--)
	{
		sz index                     = i - 1;
		AiSessionCatalogEntry* entry = self.entries.get_ref(index);
		if (entry.session_id.compare_to(session_id) != 0) continue;
		if (!ai_session_catalog_path_eq(entry.project_root, project_root)) continue;
		if (agent_id.len > 0 && entry.agent_id.compare_to(agent_id) != 0) continue;
		ai_str_clear(&entry.session_id, self.allocator);
		ai_str_clear(&entry.agent_id, self.allocator);
		ai_str_clear(&entry.project_root, self.allocator);
		ai_str_clear(&entry.title, self.allocator);
		self.entries.remove_at(index);
	}
}

fn int AiSessionCatalog.find_entry(&self, String session_id, String preferred_project, String preferred_agent)
{
	self.ensure_loaded();
	int best       = -1;
	int best_score = -1;
	for (sz i = 0; i < self.entries.len(); i++)
	{
		AiSessionCatalogEntry* entry = self.entries.get_ref(i);
		if (entry.session_id.compare_to(session_id) != 0) continue;
		int score = 0;
		if (entry.agent_id.compare_to(preferred_agent) == 0) score += 1;
		if (ai_session_catalog_path_eq(entry.project_root, preferred_project)) score += 2;
		if (score > best_score)
		{
			best = (int)i;
			best_score = score;
		}
	}
	return best;
}

fn AiSessionCatalogEntry* AiSessionCatalog.entry_at(&self, int index)
{
	if (index < 0 || index >= (int)self.entries.len()) return null;
	return self.entries.get_ref((sz)index);
}
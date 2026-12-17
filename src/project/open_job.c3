module yun::project;

import libc;
import std::core::mem::alloc;
import std::io::file;
import std::io::path;

fn bool is_submodule_path(OpenJob* job, String abs)
{
	String candidate = path_trim_trailing_separators(abs);
	for (sz i = 0; i < job.submodules.len(); i++)
	{
		String submodule = path_trim_trailing_separators((String)job.submodules[i]);
		if (submodule.compare_to(candidate) == 0) return true;
	}
	return false;
}

fn String trim_whitespace_view(String value)
{
	usz start = 0;
	usz end   = value.len;
	while (start < end && (value[start] == ' ' || value[start] == '\t')) start++;
	while (end > start && (value[end - 1] == ' ' || value[end - 1] == '\t')) end--;
	return value[start:end - start];
}

fn String parse_gitmodule_path_value(Allocator allocator, String raw_value)
{
	String value = trim_whitespace_view(raw_value);
	if (value.len == 0) return "";
	if (value[0] != '"')
	{
		usz end = 0;
		while (end < value.len && value[end] != '#' && value[end] != ';') end++;
		return trim_whitespace_view(value[0:end]);
	}

	char[] buffer = alloc::new_array(allocator, char, (sz)value.len);
	usz out_len   = 0;
	bool closed   = false;
	usz i         = 1;
	while (i < value.len)
	{
		char c = value[i];
		if (c == '\\' && i + 1 < value.len)
		{
			char escaped = value[i + 1];
			if (escaped == 'n')
			{
				buffer[out_len++] = '\n';
			}
			else if (escaped == 't')
			{
				buffer[out_len++] = '\t';
			}
			else if (escaped == 'r')
			{
				buffer[out_len++] = '\r';
			}
			else
			{
				buffer[out_len++] = escaped;
			}
			i += 2;
			continue;
		}
		if (c == '"')
		{
			closed = true;
			break;
		}
		buffer[out_len++] = c;
		i++;
	}
	if (!closed || out_len == 0)
	{
		alloc::free(allocator, buffer.ptr);
		return "";
	}
	return (String)buffer[0:out_len];
}

fn void open_job_load_submodules(OpenJob* job, String root)
{
	@pool()
	{
		Path? file = ((Path)root).append(tmem, ".gitmodules");
		if (catch err = file) return;
		char[]? data = file::load(tmem, file);
		if (catch err = data) return;
		String text = (String)data;
		usz start   = 0;
		for (usz i = 0; i <= text.len; i++)
		{
			if (i != text.len && text[i] != '\n') continue;
			String raw = text[start:i - start];
			start = i + 1;
			if (raw.len > 0 && raw[raw.len - 1] == '\r') raw = raw[0:raw.len - 1];
			String line = trim_whitespace_view(raw);
			if (!line.starts_with("path")) continue;
			if (line.len > 4 && line[4] != ' ' && line[4] != '\t' && line[4] != '=') continue;
			usz eq = 4;
			while (eq < line.len && (line[eq] == ' ' || line[eq] == '\t')) eq++;
			if (eq >= line.len || line[eq] != '=') continue;
			String value = parse_gitmodule_path_value(tmem, line[eq + 1:line.len - eq - 1]);
			if (value.len == 0) continue;
			Path? sub_abs = ((Path)root).append(job.allocator, value);
			if (catch err = sub_abs) continue;
			job.submodules.push((Path)sub_abs);
		}
	};
}

fn OpenJob* open_job_create(Allocator allocator, Project* project, String root)
{
	OpenJob* job = alloc::new(allocator, OpenJob);
	job.allocator = allocator;
	job.project = project;
	String normalized_root = path_trim_trailing_separators(root);
	job.root = (Path)normalized_root.copy(allocator);
	job.entries.init(allocator);
	job.pending.init(allocator);
	job.submodules.init(allocator);
	job.ignore.init(allocator);
	job.phase = OpenPhase.SCAN;
	job.cancelled = false;
	job.skip_nested = project.skip_nested_repos;
	job.scanned_dirs = 0;
	job.build_cursor = 0;
	job.pending.push(job.root);
	if (job.skip_nested) open_job_load_submodules(job, (String)job.root);
	return job;
}

fn void open_job_destroy(OpenJob* job)
{
	if (!job) return;
	for (sz i = 0; i < job.submodules.len(); i++)
	{
		if (((String)job.submodules[i]).len) ((String)job.submodules[i]).free(job.allocator);
	}
	for (sz i = 0; i < job.entries.len(); i++)
	{
		if (((String)job.entries[i]).len) ((String)job.entries[i]).free(job.allocator);
	}
	if (((String)job.root).len) ((String)job.root).free(job.allocator);
	job.submodules.free();
	job.entries.free();
	job.pending.free();
	job.ignore.free();
	alloc::free(job.allocator, job);
}

fn void OpenJob.cancel(&self)
{
	if (self.phase != OpenPhase.SCAN) return;
	self.cancelled = true;
	self.phase = OpenPhase.FAILED;
}

fn bool OpenJob.scan_dir(&self, Path dir)
{
	@pool()
	{
		Path? gitignore_file = dir.append(tmem, ".gitignore");
		if (catch err = gitignore_file) return true;
		self.ignore.load_file(gitignore_file, (String)dir);

		PathList? listing = path::ls(tmem, dir, no_dirs: false, recursive: false, relative: false);
		if (catch err = listing) return true;
		foreach (Path entry : listing)
		{
			bool is_dir = path::is_dir(entry);
			if (basename_is_ignored((String)entry)) continue;
			if (self.ignore.is_ignored((String)entry, is_dir)) continue;
			if (is_dir && self.skip_nested)
			{
				if (is_submodule_path(self, (String)entry)) continue;
				if (is_nested_repo((String)entry)) continue;
			}
			Path owned = (Path)((String)entry).copy(self.allocator);
			self.entries.push(owned);
			if (is_dir) self.pending.push(owned);
		}
	};
	return true;
}

fn bool OpenJob.step(&self, usz budget)
{
	switch (self.phase)
	{
		case OpenPhase.SCAN:
			usz scanned = 0;
			while (self.pending.len() > 0 && scanned < budget)
			{
				Path dir = self.pending[self.pending.len() - 1];
				self.pending.remove_at(self.pending.len() - 1);
				scanned++;
				self.scanned_dirs++;
				self.scan_dir(dir);
			}
			if (self.pending.len() > 0) return false;
			if (self.entries.len() == 0 && !path::exists(self.root))
			{
				self.phase = OpenPhase.FAILED;
				return true;
			}
			self.phase = OpenPhase.SORT;
			return false;
		case OpenPhase.SORT:
			self.project.reset();
			if (((String)self.project.root).len)
			{
				((String)self.project.root).free(self.project.allocator);
			}
			self.project.root = (Path)self.root.copy(self.project.allocator);
			if (self.entries.len() > 1)
			{
				libc::qsort(self.entries.entries, (usz)self.entries.size, Path::size, &path_compare);
			}
			self.build_cursor = 0;
			self.phase = OpenPhase.BUILD_FOLDERS;
			return false;
		case OpenPhase.BUILD_FOLDERS:
			usz processed = 0;
			while (self.build_cursor < (usz)self.entries.len() && processed < budget)
			{
				Path entry = self.entries[(sz)self.build_cursor];
				self.build_cursor++;
				processed++;
				if (!path::is_dir(entry)) continue;
				self.project.ensure_folder((String)entry);
			}
			if (self.build_cursor >= (usz)self.entries.len())
			{
				self.build_cursor = 0;
				self.phase = OpenPhase.BUILD_CARDS;
			}
			return false;
		case OpenPhase.BUILD_CARDS:
			usz processed = 0;
			while (self.build_cursor < (usz)self.entries.len() && processed < budget)
			{
				Path entry = self.entries[(sz)self.build_cursor];
				self.build_cursor++;
				processed++;
				if (path::is_dir(entry)) continue;
				self.project.append_card((String)entry, { 0.0f, 0.0f });
			}
			if (self.build_cursor >= (usz)self.entries.len())
			{
				self.build_cursor = 0;
				self.phase = OpenPhase.LAYOUT;
			}
			return false;
		case OpenPhase.LAYOUT:
			self.project.rebuild_folder_index();
			self.project.focused = -1;
			self.project.selected = -1;
			self.project.selected_cluster = -1;
			self.phase = OpenPhase.DONE;
			return true;
		case OpenPhase.DONE:
		case OpenPhase.FAILED:
			return true;
	}
}
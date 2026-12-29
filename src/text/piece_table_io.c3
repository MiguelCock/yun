module yun::text;

import libc;
import std::io::file;
import std::io::path;

extern fn CInt posix_chmod(ZString path, uint mode) @cname("chmod") @feat(!WIN32);

fn bool read_link_target(String link, String* out, Allocator allocator)
{
	$if env::POSIX:
		char[4096] buffer;
		sz len = libc::readlink(link.zstr_tcopy(), &buffer[0], (int)buffer.len);
		if (len <= 0 || len >= (sz)buffer.len) return false;
		*out = ((String)buffer[0:(usz)len]).copy(allocator);
		return true;
	$else
		(void)link;
		(void)out;
		(void)allocator;
		return false;
	$endif
}

fn bool resolve_save_target(String path, String* out, Allocator allocator)
{
	$if env::POSIX:
		String current = path.copy(allocator);
		for (int depth = 0; depth < 40; depth++)
		{
			Path current_path = (Path)current;
			if (!path::is_link(current_path))
			{
				*out = current;
				return true;
			}
			String target = "";
			if (!read_link_target(current, &target, allocator)) return false;
			Path target_path   = (Path)target;
			bool? absolute_opt = target_path.is_absolute();
			if (catch err = absolute_opt) return false;
			bool absolute = absolute_opt;
			if (absolute)
			{
				Path? normalized = path::new(allocator, target);
				if (catch err = normalized) return false;
				current = (String)normalized;
			}
			else
			{
				String parent = current_path.dirname();
				Path? joined  = ((Path)parent).append(allocator, target);
				if (catch err = joined) return false;
				current = (String)joined;
			}
		}
		return false;
	$else
		(void)allocator;
		*out = path.copy(allocator);
		return true;
	$endif
}

fn bool preserve_file_mode(String path, String tmp)
{
	$if env::POSIX:
		@pool()
		{
			libc::Stat st;
			if (libc::stat(path.zstr_tcopy(), &st) != 0) return true;
			uint mode = (uint)st.st_mode & 0o7777;
			if (posix_chmod(tmp.zstr_tcopy(), mode) != 0) return false;
		};
	$else
		(void)path;
		(void)tmp;
	$endif
	return true;
}

fn bool PieceTable.save_to_file(&self, String path, Allocator allocator)
{
	@pool()
	{
		String data = self.slice(0, self.total, allocator);
		defer data.free(allocator);

		String target = "";
		if (!resolve_save_target(path, &target, tmem)) return false;
		String tmp = string::format(tmem, "%s.yun-tmp", target);

		if (catch err = file::save(tmp, data)) return false;
		if (!preserve_file_mode(target, tmp))
		{
			(void)libc::remove(tmp.zstr_tcopy());
			return false;
		}
		if (libc::rename(tmp.zstr_tcopy(), target.zstr_tcopy()) != 0)
		{
			(void)libc::remove(tmp.zstr_tcopy());
			return false;
		}
		return true;
	};
}

fn String path_relative_under(String root, String path)
{
	if (root.len > 0 && path.len > root.len && path[0:root.len].compare_to(root) == 0 && path[root.len] == '/')
	{
		return path[root.len + 1:path.len - root.len - 1];
	}
	return path;
}
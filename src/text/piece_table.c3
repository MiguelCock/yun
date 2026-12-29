module yun::text;

import libc;
import std::collections::list;
import std::core::dstring;
import std::core::mem;
import std::core::mem::alloc;
import std::io::file;
import std::io::file::mmap;
import std::io::path;
import std::math;

extern fn CInt posix_chmod(ZString path, uint mode) @cname("chmod") @feat(!WIN32);

enum PieceSource
{
	ORIGINAL,
	ADD,
}

struct Piece
{
	PieceSource source;
	usz start;
	usz length;
}

struct Edit
{
	usz start_byte;
	usz old_end_byte;
	usz new_end_byte;
}

struct TextEditInfo
{
	usz start_byte;
	usz old_end_byte;
	usz new_end_byte;
	uint start_row;
	uint start_column;
	uint old_end_row;
	uint old_end_column;
	uint new_end_row;
	uint new_end_column;
}

usz g_next_table_identity = 1;

struct PieceTable
{
	FileMmap mmap;
	bool has_mmap;
	bool owns_original;
	String owned_original;
	char[] original;
	DString add;
	List{Piece} pieces;
	List{usz} line_starts;
	Allocator allocator;
	usz total;
	usz identity;
	usz edit_count;
	TextEditInfo last_edit;
	sz cached_piece;
	usz cached_piece_start;
}

fn void PieceTable.init_empty(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.has_mmap = false;
	self.owns_original = false;
	self.owned_original = "";
	self.original = { };
	self.add.init(allocator);
	self.pieces.init(allocator);
	self.line_starts.init(allocator);
	self.line_starts.push(0);
	self.total = 0;
	self.identity = g_next_table_identity++;
	self.edit_count = 0;
	self.last_edit = { };
	self.cached_piece = -1;
	self.cached_piece_start = 0;
}

fn void PieceTable.init_from_buffer(&self, Allocator allocator, String text)
{
	self.init_empty(allocator);
	if (text.len == 0) return;
	self.owned_original = text.copy(allocator);
	self.owns_original = true;
	self.original = self.owned_original.ptr[0:self.owned_original.len];
	self.pieces.push({ .source = PieceSource.ORIGINAL, .start = 0, .length = self.original.len });
	self.total = self.original.len;
	self.rebuild_line_index();
}

fn bool PieceTable.init_from_file(&self, Allocator allocator, String path)
{
	self.init_empty(allocator);
	long? size = file::get_size(path);
	if (catch err = size) return false;
	if (size == 0) return true;

	FileMmap? mapped = file::mmap_open(path, "rb");
	if (catch err = mapped) return false;
	self.mmap = mapped;
	self.has_mmap = true;
	self.original = self.mmap.bytes();
	self.pieces.push({ .source = PieceSource.ORIGINAL, .start = 0, .length = self.original.len });
	self.total = self.original.len;
	self.rebuild_line_index();
	return true;
}

fn void PieceTable.destroy(&self)
{
	if (self.has_mmap) (void)self.mmap.destroy();
	if (self.owns_original) self.owned_original.free(self.allocator);
	self.add.free();
	self.pieces.free();
	self.line_starts.free();
}

fn usz PieceTable.length(&self)
{
	return self.total;
}

fn char[] PieceTable.piece_bytes(&self, Piece piece)
{
	if (piece.source == PieceSource.ORIGINAL) return self.original[piece.start:piece.length];
	return self.add.str_view().ptr[piece.start:piece.length];
}

fn sz PieceTable.find_piece(&self, usz offset, usz* within)
{
	usz acc = 0;
	for (sz i = 0; i < self.pieces.len(); i++)
	{
		Piece piece = self.pieces[i];
		if (offset < acc + piece.length)
		{
			*within = offset - acc;
			return i;
		}
		acc += piece.length;
	}
	*within = 0;
	return -1;
}

fn char PieceTable.byte_at(&self, usz offset)
{
	if (offset >= self.total) return 0;
	if (self.cached_piece >= 0 && self.cached_piece < self.pieces.len())
	{
		Piece cached = self.pieces[self.cached_piece];
		if (offset >= self.cached_piece_start && offset < self.cached_piece_start + cached.length)
		{
			usz within = offset - self.cached_piece_start;
			if (cached.source == PieceSource.ORIGINAL) return self.original[cached.start + within];
			return self.add.str_view().ptr[cached.start + within];
		}
	}
	usz within = 0;
	sz index   = self.find_piece(offset, &within);
	if (index < 0) return 0;
	self.cached_piece = index;
	self.cached_piece_start = offset - within;
	Piece piece = self.pieces[index];
	if (piece.source == PieceSource.ORIGINAL) return self.original[piece.start + within];
	return self.add.str_view().ptr[piece.start + within];
}

fn char PieceTable.char_at(&self, usz offset)
{
	return self.byte_at(offset);
}

fn void PieceTable.split_at(&self, usz pos)
{
	if (pos == 0 || pos >= self.total) return;
	usz within = 0;
	sz index   = self.find_piece(pos, &within);
	if (index < 0) return;
	Piece piece = self.pieces[index];
	if (within == 0 || within == piece.length) return;
	self.pieces.get_ref(index).length = within;
	self.pieces.insert_at(
		index + 1,
		{
			.source = piece.source,
			.start = piece.start + within,
			.length = piece.length - within,
		}
	);
}

fn void PieceTable.merge_pieces(&self)
{
	sz i = 0;
	while (i + 1 < self.pieces.len())
	{
		Piece a = self.pieces[i];
		Piece b = self.pieces[i + 1];
		if (a.source == b.source && a.start + a.length == b.start)
		{
			self.pieces.get_ref(i).length = a.length + b.length;
			self.pieces.remove_at(i + 1);
		}
		else
		{
			i++;
		}
	}
}

fn Edit PieceTable.insert(&self, usz offset, String text)
{
	Edit edit = { .start_byte = offset, .old_end_byte = offset, .new_end_byte = offset + text.len };
	if (text.len == 0) return edit;

	uint start_row    = 0;
	uint start_column = 0;
	self.point_at(offset, &start_row, &start_column);
	uint new_end_row    = start_row;
	uint new_end_column = start_column + (uint)text.len;
	for (usz k = 0; k < text.len; k++)
	{
		if (text[k] == '\n')
		{
			new_end_row++;
			new_end_column = (uint)(text.len - k - 1);
		}
	}
	self.last_edit = {
		.start_byte = offset,
		.old_end_byte = offset,
		.new_end_byte = offset + text.len,
		.start_row = start_row,
		.start_column = start_column,
		.old_end_row = start_row,
		.old_end_column = start_column,
		.new_end_row = new_end_row,
		.new_end_column = new_end_column,
	};
	self.edit_count++;
	self.cached_piece = -1;

	usz add_start = (usz)self.add.len();
	self.add.append_bytes(text.ptr[0:text.len]);

	usz within = 0;
	sz index   = self.find_piece(offset, &within);
	if (index < 0)
	{
		self.pieces.push({ .source = PieceSource.ADD, .start = add_start, .length = text.len });
	}
	else
	{
		Piece piece = self.pieces[index];
		if (within == 0)
		{
			self.pieces.insert_at(index, { .source = PieceSource.ADD, .start = add_start, .length = text.len });
		}
		else if (within == piece.length)
		{
			self.pieces.insert_at(index + 1, { .source = PieceSource.ADD, .start = add_start, .length = text.len });
		}
		else
		{
			self.pieces.get_ref(index).length = within;
			self.pieces.insert_at(index + 1, { .source = PieceSource.ADD, .start = add_start, .length = text.len });
			self.pieces.insert_at(
				index + 2,
				{
					.source = piece.source,
					.start = piece.start + within,
					.length = piece.length - within,
				}
			);
		}
	}

	self.total += text.len;
	self.merge_pieces();
	self.index_insert(offset, text);
	return edit;
}

fn Edit PieceTable.delete(&self, usz offset, usz del_len)
{
	Edit edit = { .start_byte = offset, .old_end_byte = offset + del_len, .new_end_byte = offset };
	if (del_len == 0) return edit;

	uint start_row      = 0;
	uint start_column   = 0;
	uint old_end_row    = 0;
	uint old_end_column = 0;
	self.point_at(offset, &start_row, &start_column);
	self.point_at(offset + del_len, &old_end_row, &old_end_column);
	self.last_edit = {
		.start_byte = offset,
		.old_end_byte = offset + del_len,
		.new_end_byte = offset,
		.start_row = start_row,
		.start_column = start_column,
		.old_end_row = old_end_row,
		.old_end_column = old_end_column,
		.new_end_row = start_row,
		.new_end_column = start_column,
	};
	self.edit_count++;
	self.cached_piece = -1;

	usz end = offset + del_len;
	self.split_at(end);
	self.split_at(offset);

	usz acc  =  0;
	sz first = -1;
	sz last  = -1;
	for (sz i = 0; i < self.pieces.len(); i++)
	{
		usz piece_start = acc;
		usz piece_end   = acc + self.pieces[i].length;
		if (piece_end <= offset)
		{
			acc = piece_end;
			continue;
		}
		if (piece_start >= end) break;
		if (first < 0) first = i;
		last = i;
		acc = piece_end;
	}
	if (first >= 0)
	{
		for (sz i = last; i >= first; i--) self.pieces.remove_at(i);
	}

	self.total -= del_len;
	self.merge_pieces();
	self.index_delete(offset, del_len);
	return edit;
}

fn void PieceTable.copy_into(&self, usz offset, usz len, char* dst)
{
	usz remaining = len;
	usz pos       = offset;
	usz written   = 0;
	usz within    = 0;
	sz index      = self.find_piece(pos, &within);
	while (remaining > 0 && index >= 0 && index < self.pieces.len())
	{
		Piece piece = self.pieces[index];
		usz take    = math::min(piece.length - within, remaining);
		if (take == 0)
		{
			index++;
			within = 0;
			continue;
		}
		char[] bytes = self.piece_bytes(piece);
		mem::copy(dst + written, bytes.ptr + within, (sz)take);
		written += take;
		pos += take;
		remaining -= take;
		within = 0;
		index++;
	}
}

fn String PieceTable.slice(&self, usz offset, usz len, Allocator allocator)
{
	if (len == 0 || offset >= self.total) return "";
	usz available = self.total - offset;
	usz copy_len  = math::min(len, available);
	char* buffer  = (char*)alloc::malloc(allocator, (sz)(copy_len + 1));
	self.copy_into(offset, copy_len, buffer);
	buffer[copy_len] = 0;
	return (String)buffer[:copy_len];
}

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

fn usz utf8_char_len(char lead)
{
	int b = (int)lead & 0xFF;
	if (b < 0x80) return 1;
	if ((b & 0xE0) == 0xC0) return 2;
	if ((b & 0xF0) == 0xE0) return 3;
	if ((b & 0xF8) == 0xF0) return 4;
	return 1;
}

fn usz PieceTable.prev_boundary(&self, usz offset)
{
	usz pos = offset;
	while (pos > 0 && (((int)self.byte_at(pos) & 0xC0) == 0x80)) pos--;
	return pos;
}

fn usz PieceTable.next_boundary(&self, usz offset)
{
	if (offset >= self.total) return self.total;
	usz pos = offset + 1;
	while (pos < self.total && (((int)self.byte_at(pos) & 0xC0) == 0x80)) pos++;
	return pos;
}

fn void PieceTable.rebuild_line_index(&self)
{
	self.line_starts.clear();
	self.line_starts.push(0);
	usz base = 0;
	for (sz piece_index = 0; piece_index < self.pieces.len(); piece_index++)
	{
		Piece piece  = self.pieces[piece_index];
		char[] bytes = self.piece_bytes(piece);
		for (usz i = 0; i < bytes.len; i++)
		{
			if (bytes[i] == '\n') self.line_starts.push(base + i + 1);
		}
		base += bytes.len;
	}
}

fn sz PieceTable.line_start_insert_pos(&self, usz pos)
{
	sz lo = 0;
	sz hi = self.line_starts.len();
	while (lo < hi)
	{
		sz mid = (lo + hi) / 2;
		if (self.line_starts[mid] > pos)
		{
			hi = mid;
		}
		else
		{
			lo = mid + 1;
		}
	}
	return lo;
}

fn void PieceTable.index_insert(&self, usz offset, String text)
{
	sz first = self.line_start_insert_pos(offset);
	for (sz i = first; i < self.line_starts.len(); i++)
	{
		*self.line_starts.get_ref(i) += text.len;
	}
	sz insert_at = first;
	for (usz r = 0; r < text.len; r++)
	{
		if (text[r] == '\n')
		{
			usz pos = offset + r + 1;
			self.line_starts.insert_at(insert_at, pos);
			insert_at++;
		}
	}
}

fn void PieceTable.index_delete(&self, usz offset, usz del_len)
{
	usz end     = offset + del_len;
	sz first    = self.line_start_insert_pos(offset);
	sz after    = self.line_start_insert_pos(end);
	sz old_len  = self.line_starts.len();
	sz remove_n = after - first;
	if (remove_n > 0)
	{
		sz suffix_len = old_len - after;
		if (suffix_len > 0)
		{
			self.line_starts.entries[first:suffix_len] = self.line_starts.entries[after:suffix_len];
		}
		for (sz k = 0; k < remove_n; k++) (void)self.line_starts.pop();
	}
	sz new_len = old_len - remove_n;
	for (sz i = first; i < new_len; i++)
	{
		*self.line_starts.get_ref(i) -= del_len;
	}
}

fn void PieceTable.point_at(&self, usz offset, uint* row, uint* column)
{
	usz line = self.line_of(offset);
	*row = (uint)line;
	*column = (uint)(offset - self.line_starts[(sz)line]);
}

fn usz PieceTable.line_count(&self)
{
	return (usz)self.line_starts.len();
}

fn usz PieceTable.line_start(&self, usz line)
{
	if (line >= (usz)self.line_starts.len()) return self.total;
	return self.line_starts[(sz)line];
}

fn usz PieceTable.line_of(&self, usz offset)
{
	usz lo = 0;
	usz hi = (usz)self.line_starts.len() - 1;
	while (lo < hi)
	{
		usz mid = (lo + hi + 1) / 2;
		if (self.line_starts[(sz)mid] <= offset)
		{
			lo = mid;
		}
		else
		{
			hi = mid - 1;
		}
	}
	return lo;
}

fn usz PieceTable.offset_of(&self, usz line, usz column)
{
	usz count = (usz)self.line_starts.len();
	if (line >= count) return self.total;
	usz start = self.line_starts[(sz)line];
	usz end   = line + 1 < count ? self.line_starts[(sz)(line + 1)] : self.total;
	usz pos   = start + column;
	if (pos > end) pos = end;
	return pos;
}

fn String path_relative_under(String root, String path)
{
	if (root.len > 0 && path.len > root.len && path[0:root.len].compare_to(root) == 0 && path[root.len] == '/')
	{
		return path[root.len + 1:path.len - root.len - 1];
	}
	return path;
}
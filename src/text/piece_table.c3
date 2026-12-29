module yun::text;

import std::collections::list;
import std::core::dstring;
import std::core::mem;
import std::core::mem::alloc;
import std::io::file;
import std::io::file::mmap;
import std::math;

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
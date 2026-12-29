module yun::text;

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
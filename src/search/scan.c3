module yun::search;

import std::collections::list;
import std::core::mem::alloc;
import std::io::file;
import std::io::path;
import yun::find;

fn bool search_match_at(String line, usz at, String query, bool case_sensitive, bool whole_word)
{
	if (at + query.len > line.len) return false;
	for (usz i = 0; i < query.len; i++)
	{
		char a = line[at + i];
		char b = query[i];
		if (!case_sensitive)
		{
			a = find::fold_ascii(a);
			b = find::fold_ascii(b);
		}
		if (a != b) return false;
	}
	if (whole_word)
	{
		if (at > 0 && find::is_word_char(line[at - 1])) return false;
		usz end = at + query.len;
		if (end < line.len && find::is_word_char(line[end])) return false;
	}
	return true;
}

fn usz find_in_line(String line, String query, bool case_sensitive, bool whole_word, usz[] out, usz cap)
{
	usz count = 0;
	if (query.len == 0) return 0;
	usz pos = 0;
	while (pos + query.len <= line.len && count < cap)
	{
		if (search_match_at(line, pos, query, case_sensitive, whole_word))
		{
			out[count] = pos;
			count++;
			pos += query.len;
		}
		else
		{
			pos++;
		}
	}
	return count;
}

fn String preview_of(Allocator allocator, String line)
{
	usz start = 0;
	while (start < line.len && (line[start] == ' ' || line[start] == '\t')) start++;
	usz end = line.len;
	if (end - start > (usz)g_search_settings.preview_length) end = start + (usz)g_search_settings.preview_length;
	return line[start:end - start].copy(allocator);
}

fn void scan_content(
	Allocator allocator,
	String content,
	String query,
	bool case_sensitive,
	bool whole_word,
	List{SearchMatch}* out
)
{
	usz[MAX_MATCHES_PER_FILE] columns;
	usz line  = 0;
	usz start = 0;
	usz found = 0;
	usz limit = (usz)g_search_settings.max_matches_per_file;
	if (limit > (usz)MAX_MATCHES_PER_FILE) limit = (usz)MAX_MATCHES_PER_FILE;
	while (start <= content.len && found < limit)
	{
		usz end = start;
		while (end < content.len && content[end] != '\n') end++;
		String text = content[start:end - start];
		if (text.len > 0 && text[text.len - 1] == '\r') text = text[0:text.len - 1];

		usz cap = limit - found;
		usz n   = find_in_line(text, query, case_sensitive, whole_word, columns[0:MAX_MATCHES_PER_FILE], cap);
		for (usz i = 0; i < n; i++)
		{
			out.push({ .line = line, .column = columns[i], .preview = preview_of(allocator, text) });
			found++;
		}

		if (end >= content.len) break;
		line++;
		start = end + 1;
	}
}

fn bool looks_binary(String content)
{
	usz n = content.len < (usz)BINARY_SCAN_BYTES ? content.len : (usz)BINARY_SCAN_BYTES;
	for (usz i = 0; i < n; i++)
	{
		if (content[i] == 0) return true;
	}
	return false;
}

fn void scan_file_path(
	Allocator allocator,
	String path,
	String query,
	bool case_sensitive,
	bool whole_word,
	List{SearchMatch}* out
)
{
	@pool()
	{
		long? size = path::file_size((Path)path);
		if (catch err = size) return;
		if (size > (long)g_search_settings.max_file_mb * 1024L * 1024L) return;

		char[]? data = file::load(tmem, path);
		if (catch err = data) return;
		String content = (String)data;
		if (looks_binary(content)) return;
		scan_content(allocator, content, query, case_sensitive, whole_word, out);
	};
}

fn void free_batch(Allocator allocator, SearchBatch* batch)
{
	for (sz i = 0; i < batch.matches.len(); i++) batch.matches[i].preview.free(allocator);
	batch.matches.free();
	batch.path.free(allocator);
}

fn void search_worker(void* arg)
{
	SearchWork* work    = (SearchWork*)arg;
	Search* search      = work.search;
	String path         = work.path;
	String query        = work.query;
	bool case_sensitive = work.case_sensitive;
	bool whole_word     = work.whole_word;
	uint generation     = work.generation;

	List{SearchMatch} matches;
	matches.init(search.allocator);

	if (!search.cancel.load())
	{
		scan_file_path(search.allocator, path, query, case_sensitive, whole_word, &matches);
	}

	SearchBatch batch = { .path = path, .matches = matches, .generation = generation };
	if (search.results) (void)search.results.push(batch);
	query.free(search.allocator);
	alloc::free(search.allocator, work);
}
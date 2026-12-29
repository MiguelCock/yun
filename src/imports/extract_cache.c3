module yun::imports;

import std::core::mem::alloc;
import std::thread;
import tree_sitter;
import yun::language;

TSQuery*[language::LANGUAGE_COUNT] import_query_cache;
bool[language::LANGUAGE_COUNT] import_query_loaded;
TSParser*[language::LANGUAGE_COUNT] import_parser_cache;
TSQuery*[language::LANGUAGE_COUNT] module_query_cache;
bool[language::LANGUAGE_COUNT] module_query_loaded;

const int MAX_IMPORT_EXTRACT_CACHES = 256;

tlocal ImportExtractCache* t_import_extract_cache;
tlocal ulong t_import_extract_cache_epoch;
ulong g_import_extract_cache_epoch = 1;
OnceFlag import_extract_cache_once;
Mutex import_extract_cache_mutex;
ImportExtractCache*[MAX_IMPORT_EXTRACT_CACHES] import_extract_caches;
int import_extract_cache_count;

fn void import_extract_cache_registry_init()
{
	(void)import_extract_cache_mutex.init();
}

fn void free_import_extract_cache(ImportExtractCache* cache)
{
	for (int i = 0; i < language::LANGUAGE_COUNT; i++)
	{
		if (cache.parsers[i])
		{
			tree_sitter::ts_parser_delete(cache.parsers[i]);
			cache.parsers[i] = null;
		}
		if (cache.import_queries[i])
		{
			tree_sitter::ts_query_delete(cache.import_queries[i]);
			cache.import_queries[i] = null;
		}
		if (cache.module_queries[i])
		{
			tree_sitter::ts_query_delete(cache.module_queries[i]);
			cache.module_queries[i] = null;
		}
	}
	alloc::free(cache.allocator, cache);
}

fn ImportExtractCache* import_extract_cache_for_thread()
{
	if (t_import_extract_cache && t_import_extract_cache_epoch == g_import_extract_cache_epoch)
	{
		return t_import_extract_cache;
	}
	import_extract_cache_once.call(&import_extract_cache_registry_init);
	Allocator allocator       = mem;
	ImportExtractCache* cache = alloc::new(allocator, ImportExtractCache);
	cache.allocator = allocator;
	import_extract_cache_mutex.@in_lock()
	{
		if (import_extract_cache_count < MAX_IMPORT_EXTRACT_CACHES)
		{
			import_extract_caches[import_extract_cache_count++] = cache;
		}
	};
	t_import_extract_cache = cache;
	t_import_extract_cache_epoch = g_import_extract_cache_epoch;
	return cache;
}

fn void shutdown_queries()
{
	g_import_extract_cache_epoch++;
	if (import_extract_cache_count > 0)
	{
		import_extract_cache_mutex.@in_lock()
		{
			for (int i = 0; i < import_extract_cache_count; i++)
			{
				free_import_extract_cache(import_extract_caches[i]);
				import_extract_caches[i] = null;
			}
			import_extract_cache_count = 0;
		};
	}
	for (int i = 0; i < language::LANGUAGE_COUNT; i++)
	{
		if (import_query_cache[i])
		{
			tree_sitter::ts_query_delete(import_query_cache[i]);
			import_query_cache[i] = null;
		}
		if (import_parser_cache[i])
		{
			tree_sitter::ts_parser_delete(import_parser_cache[i]);
			import_parser_cache[i] = null;
		}
		if (module_query_cache[i])
		{
			tree_sitter::ts_query_delete(module_query_cache[i]);
			module_query_cache[i] = null;
		}
		import_query_loaded[i] = false;
		module_query_loaded[i] = false;
	}
}

fn TSQuery* make_query(language::Language language, String text)
{
	if (text.len == 0) return null;
	TSLanguage* lang = language::grammar_language(language);
	if (!lang) return null;
	uint offset        = 0;
	TSQueryError error = TS_QUERY_ERROR_NONE;
	TSQuery* query     = tree_sitter::ts_query_new(lang, (char*)text.ptr, (uint)text.len, &offset, &error);
	if (!query || error != TS_QUERY_ERROR_NONE) return null;
	return query;
}

fn TSParser* import_parser_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (import_parser_cache[index]) return import_parser_cache[index];

	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return null;
	if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(parser);
		return null;
	}
	import_parser_cache[index] = parser;
	return parser;
}

fn TSQuery* import_query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (import_query_loaded[index]) return import_query_cache[index];
	import_query_loaded[index] = true;
	import_query_cache[index] = make_query(language, language::import_query_text(language));
	return import_query_cache[index];
}

fn TSQuery* module_query_for(language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (module_query_loaded[index]) return module_query_cache[index];
	module_query_loaded[index] = true;
	module_query_cache[index] = make_query(language, language::module_query_text(language));
	return module_query_cache[index];
}

fn TSParser* import_parser_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.parsers[index]) return cache.parsers[index];
	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return null;
	if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(parser);
		return null;
	}
	cache.parsers[index] = parser;
	return parser;
}

fn TSQuery* import_query_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.import_loaded[index]) return cache.import_queries[index];
	cache.import_loaded[index] = true;
	cache.import_queries[index] = make_query(language, language::import_query_text(language));
	return cache.import_queries[index];
}

fn TSQuery* module_query_for_cache(ImportExtractCache* cache, language::Language language)
{
	int index = (int)language;
	if (index <= 0 || index >= language::LANGUAGE_COUNT) return null;
	if (cache.module_loaded[index]) return cache.module_queries[index];
	cache.module_loaded[index] = true;
	cache.module_queries[index] = make_query(language, language::module_query_text(language));
	return cache.module_queries[index];
}
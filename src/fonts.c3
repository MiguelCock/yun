module yun::fonts;

import raylib6::rl;
import std::collections::list;
import std::core::ascii;
import std::core::mem::alloc;
import std::io::path;
import std::os::env;

const int MAX_FONTS      = 1000;
const String FONT_FILTER = ".ttf;.otf";

const String FONT_GLYPH_RANGES = "20-7e a0-131 134-17f 18f-190 192-192 19b-19b 1a0-1a1 1af-1b0 1cd-1ce 1d0-1d0 1d2-1d2 1d4-1d4 1d6-1d6 1d8-1d8 1da-1da 1dc-1dc 1e6-1e7 1ea-1eb 1f4-1f5 1fc-1ff 218-21b 232-233 237-237 259-259 2b9-2ba 2bc-2bc 2c6-2c7 2c9-2c9 2d8-2dd 2f3-2f3 2f7-2f7 300-304 306-30c 30f-30f 312-312 31b-31b 323-323 325-328 336-338 374-375 37e-37e 384-38a 38c-38c 38e-3a1 3a3-3cf 3d5-3d7 401-40c 40e-44f 451-45c 45e-45f 490-493 49a-49b 4a2-4a3 4ae-4b1 4b6-4b7 4ba-4bb 4d8-4d9 4dc-4df 4e4-4e9 4f4-4f5 aea-aea 1e80-1e85 1e9e-1e9e 1ea0-1ef9 2001-2001 200b-200b 2010-2010 2013-2014 2016-2016 2018-2022 2024-2024 2026-2026 2030-2030 2032-2034 2039-203a 203c-203f 2044-2046 2070-2070 2074-207a 207c-207c 2080-2089 20ab-20ac 20ae-20ae 20b4-20b4 20bd-20bd 20bf-20bf 2102-2102 210d-210d 2113-2113 2115-2116 2119-211a 211d-211d 2122-2122 2124-2124 212e-212e 2140-2140 218a-218b 2190-2199 219d-219e 21a0-21a0 21a2-21a3 21a5-21a7 21a9-21aa 21ad-21ad 21be-21be 21c9-21c9 21d0-21d4 21db-21db 21de-21df 21e5-21e5 21e7-21e8 21ea-21ea 2200-220c 220e-2213 2215-2215 2218-221a 221e-221e 2223-2225 2227-222b 2234-2239 223c-223c 223e-223e 2243-2243 2245-2245 2247-2249 224b-224b 224d-224d 2254-2254 2257-2257 225f-2265 226a-2273 227a-227c 2282-2289 228e-2299 229b-22a5 22b4-22b4 22b8-22b8 22bb-22bd 22c2-22c4 22c6-22c6 22c8-22ca 22ce-22ce 22d0-22d0 22e2-22e2 22ee-22f1 2302-2305 2308-230b 2318-2318 231c-231f 2324-2326 2328-2328 232b-232b 2336-237a 2389-238b 2395-2395 239b-23ad 23ce-23ce 23fb-23fe 2400-2421 2423-2424 2500-25a1 25aa-25ab 25b2-25cc 25ce-25cf 25d4-25d5 25e6-25eb 25ef-25ef 25f6-25f6 266d-266d 266f-266f 2687-2687 26a0-26a1 2713-2713 2715-2715 2717-2717 2736-2736 276e-2771 2794-2794 279c-279e 27c5-27c6 27dc-27dc 27e6-27eb 27f5-27f7 2916-2916 294a-294a 2987-2988 2a00-2a00 2a05-2a06 2b58-2b58 e0a0-e0a2 e0b0-e0b3 fe62-fe62 feff-feff ff5b-ff5b ff5d-ff5d fffd-fffd 16910-16910 1d538-1d539 1d53b-1d53e 1d540-1d544 1d546-1d546 1d54a-1d550 1d552-1d56b";

fn bool font_glyph_supported(int cp)
{
	if (cp >= 0x20 && cp <= 0x7E) return true;
	if (cp < 0x20) return false;
	String ranges = FONT_GLYPH_RANGES;
	usz i         = 0;
	while (i < ranges.len)
	{
		int lo = 0;
		int n  = 0;
		while (i < ranges.len && ranges[i] != '-' && ranges[i] != ' ')
		{
			char c = ranges[i++];
			lo = lo * 16 + (c >= 'a' ? (int)(c - 'a' + 10) : (int)(c - '0'));
			n++;
		}
		if (n == 0) break;
		int hi = lo;
		if (i < ranges.len && ranges[i] == '-')
		{
			i++;
			hi = 0;
			while (i < ranges.len && ranges[i] != ' ')
			{
				char c = ranges[i++];
				hi = hi * 16 + (c >= 'a' ? (int)(c - 'a' + 10) : (int)(c - '0'));
			}
		}
		if (cp < lo) return false;
		if (cp <= hi) return true;
		while (i < ranges.len && ranges[i] == ' ') i++;
	}
	return false;
}


fn int[] font_glyph_codepoints(Allocator allocator)
{
	String ranges = FONT_GLYPH_RANGES;
	List{int} points;
	points.init(allocator);
	usz i = 0;
	while (i < ranges.len)
	{
		int lo = 0;
		int n  = 0;
		while (i < ranges.len && ranges[i] != '-' && ranges[i] != ' ')
		{
			char c = ranges[i++];
			lo = lo * 16 + (c >= 'a' ? (int)(c - 'a' + 10) : (int)(c - '0'));
			n++;
		}
		if (n == 0) break;
		int hi = lo;
		if (i < ranges.len && ranges[i] == '-')
		{
			i++;
			hi = 0;
			while (i < ranges.len && ranges[i] != ' ')
			{
				char c = ranges[i++];
				hi = hi * 16 + (c >= 'a' ? (int)(c - 'a' + 10) : (int)(c - '0'));
			}
		}
		for (int cp = lo; cp <= hi; cp++) points.push(cp);
		while (i < ranges.len && ranges[i] == ' ') i++;
	}
	int[] result = alloc::new_array(allocator, int, points.len());
	for (sz p = 0; p < points.len(); p++) result[p] = points.get(p);
	points.free();
	return result;
}

struct FontEntry
{
	String label;
	String path;
}

struct Fonts
{
	Allocator allocator;
	List{FontEntry} entries;
	List{String} names;
}

fn bool contains_ci(String haystack, String needle)
{
	if (needle.len == 0 || needle.len > haystack.len) return false;
	for (usz i = 0; i + needle.len <= haystack.len; i++)
	{
		bool match = true;
		for (usz j = 0; j < needle.len; j++)
		{
			if (ascii::to_lower(haystack[i + j]) != ascii::to_lower(needle[j]))
			{
				match = false;
				break;
			}
		}
		if (match) return true;
	}
	return false;
}

fn bool is_monospace_name(String name)
{
	return contains_ci(
		name,
		"mono"
	) || contains_ci(
		name,
		"code"
	) || contains_ci(
		name,
		"consol"
	) || contains_ci(
		name,
		"menlo"
	) || contains_ci(
		name,
		"courier"
	) || contains_ci(name, "hack") || contains_ci(name, "inconsolata") || contains_ci(name, "fira");
}

fn String strip_extension(Allocator allocator, String name)
{
	usz end = name.len;
	for (usz i = 0; i < name.len; i++)
	{
		if (name[i] == '.')
		{
			end = i;
			break;
		}
	}
	return name[0:end].copy(allocator);
}

fn String file_label(Allocator allocator, ZString path)
{
	@pool()
	{
		return strip_extension(allocator, rl::get_file_name(path).str_view());
	};
}

fn void Fonts.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.entries.init(allocator);
	self.names.init(allocator);
	String bundled = "JetBrains Mono";
	self.entries.push({ .label = bundled.copy(allocator), .path = "" });
	self.names.push(self.entries.get(0).label);
	self.scan_user();
	self.scan_os();
}

fn void Fonts.destroy(&self)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].label.len) self.entries[i].label.free(self.allocator);
		if (self.entries[i].path.len) self.entries[i].path.free(self.allocator);
	}
	self.entries.free();
	self.names.free();
}

fn bool Fonts.has_label(&self, String label)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].label.compare_to(label) == 0) return true;
	}
	return false;
}

fn void Fonts.add_path(&self, ZString path)
{
	if (self.entries.len() >= (sz)MAX_FONTS) return;
	@pool()
	{
		String full = path.str_view();
		String name = rl::get_file_name(path).str_view();
		if (!is_monospace_name(name)) return;
		String label = file_label(self.allocator, path);
		if (self.has_label(label))
		{
			label.free(self.allocator);
			return;
		}
		self.entries.push({ .label = label, .path = full.copy(self.allocator) });
		self.names.push(label);
	};
}

fn void Fonts.scan_dir(&self, String dir)
{
	@pool()
	{
		if (!path::is_dir((Path)dir)) return;
		RLFilePathList files = rl::load_directory_files_ex(dir.zstr_tcopy(), FONT_FILTER.zstr_tcopy(), true);
		for (uint i = 0; i < files.count; i++)
		{
			self.add_path(files.paths[i]);
		}
		rl::unload_directory_files(files);
	};
}

fn void Fonts.scan_user(&self)
{
	@pool()
	{
		String? home = env::get_home_dir(tmem);
		if (catch err = home) return;
		self.scan_dir(string::format(tmem, "%s/.config/yun/fonts", home));
		self.scan_dir(string::format(tmem, "%s/.local/share/fonts", home));
		self.scan_dir(string::format(tmem, "%s/.fonts", home));
	};
}

fn void Fonts.scan_os(&self)
{
	$if env::WIN32:
		self.scan_dir("C:\\Windows\\Fonts");
	$endif
	$if env::DARWIN:
		self.scan_dir("/System/Library/Fonts");
		self.scan_dir("/Library/Fonts");
	$endif
	$if !env::WIN32 && !env::DARWIN:
		self.scan_dir("/usr/share/fonts");
		self.scan_dir("/usr/local/share/fonts");
		self.scan_dir("/usr/share/X11/fonts");
	$endif
}

fn String[] Fonts.labels(&self)
{
	return self.names.array_view();
}

fn String Fonts.path_for(&self, String label)
{
	for (sz i = 0; i < self.entries.len(); i++)
	{
		if (self.entries[i].label.compare_to(label) == 0) return self.entries[i].path;
	}
	return "";
}
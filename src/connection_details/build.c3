module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;
import yun::card;
import yun::project;
import yun::symbols;

fn void Details.build(
	&self,
	Allocator allocator,
	project::Project* project,
	symbols::Symbols* index,
	String source_path,
	String target_path,
	usz import_line,
	String specifier = "",
	String kind = ""
)
{
	self.clear(allocator);
	if (source_path.len == 0) return;
	self.external = target_path.len == 0;

	char[] source_storage = { };
	String source         = load_source(allocator, project, source_path, &source_storage);
	if (source.len == 0)
	{
		if (source_storage.len) alloc::free(allocator, source_storage);
		return;
	}

	usz import_start   = import_line;
	usz import_end     = import_line;
	String import_text = statement_text(allocator, source, import_line, &import_start, &import_end);
	if (import_text.len == 0)
	{
		import_text = line_text(source, import_line, allocator);
		import_start = import_line;
		import_end = import_line;
	}
	List{ClauseName} names;
	List{ClauseName} aliases;
	List{String} qualifiers;
	names.init(allocator);
	aliases.init(allocator);
	qualifiers.init(allocator);
	extract_clause_names(allocator, import_text, source_path, &names, &aliases);
	self.import_kind = infer_import_kind(
		allocator,
		import_text,
		source_path,
		specifier,
		kind,
		target_path,
		&names,
		&aliases,
		&qualifiers
	);
	self.named = names.len() > 0;

	symbols::CardSymbols* target = target_path.len > 0 ? index.file_for_path(target_path) : null;
	self.indexed = target != null;
	List{bool} used;
	used.init(allocator);
	for (sz i = 0; i < names.len(); i++) used.push(false);
	bool qualified_required = (self.import_kind == DetailImportKind.MODULE
		|| self.import_kind == DetailImportKind.NAMESPACE)
		&& qualifiers.len() > 0;

	if (target)
	{
		for (sz i = 0; i < target.symbols.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			symbols::Symbol* source_symbol = &target.symbols[i];
			if (source_symbol.name.len == 0) continue;
			int match = -1;
			if (names.len() > 0)
			{
				match = clause_index(&names, source_symbol.name);
				if (match < 0) continue;
				used.set((sz)match, true);
			}

			DetailSymbol detail;
			detail.name = source_symbol.name.copy(allocator);
			detail.kind = kind_label(source_symbol.kind).copy(allocator);
			detail.target_path = target_path.len > 0 ? target_path.copy(allocator) : "";
			detail.line = source_symbol.line;
			detail.column = source_symbol.column;
			detail.has_target = true;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			if (match >= 0)
			{
				ClauseName clause = names.get(match);
				if (clause.local_name.len > 0) detail.alias_name = clause.local_name.copy(allocator);
			}
			String local = detail.alias_name.len > 0 ? detail.alias_name : detail.name;
			scan_usages(
				allocator,
				source,
				source_path,
				local,
				import_start,
				import_end,
				&qualifiers,
				qualified_required && match < 0,
				&detail.usages
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	if (target == null || self.symbols.len() == 0)
	{
		for (sz i = 0; i < aliases.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			ClauseName alias_name = aliases.get(i);
			DetailSymbol detail;
			detail.name = alias_name.name.copy(allocator);
			detail.alias_name = "";
			detail.kind = "module".copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			scan_usages(
				allocator,
				source,
				source_path,
				detail.name,
				import_start,
				import_end,
				null,
				false,
				&detail.usages,
				true
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	if (self.symbols.len() == 0 && names.len() == 0 && aliases.len() == 0 && target_path.len == 0
		&& (self.import_kind == DetailImportKind.MODULE || self.import_kind == DetailImportKind.NAMESPACE
			|| self.import_kind == DetailImportKind.WILDCARD))
	{
		String qualifier = last_identifier(specifier);
		if (qualifier.len == 0) qualifier = last_identifier(import_text);
		if (qualifier.len > 0 && !is_keyword(qualifier))
		{
			DetailSymbol detail;
			detail.name = qualifier.copy(allocator);
			detail.alias_name = "";
			detail.kind = (self.import_kind == DetailImportKind.NAMESPACE ? "namespace" : "module").copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = true;
			detail.usages.init(allocator);
			scan_usages(
				allocator,
				source,
				source_path,
				qualifier,
				import_start,
				import_end,
				null,
				false,
				&detail.usages,
				true
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
			}
			else
			{
				self.used_symbols++;
				self.total_usages += (int)detail.usages.len();
				self.symbols.push(detail);
			}
		}
	}

	if (names.len() > 0)
	{
		for (sz i = 0; i < names.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			if (clause_used(&used, (int)i)) continue;
			ClauseName name = names.get(i);
			DetailSymbol detail;
			detail.name = name.name.copy(allocator);
			detail.alias_name = name.local_name.len > 0 ? name.local_name.copy(allocator) : "";
			detail.kind = "import".copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			String local = detail.alias_name.len > 0 ? detail.alias_name : detail.name;
			scan_usages(allocator, source, source_path, local, import_start, import_end, null, false, &detail.usages);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	for (sz i = 0; i < names.len(); i++) names.get_ref(i).destroy(allocator);
	for (sz i = 0; i < aliases.len(); i++) aliases.get_ref(i).destroy(allocator);
	qualifiers_clear(allocator, &qualifiers);
	names.free();
	aliases.free();
	qualifiers.free();
	used.free();
	if (import_text.len) import_text.free(allocator);
	alloc::free(allocator, source_storage);
}
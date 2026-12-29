module yun::lsp;

import std::collections::list;
import std::collections::map;

fn void Lsp.free_diagnostics(&self)
{
	for (sz i = 0; i < self.diag_files.len(); i++)
	{
		for (sz d = 0; d < self.diag_files[i].diags.len(); d++)
		{
			if (self.diag_files[i].diags[d].message.len)
			{
				self.diag_files[i].diags[d].message.free(self.allocator);
			}
		}
		self.diag_files[i].diags.free();
		self.diag_files[i].path.free(self.allocator);
	}
	self.diag_files.clear();
	self.diag_index.clear();
}

fn void Lsp.clear_diagnostics(&self, String path)
{
	int*? entry = self.diag_index.get_ref(path);
	if (catch err = entry) return;
	sz index = *entry;
	for (sz d = 0; d < self.diag_files[index].diags.len(); d++)
	{
		if (self.diag_files[index].diags[d].message.len)
		{
			self.diag_files[index].diags[d].message.free(self.allocator);
		}
	}
	self.diag_files[index].diags.free();
	self.diag_files[index].path.free(self.allocator);
	self.diag_files.remove_at(index);
	self.diag_index.clear();
	for (sz i = 0; i < self.diag_files.len(); i++)
	{
		self.diag_index.set(self.diag_files[i].path, (int)i);
	}
}

fn void Lsp.replace_diagnostics(&self, String path, List{LspDiagnostic}* parsed)
{
	int*? entry = self.diag_index.get_ref(path);
	if (catch err = entry)
	{
		FileDiagnostics file;
		file.path = path.copy(self.allocator);
		file.diags = *parsed;
		self.diag_files.push(file);
		self.diag_index.set(file.path, (int)(self.diag_files.len() - 1));
		return;
	}
	sz index = *entry;
	for (sz d = 0; d < self.diag_files[index].diags.len(); d++)
	{
		if (self.diag_files[index].diags[d].message.len)
		{
			self.diag_files[index].diags[d].message.free(self.allocator);
		}
	}
	self.diag_files[index].diags.free();
	self.diag_files[index].diags = *parsed;
}

fn LspDiagnostic[] Lsp.diagnostics_for(&self, String path)
{
	int*? entry = self.diag_index.get_ref(path);
	if (catch err = entry) return NO_DIAGNOSTICS;
	FileDiagnostics* file = &self.diag_files[*entry];
	return file.diags.entries[0:file.diags.len()];
}

fn void Lsp.collect_all(&self, List{LspDiagnosticRef}* out)
{
	for (sz f = 0; f < self.diag_files.len(); f++)
	{
		for (sz d = 0; d < self.diag_files[f].diags.len(); d++)
		{
			out.push({ .path = self.diag_files[f].path, .diag = self.diag_files[f].diags[d] });
		}
	}
}

fn void Lsp.counts(&self, int* errors, int* warnings, int* infos, int* hints)
{
	*errors = 0;
	*warnings = 0;
	*infos = 0;
	*hints = 0;
	for (sz f = 0; f < self.diag_files.len(); f++)
	{
		for (sz d = 0; d < self.diag_files[f].diags.len(); d++)
		{
			switch (self.diag_files[f].diags[d].severity)
			{
				case DIAGNOSTIC_ERROR:
					(*errors)++;
				case DIAGNOSTIC_WARNING:
					(*warnings)++;
				case DIAGNOSTIC_INFO:
					(*infos)++;
				default:
					(*hints)++;
			}
		}
	}
}

fn LspDiagnostic[] lsp_diagnostics_for(String path)
{
	if (!active_lsp) return NO_DIAGNOSTICS;
	return active_lsp.diagnostics_for(path);
}

fn void lsp_diagnostic_counts(int* errors, int* warnings, int* infos, int* hints)
{
	if (!active_lsp)
	{
		*errors = 0;
		*warnings = 0;
		*infos = 0;
		*hints = 0;
		return;
	}
	active_lsp.counts(errors, warnings, infos, hints);
}

fn void lsp_collect_all(List{LspDiagnosticRef}* out)
{
	if (active_lsp) active_lsp.collect_all(out);
}
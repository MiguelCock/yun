module yun::markdown_selection_helpers;

import yun::markdown;

fn markdown::MdRun* find_run(markdown::View* view, String text)
{
	for (sz i = 0; i < view.layout.runs.len(); i++)
	{
		if (view.layout.runs[i].text.compare_to(text) == 0) return &view.layout.runs[i];
	}
	return null;
}
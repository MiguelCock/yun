module yun;

import yun::commands;
import yun::project;

fn void run_command(commands::CommandId id, App* app)
{
	project::Project* project = app.project;
	if (app.mods)
	{
		app.mods.dispatch_command(
			(int)id,
			commands::command_name(id),
			commands::command_def(id).label,
			project.focused
		);
	}
	if (project && project.focus_card >= 0 && focus_locks_canvas_command(id)) return;
	if (project)
	{
		project::EditorCommandResult editor_result = project.apply_editor_command(id, app.metrics);
		if (editor_result.handled)
		{
			if (editor_result.changed)
			{
				*app.content_changed = true;
				app.find_bar.mark_dirty();
			}
			if (id == commands::CommandId.COPY && editor_result.copied) app.notifier.push("Copied");
			return;
		}
	}
	switch (id)
	{
		case commands::CommandId.QUIT:
			{
				*app.quit_requested = true;
				return;
			}
		default:
			break;
	}
	run_command_panels(id, app);
	run_command_console(id, app);
	run_command_canvas(id, app, project);
	run_command_files(id, app, project);
	run_command_workspace(id, app, project);
}
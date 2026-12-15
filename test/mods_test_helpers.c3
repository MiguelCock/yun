module yun::mods_test_helpers;

import yun::notify;

fn bool notifier_has(notify::Notifier* notifier, String text)
{
	for (sz i = 0; i < notifier.items.len(); i++)
	{
		if (notifier.items[i].text.compare_to(text) == 0) return true;
	}
	return false;
}

fn int notifier_count_text(notify::Notifier* notifier, String text)
{
	int count = 0;
	for (sz i = 0; i < notifier.items.len(); i++)
	{
		if (notifier.items[i].text.compare_to(text) == 0) count++;
	}
	return count;
}
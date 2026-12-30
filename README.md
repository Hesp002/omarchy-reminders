# Dated Reminders

An Omarchy bar widget for reminders on a date and time: add them, review what's coming up,
and remove them. Omarchy's own `omarchy reminder` is great for "in 20 minutes"; this one is for
"next Tuesday", and its reminders survive a reboot.

![The Dated Reminders panel with a new reminder being typed](preview.png)

## Install

    omarchy plugin add https://github.com/Hesp002/omarchy-reminders.git --enable

This needs Omarchy 4 or later with its Quickshell bar, plus Python 3 (standard library only).
Omarchy asks you to confirm, then where on the bar to put it. To move it later:

    omarchy bar move tech.hespe.reminders --section right

Update with `omarchy plugin update tech.hespe.reminders`, then `omarchy restart shell`.

## Use

- **Add:** type what, when and an optional link, then press `Enter`. The date it understood is
  shown before you add it.
- **When** takes `tuesday`, `tomorrow at 2pm`, `jan 5`, `2027-01-05 14:00` or `2 hours`, in
  English. With no time given, it's 10:00.
- **When one is due** you get a notification that stays until you dismiss it, with a button for
  the link. A badge on the bar icon stays until you mark the reminder as done.
- **Keys:** `Tab` next field, `Down` to the list, `Enter` open link, `Delete` remove, `u` undo,
  `/` add, `Esc` close.
- **Hotkey:** bind `omarchy-shell tech.hespe.reminders toggle`.

## From the terminal

Handy for scripts. Run these from the plugin's folder, `~/.config/omarchy/plugins/tech.hespe.reminders`:

    bin/reminders add "Renew the library books" --when "jan 5 10am" --link https://example.com
    bin/reminders list
    bin/reminders remove ID

`add` also takes `--body` for a longer note.

## How it works

Each reminder is a systemd user timer named `dated-reminder-<id>.timer`, so nothing runs in the
background while you wait. If the computer is off when one is due, systemd runs it at your next
login. The list is stored in `~/.local/share/dated-reminders/reminders.json`. The plugin makes
no network requests; a link only opens when you click it.

## Uninstall

Cancel the timers first, then remove the plugin:

    ~/.config/omarchy/plugins/tech.hespe.reminders/uninstall.sh
    omarchy plugin remove tech.hespe.reminders

Your list stays in `~/.local/share/dated-reminders/`; delete that folder too if you don't want
to keep it.

## Development

`install.sh` links a checkout into Omarchy and puts it on the bar. Tests:
`python3 -B -m unittest discover -s tests`

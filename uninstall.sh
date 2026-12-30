#!/bin/bash
# takes the plugin off the bar and cancels every reminder's timer
# the list itself stays in ~/.local/share/dated-reminders/reminders.json
omarchy plugin disable tech.hespe.reminders
p=~/.config/omarchy/plugins/tech.hespe.reminders; [[ -L $p ]] && rm -f "$p"  # a git install is removed by `omarchy plugin remove`
cd ~/.config/systemd/user || exit 1
for t in dated-reminder-*.timer; do [[ -e $t ]] && systemctl --user disable --now "$t" && rm -f "$t"; done
rm -f 'dated-reminder@.service'
systemctl --user daemon-reload
omarchy restart shell; echo "Dated Reminders removed"

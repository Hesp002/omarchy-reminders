#!/bin/bash
# links the plugin into Omarchy and puts it on the bar
set -e
here=$(cd "$(dirname "$0")" && pwd)
ln -sfnT "$here" ~/.config/omarchy/plugins/tech.hespe.reminders
omarchy restart shell; sleep 3
omarchy plugin enable tech.hespe.reminders
omarchy bar put tech.hespe.reminders --section right

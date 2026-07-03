#!/usr/bin/env osascript
-- Open Ghost Mirror status + commands (right pane reference)
set home to POSIX path of (path to home folder)
set statusFile to home & "ghost-mirror/STATUS.md"
set cmdFile to home & "ghost-mirror/COMMANDS.md"
do shell script "open " & quoted form of statusFile
do shell script "open " & quoted form of cmdFile
return "Opened STATUS.md + COMMANDS.md"

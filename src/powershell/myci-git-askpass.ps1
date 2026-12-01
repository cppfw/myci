#!/usr/bin/powershell.exe
# Askpass helper for git credential prompts.
#
# Git parses the leading '#!' shebang line and spawns the interpreter it
# names, passing this script and the prompt as arguments. The password is
# read from MYCI_GIT_PASSWORD so the credential never appears in the
# clone/push URL.
$env:MYCI_GIT_PASSWORD

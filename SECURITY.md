# Security

## Supported versions

Only the latest release gets security fixes.

## Report a vulnerability

Do not open a public issue for a security problem. Report it privately through [GitHub's private vulnerability reporting](https://github.com/AFinciuc/susshi/security/advisories/new) instead.

Describe what an attacker can do, and how to reproduce it with the output of `sx --version`. I reply in the advisory, and we agree there on a fix and on when to publish it.

## Scope

sx runs `ssh` and `scp` on your machine and edits `~/.ssh/config.d/susshi` and `~/.zsh_history`. Examples of what counts:

- A host field, tag or file name that makes sx run a command you did not type.
- A write that leaves the host file or a backup readable by other users.
- A way for a server to change your local files beyond what `scp` itself allows.

Bugs in `ssh`, `scp` or `fzf` belong to those projects.

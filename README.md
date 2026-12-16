# sx

<img src="logo.svg" alt="Three maki and a pair of chopsticks" width="160">

sx keeps your personal SSH hosts in one list. Type a few letters, press ENTER and you are connected. From the same list you upload and download files. sx stores each host as a plain `Host` block, so `ssh`, `scp` and tab completion keep working without sx.

sx started as a personal bash script. A colleague, [infuriating](https://github.com/infuriating), built a similar tool called [Sushi](https://github.com/exportdefau-lt/sushi), which inspired me to rebuild my script from the ground up with some extra features I didn't bother to add in the prototype. The goal stays a small tool without bells and whistles.

## Install

```bash
git clone https://github.com/AFinciuc/susshi.git
cd susshi
./install.sh
```

- `install.sh` links `~/.local/bin/sx` to the clone, so a `git pull` updates sx. Keep the clone where it is.
  - `--dry-run` shows what it would do.
  - `--uninstall` removes the link, only when it points at this clone.
  - `SX_BIN_DIR=/some/dir` links somewhere else.
- Add these lines at the top of `~/.ssh/config`, before any `Host` block. sx never edits that file itself. The comment tells a reader of the file, such as an AI agent, that sx manages these hosts.
  ```
  # SSH hosts managed by sx, see sx --help
  Include ~/.ssh/config.d/susshi
  ```
- Optional zsh completion, such as `sx web<TAB>`: add this line to `~/.zshrc` after `compinit`.
  ```zsh
  command -v sx >/dev/null 2>&1 && eval "$(sx --zsh)"
  ```

Requirements:

- `fzf` 0.71 or later, `ssh` and `scp`.
- `bash` 3.2 or later, so the macOS system bash is enough.
- `zsh` is optional. With it, questions show the current value for editing.

## Usage

```
sx                                       pick a host and connect; ctrl-n new, ctrl-e edit, ctrl-x delete
sx <query>                               open the host list with <query> already in the search
sx add                                   add a host, sx asks for each field and the tags
sx add <alias> <user@host> [-p <port>]   add a host without questions
sx list [<tag>]                          print the hosts with their tags, or only those with <tag>
sx import                                pick ssh logins from ~/.zsh_history and add them
sx remove                                pick hosts and delete them in one go
sx tags                                  create, edit and delete tags, pick their hosts
sx put                                   pick local files, then a host and a dir to upload them to
sx put <path>                            upload <path>: pick a host, then a dir
sx put <path> <dir>                      upload <path> straight to <dir> on a host you pick
sx put <path> <alias>:<dir>              upload <path> to <dir> on <alias>, no list
sx get                                   pick a host, then files to download here
sx get <query>                           the same, with <query> already in the host search
sx get <alias> <path> [<dir>]            download <path> to <dir>, or to the current dir
sx get -r <alias> <path> [<dir>]         download a directory
sx --menu                                pick one of these lines and print it
sx --info <alias>                        print the host pane details of <alias>
sx --help                                show every command
sx --version                             show the version and the path of the host file
```

In every list, type to filter, move with the arrow keys and press ENTER. ESC closes the list, and `?` shows every key of that list.

## Features

- **Connect:** `sx` lists your hosts with a number, the alias and `user@host:port`.
  - Text after `sx` only fills the filter. sx never connects without a pick.
  - `Host` blocks with a wildcard are hidden. A block with several patterns, such as `Host a b`, connects, but you edit it by hand.
- **Add and edit:** `sx add` or ctrl-n asks for the alias, user, host and port (22 by default), then the tags.
  - A rejected answer is asked again with what you typed. An empty answer cancels.
  - ctrl-e asks the same fields with the current values. Answer `-` to clear a field.
- **Tags:** `sx tags` creates, renames and deletes tags. A rename or delete reaches every host with the tag.
  - A tag has 1 to 10 characters, without spaces, commas, `|` or `\`, and is not `-` alone.
  - A tag can ask `[y/N]` before sx connects to its hosts or uploads with `sx put`. `sx get`, a plain `ssh` and `scp` ask nothing.
  - Give hosts a tag in the tag list of ctrl-e, with ctrl-t in `sx tags`, or with ctrl-t in `sx import`.
- **Host pane:** next to each host list, and printed by `sx --info <alias>`.
  - It shows the tags, the last login and failed connect, whether ssh knows the host key, and the `Host` block.
  - Under `resolved by ssh` it shows what `ssh -G` adds from other config, such as a jump host, proxy command, forwards and identity files.
  - sx reads `known_hosts` for the host key and never contacts the server.
- **Import:** `sx import` lists the ssh destinations in `~/.zsh_history`, with a `✓` for hosts already in sx.
  - ctrl-x deletes destinations from the history and keeps `~/.zsh_history.bak`.
  - Restart your other shells after a delete. Without `APPEND_HISTORY`, an open zsh writes the lines back when it exits.
- **Remove:** `sx remove` deletes the selected hosts after one `[y/N]`.
- **Copy files:**
  - `sx get` browses the remote home dir. ctrl-d downloads the current or selected entries to the current dir, and overwrites local files like scp does.
  - `sx put` browses your local files, then the host and the remote dir. ctrl-u uploads into the dir that is open, not into the highlighted entry.
  - The direct forms need an exact alias, so they work in scripts. As in scp, a colon before any `/` names the host.
  - sx adds `-r` for a local directory. A remote `~/backups` means the home dir on the server.
  - A browser uses one SSH connection, so a passphrase prompt comes only once.
- **Switch lists:** type `#import`, `#tags`, `#get`, `#put`, `#remove` or `#sx` in a filter and press ENTER. Tab completes the switch.
- **Terminals:** in Ghostty 1.4 or later, sx connects through `ghostty +ssh`, which installs Ghostty's terminfo on the server. With another uncommon `TERM`, sx uses `xterm-256color`.

## Scripts and AI agents

Without a terminal, sx opens no list. A command that needs one stops with status 1 and names these forms:

- `sx list [<tag>]` prints the alias, `user@host:port`, the tags or `-`, and `confirm` when a tag asks first.
- `sx get <alias> <path> [<dir>]` and `sx put <path> <alias>:<dir>` copy without a list.
- `ssh <alias> <command>` runs a command.
- `sx --info <alias>` shows one host, and stops with status 1 for an unknown alias. `sx --help` lists every command.

`sx --help` and `sx -v` print plain text into a pipe, without the logo. An upload to a host whose tag asks first stops with status 2. After the user agrees, run it again with `sx put --yes`. scp runs with `BatchMode=yes` and `ConnectTimeout=10`, so it fails instead of hanging. `SX_TTY=1` or `SX_TTY=0` overrides the terminal check.

## Storage

- Hosts live as `Host` blocks in `~/.ssh/config.d/susshi`. Every edit first copies the file to `susshi.bak`.
- Every save puts a comment header on top of the file. It names sx and its forms without a list, so an AI agent that reads the file finds them.
- sx keeps its own data in `# sx:` comment lines, which ssh ignores: tag definitions, the tags of a host, the last login and the last failed connect.
- `SX_CONFIG`, `SX_SSH_CONFIG` and `SX_HISTFILE` move the host file, the ssh config and the history file, for example in tests.

## Develop

```bash
test/run.sh            # everything
test/run.sh tags       # only the files in test/feature whose name holds "tags"
test/run.sh -v         # every assertion, not only the failures
```

- The tests need no fzf, no network and no real `~/.ssh`.
- `sx` loads `lib/`, and `lib/commands/` holds one file per command.
- Bump `SX_VERSION` in `lib/config.sh` with every change worth noting.

## Contributing and license

Found a bug or want a feature? Open an issue. The repo takes no pull requests.

sx is released under the [MIT License](LICENSE.md).

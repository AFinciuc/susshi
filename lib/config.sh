# shellcheck shell=bash
# Settings and constants that the other files read.

SX_VERSION="0.12.0"
# Hosts live as native Host stanzas, so `ssh alias` and `scp x alias:` work without sx.
SX_CONFIG="${SX_CONFIG:-$HOME/.ssh/config.d/susshi}"
# The config ssh reads. Overridable because ssh finds ~ through the passwd
# entry, not $HOME, so a test with a fake HOME would otherwise read the real one.
SX_SSH_CONFIG="${SX_SSH_CONFIG:-$HOME/.ssh/config}"
SX_HISTFILE="${SX_HISTFILE:-$HOME/.zsh_history}"
# The top of the host file, written on every save. An AI agent that reads the
# file to find a host learns here that sx exists and which forms need no list.
# shellcheck disable=SC2034 # save_config in storage.sh reads it.
SX_HEADER='# Managed by sx, the SSH host manager. Run sx --help for every command.
# Without a terminal: sx list [TAG] prints alias, user@host:port, tags and
# "confirm"; sx get ALIAS PATH and sx put PATH ALIAS:DIR copy files.
# A host marked confirm needs the user'"'"'s yes before any ssh, scp or upload.'

# The commands of sx, one per line as NAME|SWITCH|ABOUT. main runs cmd_NAME,
# the zsh completion offers NAME with ABOUT, and no alias may take NAME. With
# SWITCH "switch", #NAME in a list opens that command, and its ? pane shows ABOUT.
# The help keeps its own example lines, and a test checks that it names each.
COMMANDS="add|-|save a host
list|-|print all hosts
import|switch|add from history
tags|switch|manage tags
get|switch|download
put|switch|upload
remove|switch|delete hosts"
# Users that say nothing about the site, so import names the host after the host instead.
GENERIC_USERS="root ubuntu deploy admin"
NAME_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'
# One line per tag above the first Host block, as "# sx: tag PROD", with
# " confirm" after the name when sx asks before it connects or uploads to a
# host with that tag. A comment, so ssh ignores it.
TAG_MARK="# sx: tag"
# A comment line in a Host block with its tags, as "# sx: tags PROD,WEB", so a
# rename or delete takes it along.
TAGS_MARK="# sx: tags"
# Like TAGS_MARK, followed by the time of the last login as "2026-12-31 18:34".
LAST_MARK="# sx: last login"
# Followed by the time of a connect that got no session. Only the newest
# connect can have it, so the next login drops it.
FAILED_MARK="# sx: last failed"
# Shift plus an arrow jumps half a screen in every list. Macs have no PgUp key,
# and a held arrow key moves only one row per key repeat.
JUMP='--bind=shift-up:half-page-up,shift-down:half-page-down'
# The alias column in the lists is at most this wide, so the targets always
# start in the same place. A longer alias is cut off with "...".
ALIAS_WIDTH=30
# The extra scp options of a direct put or get without a terminal: fail on a
# password or host key question instead of waiting, and give up on a host
# that does not answer.
# shellcheck disable=SC2034 # put.sh and get.sh read it.
SCRIPT_SCP_OPTS=(-o BatchMode=yes -o ConnectTimeout=10)
# The legend keys of multi_pick, for import, remove and the get browser.
SELECT_KEYS=(36 "left: select" 35 "right: deselect")
# The ? pane lists these instead of SELECT_KEYS, with each shift key after its
# arrow, so the header stays short (see list_keys).
SELECT_PANE_KEYS=(36 "left: select" 36 "shift-left: select all" 35 "right: deselect" 35 "shift-right: deselect all"
                  36 "click: select or deselect")
NO_HOSTS="no hosts yet, add one with sx add or sx import"
# In the lists of sx, import, remove, tags, the get browser and the local
# browser of sx put, #NAME and ENTER switch to that list; #sx is the host picker. fzf quotes {q}, so the
# case sees the plain query and print gets SWITCH_MARK#NAME. The filter then
# matches no row, so fzf exits 1 and switch_from must run before that check.
# The \# keeps the shell from reading a case pattern as a comment.
SWITCH_MARK="sx-switch"
# One color for every switch, the theme's bright magenta (ANSI 95). The
# deselect keys use plain magenta (35), so most themes keep the two apart.
# The heading says that a switch needs ENTER after the word.
SWITCH_COLOR="95"
# Derived from COMMANDS when this file loads, from values of this file only:
# COMMAND_NAMES holds every NAME, SWITCH_WORDS each switch as \#NAME, after \#sx.
COMMAND_NAMES="" SWITCH_WORDS="\#sx"
SWITCH_PANE_KEYS=("$SWITCH_COLOR" "type, then press enter:" "$SWITCH_COLOR" "#sx: connect")
while IFS='|' read -r sx_name sx_switch sx_about; do
  COMMAND_NAMES="$COMMAND_NAMES${COMMAND_NAMES:+ }$sx_name"
  [[ "$sx_switch" == switch ]] || continue
  SWITCH_WORDS="$SWITCH_WORDS \#$sx_name"
  SWITCH_PANE_KEYS+=("$SWITCH_COLOR" "#$sx_name: $sx_about")
done <<< "$COMMANDS"
unset sx_name sx_switch sx_about
SWITCH_BIND="--bind=enter:transform:case {q} in ${SWITCH_WORDS// /|}) echo \"print($SWITCH_MARK\"{q}\")+accept\" ;; *) echo accept ;; esac"
# While the query starts with #, the footer names the switches it can still
# become, and tab fills in the only one left. Any other tab keeps fzf's default.
# The + keeps the change binding of numbered_pick.
SWITCH_MATCHES="m=; for c in $SWITCH_WORDS; do case \$c in {q}*) m=\"\$m\${m:+ }\$c\" ;; esac; done"
SUGGEST_BIND="--bind=change:+transform:$SWITCH_MATCHES; echo \"change-footer(\$m)\""
COMPLETE_BIND="--bind=tab:transform:case {q} in \#*) $SWITCH_MATCHES; case \$m in ''|*' '*) ;; *) echo \"change-query(\$m)\" ;; esac ;; *) echo toggle+down ;; esac"
# Text that stands back is faint (SGR 2): the theme's own text color, dimmed.
# ANSI 90 is nearly the background in some themes, such as Solarized Dark,
# and a fixed 256-color gray cannot suit every background.
MUTED="2"
# fzf's own colors come from the 16 colors of the terminal theme, not from its
# fixed 256-color dark scheme. The current line is reversed, because base16
# puts it on palette 8, which many themes keep too close to the text color.
# The 16 scheme makes the header cyan, which would also color text after a
# reset, such as esc, so the header gets the normal text color.
FZF_COLORS="--color=16,fg+:-1:bold:reverse,bg+:-1,hl+:2:bold:reverse,header:-1"

# Functions that every awk script over the config shares; prepend it to the script.
#   keyword LINE: the first word of LINE in lowercase, as ssh_config reads it.
#   starts_block KW: true for host and match, which end the block before them.
#   value LINE: what follows the keyword of LINE, without quotes; for a
#     Host line, its patterns.
#   same A B: a string compare, so the tag 1 does not match 01.
#   block_alias V: the alias of the block whose Host value is V, its first
#     pattern, or "" for a block with wildcards. Compare it with same.
#   trim S: S without the blanks at its start and end.
AWK_LIB='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function keyword(l, k) { k = l; sub(/^[ \t]+/, "", k); sub(/[ \t=].*/, "", k); return tolower(k) }
function starts_block(kw) { return kw == "host" || kw == "match" }
function value(l, v) { v = l; sub(/^[ \t]*[^ \t=]+[ \t]*=?[ \t]*/, "", v); sub(/[ \t]+$/, "", v); gsub(/"/, "", v); return v }
function same(a, b) { return (a "") == (b "") }
function block_alias(v, p) { if (v ~ /[*?!]/) return ""; split(v, p, /[ \t]+/); return p[1] }
'
# The width of the host pane in the host lists. A longer line wraps.
INFO_WIDTH=40

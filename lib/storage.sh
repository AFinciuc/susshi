# shellcheck shell=bash
# The Host block store: the only module that knows the layout of SX_CONFIG,
# its Host blocks and the "# sx:" lines of config.sh. Callers name the fields,
# tags and times they read or change, never a line of the config. The "|"
# columns they get back are in the order they asked for.

# The fields of a host record, which record_cols and host_fields take by name.
# single is 0 for a block with several patterns: ssh accepts it, but sx can't
# rename or rewrite it without guessing, so ctrl-e and ctrl-x refuse it. tags
# is the comma-separated list after TAGS_MARK. last and failed are the times
# after LAST_MARK and FAILED_MARK.
RECORD_FIELDS='alias user hostname port identityfile proxyjump single tags last failed'

# Functions for the "# sx:" lines, which config_awk adds to AWK_LIB.
#   marked L M: true when the trimmed line L holds the mark M and a value.
#   after_mark L M: the value after the mark M in the trimmed line L.
MARK_AWK='
function marked(l, m) { return l == m || index(l, m " ") == 1 }
function after_mark(l, m) { return substr(l, length(m) + 2) }
'

# config_awk [-v NAME=VALUE]... PROGRAM [FILE]...: awk with AWK_LIB and
# MARK_AWK before PROGRAM, and the marks as tagmark, tagsmark, lastmark and
# failmark.
config_awk() {
  local opts=() program
  while [[ "${1:-}" == -v ]]; do opts+=(-v "$2"); shift 2; done
  program="$1"
  shift
  awk -v tagmark="$TAG_MARK" -v tagsmark="$TAGS_MARK" -v lastmark="$LAST_MARK" -v failmark="$FAILED_MARK" \
      ${opts[@]+"${opts[@]}"} "$AWK_LIB$MARK_AWK$program" "$@"
}

# records: one line per Host block with the RECORD_FIELDS joined by "|".
# Blocks with wildcards are not hosts you connect to, so they are left out.
records() {
  [[ -f "$SX_CONFIG" ]] || return 0
  # v holds the fields of the current block by name, so the print follows
  # RECORD_FIELDS and the order lives in one place.
  config_awk -v fields="$RECORD_FIELDS" '
    BEGIN { n = split(fields, names, " ") }
    function flush(  i, out) {
      if (v["alias"] == "") return
      out = v[names[1]]
      for (i = 2; i <= n; i++) out = out "|" v[names[i]]
      print out
      v["alias"] = ""
    }
    {
      line = trim($0)
      if (inblock && marked(line, tagsmark)) { v["tags"] = after_mark(line, tagsmark); next }
      if (inblock && marked(line, lastmark)) { v["last"] = after_mark(line, lastmark); next }
      if (inblock && marked(line, failmark)) { v["failed"] = after_mark(line, failmark); next }
      if (line == "" || line ~ /^#/) next
      kw = keyword(line); val = value(line)
      if (kw == "host") {
        flush()
        inblock = 0
        split("", v)
        v["alias"] = block_alias(val)
        if (v["alias"] == "") next
        v["single"] = (split(val, p, /[ \t]+/) == 1) ? 1 : 0
        inblock = 1
        next
      }
      if (kw == "match") { flush(); inblock = 0; next }
      if (!inblock) next
      # These keywords are fields of the same name. In ssh_config the first
      # value for a keyword wins.
      if (kw ~ /^(hostname|user|port|identityfile|proxyjump)$/ && v[kw] == "") v[kw] = val
    }
    END { flush() }
  ' "$SX_CONFIG"
}

# select_fields NAME...: the records on stdin with only the fields NAME, in
# that order, joined by "|". An unknown NAME is a bug in sx, so it fails.
select_fields() {
  # Callers run this under IFS='|' read, and "$*" joins on the first IFS char.
  local IFS=' '
  awk -F'|' -v fields="$RECORD_FIELDS" -v want="$*" '
    BEGIN {
      n = split(fields, f, " ")
      for (i = 1; i <= n; i++) at[f[i]] = i
      m = split(want, w, " ")
      for (i = 1; i <= m; i++) {
        if (!(w[i] in at)) { print "sx: no record field " w[i] > "/dev/stderr"; exit 2 }
        col[i] = at[w[i]]
      }
    }
    {
      out = $(col[1])
      for (i = 2; i <= m; i++) out = out "|" $(col[i])
      print out
    }'
}

# record_cols NAME...: per host, its fields NAME joined by "|", as in
# `IFS='|' read -r alias tags`.
record_cols() { records | select_fields "$@"; }

# host_fields ALIAS NAME...: the fields NAME of ALIAS joined by "|", or
# nothing when sx has no host ALIAS.
host_fields() {
  local alias="$1"
  shift
  # No exit at the match: records would get SIGPIPE on a large config, and
  # pipefail would fail the caller.
  records | awk -F'|' -v a="$alias" "$AWK_LIB"'same($1, a) && !done { print; done = 1 }' | select_fields "$@"
}

# host_card ALIAS: what the host pane and sx edit show of ALIAS, as
# `IFS='|' read -r alias user hostname port tags last failed`.
host_card() { host_fields "$1" alias user hostname port tags last failed; }

# host_targets [NAME]...: per host sorted by alias, "alias|user@host:port"
# followed by its fields NAME, the way the lists name a host.
host_targets() {
  record_cols alias user hostname port "$@" | sort -f -t'|' -k1,1 | awk -F'|' -v OFS='|' '{
    t = ($3 == "") ? $1 : $3
    if ($2 != "") t = $2 "@" t
    if ($4 != "") t = t ":" $4
    out = $1 OFS t
    for (i = 5; i <= NF; i++) out = out OFS $i
    print out
  }'
}

# block_lines ALIAS: the lines of ALIAS's Host block as the user wrote them,
# without blank lines and the "# sx:" lines.
block_lines() {
  config_awk -v a="$1" '
    { kw = keyword($0) }
    kw == "host" { inb = same(block_alias(value($0)), a) }
    kw == "match" { inb = 0 }
    inb && $0 ~ /[^ \t]/ && $0 !~ /^[ \t]*# sx: / { print }
  ' "$SX_CONFIG"
}

# tag_defs: one "NAME|1" line per tag that asks before a connect or upload and
# "NAME|0" per other tag, from the TAG_MARK lines above the first Host block.
tag_defs() {
  [[ -f "$SX_CONFIG" ]] || return 0
  config_awk '
    {
      line = trim($0)
      if (starts_block(keyword(line))) exit
      if (!marked(line, tagmark)) next
      n = split(trim(after_mark(line, tagmark)), f, /[ \t]+/)
      if (n >= 1) print f[1] "|" ((n >= 2 && f[2] == "confirm") ? 1 : 0)
    }' "$SX_CONFIG"
}

# Replace the config with stdin: write a temp file next to it, then mv, so a
# crash halfway leaves the old file intact. The previous version stays in .bak,
# except when a caller sets a local NO_BAK=1 (see stamp_login).
save_config() {
  local dir tmp
  dir="$(dirname "$SX_CONFIG")"
  mkdir -p "$dir"
  chmod 700 "$dir"
  [[ -f "$SX_CONFIG" && -z "${NO_BAK:-}" ]] && cp -p "$SX_CONFIG" "$SX_CONFIG.bak"
  tmp="$(mktemp "$dir/.susshi.XXXXXX")"
  # SX_HEADER on top, then a blank line and the rest. Its old lines go first,
  # with the blank lines after them, wherever they are: save_tags puts the tag
  # lines above everything. Through ENVIRON, because the awk of macOS refuses
  # a newline in -v.
  SX_H="$SX_HEADER" awk '
    BEGIN { n = split(ENVIRON["SX_H"], h, "\n"); for (i = 1; i <= n; i++) { head[h[i]] = 1; print h[i] } }
    $0 in head { gap = 1; next }
    /^[ \t]*$/ && (gap || !body) { next }
    { gap = 0 }
    !body { body = 1; print "" }
    { print }' > "$tmp"
  chmod 600 "$tmp"
  mv -f "$tmp" "$SX_CONFIG"
}

# format_block ALIAS USER HOST PORT IDENTITY JUMP [TAGS]; empty fields are left
# out. TAGS is a comma-separated list.
format_block() {
  printf 'Host %s\n  HostName %s\n' "$1" "$3"
  [[ -n "$2" ]] && printf '  User %s\n' "$2"
  [[ -n "$4" ]] && printf '  Port %s\n' "$4"
  [[ -n "$5" ]] && printf '  IdentityFile %s\n' "$5"
  [[ -n "$6" ]] && printf '  ProxyJump %s\n' "$6"
  [[ -n "${7:-}" ]] && printf '  %s %s\n' "$TAGS_MARK" "$7"
  return 0
}

# Append blocks from stdin, with a blank line between blocks. The whole new
# content is built first, so the old file is fully read before it is replaced.
append_blocks() {
  local old="" new
  # A separate assignment, so set -e stops sx when the old file cannot be read.
  if [[ -s "$SX_CONFIG" ]]; then old="$(cat "$SX_CONFIG")"$'\n\n'; fi
  new="$(cat)"
  printf '%s%s\n' "$old" "$new" | save_config
}

# Without the Include line ssh never sees these hosts, and `sx webapp` fails
# with a confusing "Could not resolve hostname".
check_include() {
  grep -qiE '^[[:space:]]*include[[:space:]=].*config\.d/susshi' "$SX_SSH_CONFIG" 2>/dev/null && return 0
  warn "$SX_SSH_CONFIG has no 'Include ~/.ssh/config.d/susshi' line, so ssh does not see these hosts (see README)"
}

# delete_blocks ALIASES: delete the blocks of the aliases in ALIASES, which are
# separated by spaces; an alias never contains one. It matches the whole Host
# value, not block_alias, so a block with several patterns is never deleted.
delete_blocks() {
  local content
  content="$(config_awk -v targets="$1" '
    BEGIN { n = split(targets, t, " "); for (i = 1; i <= n; i++) want[t[i]] }
    { kw = keyword($0) }
    starts_block(kw) { inb = (kw == "host" && (value($0) in want)) }
    !inb
  ' "$SX_CONFIG")"
  printf '%s\n' "$content" | save_config
}

# rewrite_block TARGET ALIAS USER HOST PORT TAGS LAST FAILED: replace the Host,
# HostName, User and Port lines, the tags, the last login and the failed
# connect of TARGET's block and keep the rest.
rewrite_block() {
  local content
  content="$(config_awk -v target="$1" -v na="$2" -v nu="$3" -v nh="$4" -v np="$5" \
                        -v tags="$6" -v last="$7" -v failed="$8" '
    {
      kw = keyword($0)
      if (starts_block(kw)) inb = (kw == "host" && same(value($0), target))
      if (inb && kw == "host") {
        print "Host " na
        if (nh != "") print "  HostName " nh
        if (nu != "") print "  User " nu
        if (np != "") print "  Port " np
        if (tags != "") print "  " tagsmark " " tags
        if (last != "") print "  " lastmark " " last
        if (failed != "") print "  " failmark " " failed
        next
      }
      if (inb && (kw == "hostname" || kw == "user" || kw == "port")) next
      l = trim($0)
      if (inb && (marked(l, tagsmark) || marked(l, lastmark) || marked(l, failmark))) next
      print
    }
  ' "$SX_CONFIG")"
  printf '%s\n' "$content" | save_config
}

# save_tags DEFS [OLD NEW]: write DEFS, "NAME|0" or "NAME|1" items separated
# by spaces, as the tag lines at the top of the config, sorted by name. With
# OLD, every host with the tag OLD gets NEW instead, or loses it when NEW is
# empty.
save_tags() {
  local content sorted list
  read -r -a list <<< "$1"
  sorted="$(printf '%s\n' ${list[@]+"${list[@]}"} | sort -f -t'|' -k1,1 | tr '\n' ' ')"
  content="$( { [[ ! -f "$SX_CONFIG" ]] || cat "$SX_CONFIG"; } \
    | config_awk -v defs="$sorted" -v old="${2:-}" -v new="${3:-}" '
    BEGIN {
      n = split(defs, d, " ")
      for (i = 1; i <= n; i++) {
        split(d[i], f, "|")
        print tagmark " " f[1] ((f[2] == "1") ? " confirm" : "")
      }
      head = 1
    }
    {
      l = trim($0)
      if (starts_block(keyword(l))) head = 0
      if (head && marked(l, tagmark)) next
      # One blank line between the tag lines and the rest of the file.
      if (!started && l == "") next
      if (!started && n > 0) print ""
      started = 1
      if (old != "" && marked(l, tagsmark)) {
        m = split(after_mark(l, tagsmark), t, ",")
        out = ""; split("", seen)
        for (i = 1; i <= m; i++) {
          if (same(t[i], old)) t[i] = new
          if (t[i] == "" || (t[i] in seen)) continue
          seen[t[i]]
          out = out ((out == "") ? "" : ",") t[i]
        }
        if (out != "") print "  " tagsmark " " out
        next
      }
      print
    }')"
  printf '%s\n' "$content" | save_config
}

# set_block_tags CHANGES: give each block in CHANGES, "ALIAS|TAGS|HAD" lines,
# the comma list TAGS, in one write. The new tags line takes the place of the
# old one, or follows the Host line when HAD is 0. Empty TAGS drops the line.
# A block matches on its block_alias, as in records.
set_block_tags() {
  local content
  content="$(config_awk '
    NR == FNR { split($0, f, "|"); tags[f[1]] = f[2]; had[f[1]] = f[3]; next }
    {
      kw = keyword($0)
      if (starts_block(kw)) {
        inb = 0
        if (kw == "host") {
          b = block_alias(value($0))
          if (b != "" && (b in tags)) {
            inb = 1; a = b; done = 0
            print
            if (had[a] != 1 && tags[a] != "") { print "  " tagsmark " " tags[a]; done = 1 }
            next
          }
        }
      }
      if (inb && marked(trim($0), tagsmark)) {
        if (!done && tags[a] != "") print "  " tagsmark " " tags[a]
        done = 1
        next
      }
      print
    }' <(printf '%s\n' "$1") "$SX_CONFIG")"
  printf '%s\n' "$content" | save_config
}

# stamp_login ALIAS LAST FAILED: write LAST as ALIAS's last login and FAILED
# as its failed connect; an empty value drops the line. Every other line stays
# as it is, so quotes and hand edits survive. A connect skips the .bak, so the
# copy from before the last edit or delete survives it.
stamp_login() {
  local content NO_BAK=1
  # A block with several patterns would need a hand edit, so it gets no time.
  [[ "$(host_fields "$1" single)" == 1 ]] || return 0
  # The times follow the block's last setting or "# sx:" line. Blank lines and
  # comments wait in tail, because they may head the next block.
  content="$(config_awk -v target="$1" -v last="$2" -v failed="$3" '
    function flush() {
      if (!inb) return
      if (last != "") print "  " lastmark " " last
      if (failed != "") print "  " failmark " " failed
      printf "%s", tail
      tail = ""; inb = 0
    }
    {
      kw = keyword($0)
      if (starts_block(kw)) { flush(); inb = (kw == "host" && same(value($0), target)) }
      if (!inb) { print; next }
      l = trim($0)
      if (marked(l, lastmark) || marked(l, failmark)) next
      if (l == "" || (l ~ /^#/ && index(l, "# sx:") != 1)) { tail = tail $0 "\n"; next }
      printf "%s", tail
      tail = ""
      print
    }
    END { flush() }
  ' "$SX_CONFIG")"
  printf '%s\n' "$content" | save_config
}

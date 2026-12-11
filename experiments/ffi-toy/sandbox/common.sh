# Audit: required, frozen. Shared by audit.sh, build.sh and run_agent.sh;
# sourced, not run. Plan and reasons: notes/sandbox-plan.md.
#
# The two srt profiles (srt: @anthropic-ai/sandbox-runtime, bwrap underneath).
# Paths in them are relative to the folder srt starts in ("."), which
# in_sandbox below sets; "~" is the user's home.
#   judge.json: no network. Reads: everything except /home, /tmp/claude-1000
#     (Claude Code's session folders: scratchpads, task outputs) and /mnt
#     (WSL's Windows drives), with the Lean toolchain (~/.elan), srt's own
#     helper binaries (its vendor folder) and "." allowed back. Writes: "."
#     only. Not all of /tmp: srt's network bridge inside the sandbox reaches
#     its proxy through a socket file in /tmp, so hiding /tmp cuts the network
#     (notes/sandbox-plan.md, Progress). The other sockets there can't be
#     used: srt's seccomp filter blocks creating Unix sockets. The bridge
#     starts a moment after the command does (about 0.2 s): a connection made
#     at once fails ("Failed to connect to localhost port 3128").
#   agent.json: as judge.json, plus network to api.anthropic.com and
#     platform.claude.com only (interactive mode fails at startup without
#     the second; it gives no new way out, since the API already reaches
#     Anthropic), and
#     reads of Claude Code's installed binaries (~/.local/share/claude/versions).
#     Claude Code isn't pinned: it updates itself, and the agent is untrusted
#     whatever its version. run_agent.sh logs the version used. srt is pinned:
#     it is trusted.
# srt also blocks writes to shell start-up files, .git/hooks, .git/config and
# a few others even inside "." (srt README, "Mandatory Deny Paths").
#
# Callers set HERE (the problem's folder) before sourcing. All three scripts use
# this repository's HEAD as the audited commit (check_clean); until Dec 4 they
# took its hash as an argument. Which file goes where: the file lists,
# files-infrastructure.txt and files-problem.txt (the first's header defines
# the format); until Dec 5 the trees were exported with git archive, and
# until Dec 6 there was one list, files.txt.

SRT_VERSION=1.0.0
FILE_LISTS=(files-infrastructure.txt files-problem.txt)
ENTRIES=(); declare -gA KIND=() OWNER=() AUDIT=() TREES=()  # filled by read_files

# Stop unless srt is the version these scripts were audited with. Sets SRT to
# its path, found on the caller's PATH (in_sandbox clears PATH).
check_srt() {
  local v
  SRT="$(command -v srt)" && v="$("$SRT" --version)" || { echo "srt not found"; exit 1; }
  [ "$v" = "$SRT_VERSION" ] || { echo "srt $v found; audited with $SRT_VERSION"; exit 1; }
}

# read_files: parse the file lists into ENTRIES (the paths, in order, without
# a dir's final "/") and KIND (file or dir, from that "/"), OWNER, AUDIT and
# TREES, each indexed by path. Stop on any line that breaks the format in
# files-infrastructure.txt's header.
read_files() {
  local list d p
  ENTRIES=(); KIND=(); OWNER=(); AUDIT=(); TREES=()
  for list in "${FILE_LISTS[@]}"; do read_list "$list"; done
  for d in "${ENTRIES[@]}"; do
    [ "${KIND[$d]}" = dir ] || continue
    for p in "${ENTRIES[@]}"; do
      case "$p" in "$d"/*) echo "file lists: $p lies inside the dir $d/"; exit 1 ;; esac
    done
  done
}

# read_list LIST: add the entries of the file list LIST to ENTRIES and the
# arrays indexed by path, stopping on a path already added from either list.
read_list() {
  local list="$1" line path kind owner audit trees extra n=0 t
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    read -r path owner audit trees extra <<< "${line%%#*}"
    [ -n "$path" ] || continue
    [ -n "$trees" ] && [ -z "$extra" ] || files_error "$list" $n "not four columns"
    [[ "$path" =~ ^[A-Za-z0-9._/-]+$ ]] || files_error "$list" $n "bad character in path"
    case "$path" in */) kind=dir; path="${path%/}" ;; *) kind=file ;; esac
    case "/$path/" in
      *//*|*/./*|*/../*) files_error "$list" $n "empty, \".\" or \"..\" part in path" ;;
    esac
    [ -z "${KIND[$path]+set}" ] || files_error "$list" $n "path listed twice"
    case "$owner" in human|agent) ;; *) files_error "$list" $n "OWNER must be human or agent" ;; esac
    case "$audit" in required|optional|none) ;; *) files_error "$list" $n "AUDIT must be required, optional or none" ;; esac
    [ "$owner" = human ] || [ "$audit" = none ] || files_error "$list" $n "an agent entry must have AUDIT none"
    if [ "$trees" != - ]; then
      for t in ${trees//,/ }; do
        case "$t" in agent|judge|build) ;; *) files_error "$list" $n "unknown tree $t" ;; esac
      done
      [[ "$trees" =~ ^[a-z]+(,[a-z]+)*$ ]] || files_error "$list" $n "TREES must be names separated by single commas"
      [ "$(tr ',' '\n' <<< "$trees" | sort | uniq -d)" = "" ] || files_error "$list" $n "tree listed twice"
    fi
    ENTRIES+=("$path"); KIND[$path]=$kind; OWNER[$path]=$owner; AUDIT[$path]=$audit; TREES[$path]=$trees
  done < "$HERE/$list"
}
files_error() { echo "$1 line $2: $3"; exit 1; }

# is_frozen PATH: true when the entry is human-written and either audited or
# in some tree (files-infrastructure.txt's header). in_tree PATH TREE: true when the entry
# goes into TREE.
is_frozen() { [ "${OWNER[$1]}" = human ] && { [ "${AUDIT[$1]}" != none ] || [ "${TREES[$1]}" != - ]; }; }
in_tree()   { case ",${TREES[$1]}," in *",$2,"*) return 0 ;; *) return 1 ;; esac; }

# check_clean: set COMMIT to HEAD's full hash, read the file lists, and stop
# unless
# 1. both lists are files in HEAD that match it on disk and in the index
#    (checked before they are read);
# 2. every frozen entry is in HEAD, as a file or a dir as its path says, and
#    matches it on disk and in the index, with no untracked file inside a
#    frozen dir, so what a human read in this folder is what HEAD holds and
#    what the scripts copy;
# 3. every file git tracks in this folder is an entry or lies inside a dir
#    entry, so a new file can't go unnoticed.
# Untracked files that aren't entries are never read, so they aren't checked.
check_clean() {
  local p f frozen=()
  COMMIT="$(git -C "$HERE" rev-parse --verify HEAD)"
  in_head_unchanged "${FILE_LISTS[@]}"
  read_files
  for p in "${ENTRIES[@]}"; do
    if is_frozen "$p"; then frozen+=("$p"); fi
  done
  in_head_unchanged "${frozen[@]}"
  while IFS= read -r -d '' f; do
    [ -z "${KIND[$f]+set}" ] || continue
    for p in "${ENTRIES[@]}"; do
      [ "${KIND[$p]}" = dir ] && case "$f" in "$p"/*) continue 2 ;; esac
    done
    echo "tracked file not in the file lists: $f"; exit 1
  done < <(git -C "$HERE" ls-files -z)
}

# in_head_unchanged PATH...: stop unless each PATH is in COMMIT, as a file
# (blob) or, for a dir entry, a dir (tree), and matches it on disk and in the
# index, with no untracked file (ignored ones included) inside.
in_head_unchanged() {
  local p kind want changed
  for p in "$@"; do
    kind="${KIND[$p]-file}"                     # the lists are checked before they are read
    if [ "$kind" = dir ]; then want=tree; else want=blob; fi
    [ "$(git -C "$HERE" cat-file -t "$COMMIT:./$p" 2>/dev/null)" = $want ] \
      || { echo "not a $kind in HEAD: $p"; exit 1; }
  done
  changed="$(git -C "$HERE" diff --name-only --relative "$COMMIT" -- "$@")"
  [ -z "$changed" ] || { printf 'uncommitted changes to frozen files:\n%s\n' "$changed"; exit 1; }
  changed="$(git -C "$HERE" ls-files --others -- "$@")"
  [ -z "$changed" ] || { printf 'untracked files inside frozen dirs:\n%s\n' "$changed"; exit 1; }
}

# build_tree TREE DEST [AGENT_DIR] (after check_clean): copy into DEST every
# entry that goes into TREE, at the same path. Human entries come from this
# folder (check_clean has made them equal to HEAD); agent entries come from
# AGENT_DIR, or from this folder (the placeholders) when it's not given.
build_tree() {
  local tree="$1" dest="$2" agent="${3:-}" p src
  mkdir -p "$dest"
  for p in "${ENTRIES[@]}"; do
    in_tree "$p" "$tree" || continue
    if [ "${OWNER[$p]}" = agent ] && [ -n "$agent" ]; then src="$agent"; else src="$HERE"; fi
    copy_entry "$src" "$p" "$dest"
  done
}

# copy_entry SRC PATH DEST: copy SRC/PATH to DEST/PATH. A file must be a
# regular file reached without symlinks, and a dir must hold only regular
# files and dirs, none of them symlinks (a symlink could point at any file the
# user can read).
copy_entry() {
  local src="$1" p="$2" dest="$3"
  if [ "${KIND[$p]}" = file ]; then
    [ -f "$src/$p" ] && [ "$(realpath "$src/$p")" = "$(realpath "$src")/$p" ] \
      || { echo "not a regular file reached without symlinks: $src/$p"; exit 1; }
  else
    [ -d "$src/$p" ] && [ "$(realpath "$src/$p")" = "$(realpath "$src")/$p" ] \
      || { echo "not a dir reached without symlinks: $src/$p"; exit 1; }
    [ -z "$(find "$src/$p" ! -type f ! -type d -print -quit)" ] \
      || { echo "not only regular files and dirs: $src/$p"; exit 1; }
  fi
  mkdir -p "$(dirname "$dest/$p")"
  cp -R "$src/$p" "$dest/$p"
}

# in_sandbox PROFILE DIR COMMAND (after check_srt): run the shell COMMAND inside srt with
# PROFILE, starting in DIR, with a clean environment (nothing from the
# caller's environment but HOME, TERM and LANG). TMPDIR is DIR/.tmp: srt's
# default, /tmp/claude, doesn't exist here (notes/sandbox-plan.md, Progress).
in_sandbox() {
  local profile="$1" dir="$2" cmd="$3"
  mkdir -p "$dir/.tmp"
  (cd "$dir" && env -i HOME="$HOME" TERM="${TERM:-dumb}" LANG="${LANG:-C.UTF-8}" PATH=/usr/bin:/bin \
    "$SRT" --settings "$profile" -c "export PATH=\"\$HOME/.elan/bin:/usr/bin:/bin\" TMPDIR=\"\$PWD/.tmp\"; $cmd")
}

# LEAN_PIN: shell code, run first by in_sandbox_lean in the tree's root. It
# fixes every Lean tool (lean, lake, leanc) to the release lean/lean-toolchain
# pins, through ELAN_TOOLCHAIN, which overrides elan's lookup of the current
# folder and its parents, and its default (stable). Then no step depends on the
# folder it runs in. It stops unless the pin is a plain release name, lean and
# lake report that release, and elan resolves all three tools inside the
# toolchain lean reports (leanc reports only its clang version). The system
# gcc isn't covered (toy README, trusted list).
LEAN_PIN='
pin=$(cat lean/lean-toolchain)
case "$pin" in
  *[!a-z0-9/:.]*) echo "lean/lean-toolchain: not a plain release name: $pin"; exit 1 ;;
esac
printf %s "$pin" | grep -Eqx "leanprover/lean4:v[0-9]+[.][0-9]+[.][0-9]+" \
  || { echo "lean/lean-toolchain: not a plain release name: $pin"; exit 1; }
export ELAN_TOOLCHAIN="$pin"
v=${pin#leanprover/lean4:v}
case "$(lean --version)" in
  "Lean (version $v, "*) ;;
  *) echo "lean is not $pin: $(lean --version)"; exit 1 ;;
esac
case "$(lake --version)" in
  *"(Lean version $v)") ;;
  *) echo "lake is not $pin: $(lake --version)"; exit 1 ;;
esac
prefix=$(lean --print-prefix)
for tool in lean lake leanc; do
  [ "$(elan which $tool)" = "$prefix/bin/$tool" ] \
    || { echo "$tool is not from $prefix: $(elan which $tool)"; exit 1; }
done
'

# in_sandbox_lean PROFILE DIR COMMAND: in_sandbox, with LEAN_PIN run first, so
# COMMAND's Lean tools are the pinned release. DIR must hold lean/lean-toolchain.
# LEAN_ABORT_ON_PANIC=1 makes a panic in any Lean process (the compiler during a
# build included) end that process with an error, rather than print a message
# and go on; a compiler panic is how the reserved-name hole showed up
# (notes/writable-tree.md). The comparator already sets it for its own builds.
in_sandbox_lean() {
  in_sandbox "$1" "$2" "$LEAN_PIN
export LEAN_ABORT_ON_PANIC=1
$3"
}

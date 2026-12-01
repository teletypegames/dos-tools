# Shared by the dos-* commands: reading we.metadata.json's "dos" block, and the source
# conventions dos-build and dos-check compose their fixed commands from.
#
#   "dos": {
#     "folder": "WEDOS",                       the folder the program is installed as
#     "files": ["WEDOS.EXE", "WEDOS.CFG", "README.md", "LICENSE"],
#     "settings": ["WEDOS.CFG"],               in the release zip, never in a store update (the shelf's)
#     "store_name": "WEDOS Store",             INFO.INI name= in the FTP store (the WarpEngine writes it)
#     "store_description": "...",                INFO.INI description=
#     "win32_folder": "WEDOSW",                optional: the Win32 build, the same keys
#     "win32_files": [...], "win32_store_name": "...", "win32_store_description": "..."
#   }

say() { echo "[$DOS_STEP] $*"; }
die() { echo "[$DOS_STEP] error: $*" >&2; exit 1; }

META=we.metadata.json
if [ ! -f "$META" ] && [ -f metadata.json ]; then
  META=metadata.json
  say "warning: rename metadata.json to we.metadata.json"
fi
[ -f "$META" ] || die "no we.metadata.json in $(pwd)"

if [ -z "$(jq -r '.dos.folder // empty' "$META")" ]; then
  default_folder="$(jq -r '.name // empty' "$META" | tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9' | cut -c1-8)"
  [ -n "$default_folder" ] || die "$META has no dos.folder and no name to make one from"
  jq --arg folder "$default_folder" '.dos = ((.dos // {}) + {folder: $folder, files: [($folder + ".EXE"), "README.md"]})' \
    "$META" > "$META.tmp" && mv "$META.tmp" "$META"
  say "$META had no dos block: folder $default_folder with $default_folder.EXE and README.md"
fi

dos_key() { jq -r --arg k "$1" '.dos[$k] // empty | if type == "array" then .[] else . end' "$META"; }

# The folders a release has, as "target folder": dos, and win32 when there is one.
dos_targets() {
  folder="$(dos_key folder)"
  [ -n "$folder" ] || die "$META has no dos.folder"
  echo "dos $folder"
  win32="$(dos_key win32_folder)"
  [ -z "$win32" ] || echo "win32 $win32"
}

# A target's keys: dos.files for dos, dos.win32_files for win32.
dos_target_key() { if [ "$1" = dos ]; then dos_key "$2"; else dos_key "${1}_$2"; fi; }

# The .EXE files a target ships, from its files list.
dos_executables() { dos_target_key "$1" files | grep -i '\.exe$' || true; }

# ---------------------------------------------------------------------------------------
# The source conventions (see README.md, "Source conventions"). Paths are relative to
# SOURCE/.

SRC=SOURCE
MAX_PROGRAMS=4

# The programs to build: PROGRAMS, else every .EXE the metadata's file lists name, else
# the folder. One name a line, upper case.
dos_programs() {
  if [ -n "${PROGRAMS:-}" ]; then
    names="$PROGRAMS"
  else
    names="$(dos_key files; dos_key win32_files)"
    names="$(printf '%s\n' $names | grep -i '\.exe$' | sed 's/\.[Ee][Xx][Ee]$//' || true)"
    [ -n "$names" ] || names="$(dos_key folder)"
  fi
  printf '%s\n' $names | awk 'NF && !seen[$0]++'
}

# Checks the program names: 1 to MAX_PROGRAMS, each an 8.3 base name in upper case.
dos_check_programs() {
  count=0
  for p in $1; do
    count=$((count + 1))
    printf '%s' "$p" | grep -Eq '^[A-Z0-9_-]{1,8}$' || die "program name '$p' is not an upper-case 8.3 base name"
  done
  [ "$count" -ge 1 ] || die "no program to build"
  [ "$count" -le "$MAX_PROGRAMS" ] || die "$count programs: at most $MAX_PROGRAMS"
}

# A program's target: win32 when its name ends in W, else dos (real mode).
dos_program_target() { case "$1" in *W) echo win32 ;; *) echo dos ;; esac; }

# A program's entry: main_<name>.cpp (or .c), in lower case; main.cpp (or main.c) when it
# is the only program.
dos_program_entry() {
  lower="$(printf '%s' "$1" | tr 'A-Z' 'a-z')"
  for f in "main_$lower.cpp" "main_$lower.c"; do
    [ -f "$SRC/$f" ] && { echo "$f"; return; }
  done
  if [ "$2" = 1 ]; then
    for f in main.cpp main.c; do
      [ -f "$SRC/$f" ] && { echo "$f"; return; }
    done
  fi
  die "no entry for $1: SOURCE/main_$lower.cpp"
}

# The sources of the program's code, without the entries, for a target:
#   dos    everything but the win32/, host/ and test/ folders
#   win32  everything but the dos/, host/ and test/ folders
#   host   everything but the dos/, win32/ and watcom/ folders (test/ and host/ included)
# Never: build/, the folders with an upper-case name (vendored code, e.g. MTCP),
# lib/tools/, and the entries (main.c*, main_*.c*) in SOURCE/ itself.
dos_sources() {
  case "$1" in
    dos) skip='win32|host|test' ;;
    win32) skip='dos|host|test' ;;
    host) skip='dos|win32|watcom' ;;
  esac
  (cd "$SRC" && find . -type f \( -name '*.cpp' -o -name '*.c' \) | sed 's|^\./||' | LC_ALL=C sort) |
    grep -Ev '^(main|main_[^/]*)\.c(pp)?$' |
    grep -Ev '^(build|lib/tools)/' |
    grep -Ev "(^|/)($skip)/" |
    awk -F/ '{ for (i = 1; i < NF; i++) if ($i ~ /^[A-Z0-9_]*[A-Z][A-Z0-9_]*$/) next; print }' || true
}

# The C/C++ sources clang-format checks: every .c, .cpp and .h of SOURCE but build/,
# lib/ (DOSLIB, a subtree formatted in its own repo), any test/build/ and the folders with
# an upper-case name (vendored).
dos_format_sources() {
  (cd "$SRC" && find . -type f \( -name '*.cpp' -o -name '*.c' -o -name '*.h' \) | sed 's|^\./||' | LC_ALL=C sort) |
    grep -Ev '^(build|lib)/|(^|/)test/build/' |
    awk -F/ '{ for (i = 1; i < NF; i++) if ($i ~ /^[A-Z0-9_]*[A-Z][A-Z0-9_]*$/) next; print }' || true
}

# The style clang-format checks against: SOURCE/.clang-format, else SOURCE/lib/.clang-format
# (DOSLIB's), else the repo's .clang-format.
dos_format_style() {
  for f in "$SRC/.clang-format" "$SRC/lib/.clang-format" .clang-format; do
    if [ -f "$f" ]; then
      echo "$f"
      return
    fi
  done
}

# Open Watcom on the PATH (WATCOM, default /opt/watcom), its binaries for this machine.
dos_watcom() {
  export WATCOM="${WATCOM:-/opt/watcom}"
  case "$(uname -m)" in
    aarch64 | arm64) bins="arml64 binl64" ;;
    *) bins="binl64" ;;
  esac
  for b in $bins; do
    if [ -x "$WATCOM/$b/wpp" ]; then
      export PATH="$WATCOM/$b:$PATH"
      return
    fi
  done
  die "Open Watcom not found in $WATCOM"
}

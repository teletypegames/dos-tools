# dos-tools

CI tooling for the DOS programs of Teletype Games (Open Watcom + DOSBox), in the
same spirit as [c64-tools](../c64-tools): a program's repo holds a one-line
`platform: dos` marker and a `we.metadata.json`, and everything the pipeline runs
lives in the builder image.

- `.woodpecker.yaml` (written by New Game, not kept here) — the marker
  (`platform: dos`). The full pipeline (version → test →
  package → upload → publish → release) is served by the update server's
  Woodpecker configuration extension; preview it with
  `curl "https://teletypegames.org/build/config?platform=dos"`.
- `we.metadata.json` (written by New Game, not kept here) — catalog metadata plus
  the `dos` block that says what a release holds (below); `tags` holds the catalog's named tags
  (`{ "origin": "original", "content": "ai_assisted" }` on teletypegames.org; a tag left out keeps its catalog value).
- `hello/` and `warp-template.json` — the Hello World a new project starts from
  (*WarpEngine: New Game* in the toolbox copies `hello/hello.c` to `SOURCE/main.c`); it
  builds `<FOLDER>.EXE`, which prints `HELLO WORLD`.
- `example-claude.md` → `CLAUDE.md` and `example-assets-readme.md` → `assets_src/README.md`: a new game's graphics are `.aseprite` sources in `assets_src/` that WarpEngine Paint exports (`warpengine-paint`, the ttg plugin's `we-game-graphics` skill); never hand-written graphics data
- `example-makefile.make`, `example-tasks.json` — the `Makefile` and VS Code
  tasks a new project gets: the pipeline's steps (`build`, `check`, `test`) with
  the builder image's commands, and `run (DOSBox)`.
- `builder.Dockerfile` — the builder image,
  `git.teletypegames.org/build/dos-builder`, with the commands in `bin/`.

## Dev container

`warp-template.json` has a `devcontainer` key that the WarpEngine Toolbox reads
(an older toolbox ignores it): a new project gets `.devcontainer/` from
`example-devcontainer.json` and `example-devcontainer.Dockerfile` — the CI
builder image the host names (`{builderImage}`) plus git and a `dev` user —
so a computer with only Docker builds with the same toolchain as the pipeline.
The tasks of `example-devcontainer-tasks.json` are merged into
`.vscode/tasks.json`: `dev image` builds the container image, `play` builds the
game and plays it in the host's web runtime. The dev container adds `make` for the template's `Makefile`, whose targets are the pipeline's steps: `build` (`dos-check`, `dos-build`, then `dos-pack` into `dist/`, the zip `play` runs in EmulatorJS), `test` (`dos-test`, which no longer runs anything) and `run` (a local DOSBox — `run (DOSBox)` builds in the container and runs here).
The container editor gets its extensions from `example-devcontainer.json`: the WarpEngine Toolbox, Makefile Tools (its configure prompts off; the Toolbox tasks build) and the C/C++ extension for the Open Watcom sources. It also mounts the computer's Docker socket, with the Docker CLI in the image and `dev` in the socket's group, so the Toolbox lists, starts and restarts the local engine's containers from inside the container.
For an existing game repo, *WarpEngine: Add Dev Container* adds it and merges
the tasks, keeping yours.

## Makefile contract

The Makefile has the targets every WarpEngine template shares: `build`, `run`, `check` (local checks; the CI runs only the checks the marker turns on),
`clean`. `warp-engine check makefile` of the
[WarpEngine CLI](https://wiki.teletypegames.org/godoc/warp-engine-cli/latest/cmd/warp-engine/)
checks a project against it. `check` is `dos-check`; the web version is the release zip in the
host's EmulatorJS runtime, so there is no `web` target.

## Usage in a program's repo

1. Create `.woodpecker.yaml` with the line `platform: dos` (add `name:` when the
   software name differs from the repo name).
2. Create `we.metadata.json` with the catalog keys and the `dos` block (below).
3. Lay out `SOURCE/` by the [source conventions](#source-conventions): the commands
   compose every compiler call from it, and run no script of the repo.
4. In Woodpecker, the global `application_token` and `gitea_token` secrets do the
   catalog upload and the forge release. Nothing else: the FTP store is a WarpEngine
   shelf, which the engine fills from the catalog on every publish.

The version is the tag: `v1.2.3` releases 1.2.3. When `SOURCE/app/version.h` has a
`Version`, it has to match the tag.

## we.metadata.json: the `dos` block

```json
"dos": {
  "folder": "WEDOS",
  "files": ["WEDOS.EXE", "WEDOS.CFG", "README.md", "LICENSE"],
  "settings": ["WEDOS.CFG"],
  "store_name": "WEDOS Store",
  "store_description": "Installs, updates and removes DOS programs from this store.",
  "win32_folder": "WEDOSW",
  "win32_files": ["WEDOSW.EXE", "WEDOS.CFG", "README.md", "LICENSE"],
  "win32_store_name": "WEDOS Store for Windows",
  "win32_store_description": "WEDOS for Windows 95 and later."
}
```

| Key | |
|---|---|
| `folder` | the folder the program is installed as (DOS 8.3, upper case) |
| `files` | what goes into it, from the repo root; files are copied, so `.BAT` and `.CFG` keep their CRLF line ends |
| `settings` | files that are in the release zip but never in a store update, so an update keeps an installed program's configuration |
| `store_name`, `store_description` | the `INFO.INI` the WEDOS list shows |
| `win32_*` | the same for a Win32 build (optional) |

Without a `dos` block (a new project, whose `we.metadata.json` the toolbox writes) the
commands fill one in from the name: `hello-world` becomes the folder `HELLOWOR` with
`HELLOWOR.EXE` and `README.md`. Edit it in `we.metadata.json` once the program needs more.

## The commands

| Command | Step | What it does |
|---|---|---|
| `dos-check` | test | the code style (`FORMAT`) and the unit tests on the host (`TEST`), see below |
| `dos-build` | test | builds `PROGRAMS` with fixed Open Watcom calls, then every `.EXE` of the file lists must be there |
| `dos-test` | test | nothing: the end-to-end tests (DOSBox, Wine) are the repo's own scripts and run only locally; the command stays so that a pipeline calling it passes |
| `dos-pack` | package (tag) | `dist/<FOLDER>-<tag>.zip` and each `.EXE` alone in `dist/`, listed in `.release-assets` for the pipeline's release step |

## Source conventions

The pipeline runs only the image's commands: no script of the repo (`SOURCE/build.sh`,
`test/*.sh`, `run.py`, DOSLIB's `lib/tools/`) is run. The repo chooses only with these
environment variables (the engine passes them from the software's settings) and the
layout of `SOURCE/`.

| Variable | Values | Unset |
|---|---|---|
| `PROGRAMS` | 1–4 upper-case 8.3 base names, space separated (`TTGWIKI TTGWIKIW`) | every `.EXE` of `dos.files` and `dos.win32_files`, else `dos.folder` |
| `FORMAT` | `clang-format`, `none` | runs when there is a style file |
| `TEST` | `host`, `none` | runs when there is a `SOURCE/test/unit/*.cpp` |

Set to `clang-format` or `host`, a missing style file or test folder is an error.

**Programs** (`dos-build`). A program `NAME` is built into `NAME.EXE` in the repo root:

- its entry is `SOURCE/main_name.cpp` (the name in lower case; `.c` works too), or
  `SOURCE/main.cpp` / `main.c` when it is the only program;
- its target is a **Win32 console** program when the name ends in `W` (`TTGWIKIW`), else a
  **16-bit real-mode DOS** program in the large model (no DOS/4GW: none of the programs
  needs it);
- the entry is linked with a library of every other source of its target; the linker
  takes only the modules the program uses, so programs of different sources (`GMENUPRG`,
  `GMEDIT`) share one tree.

The sources of a target are every `.cpp` and `.c` under `SOURCE/`, except the entries
(`main*.c*` in `SOURCE/` itself), `build/`, `lib/tools/`, folders with an upper-case name
(vendored code), and these folders wherever they are:

| Folder | DOS | Win32 | host tests |
|---|---|---|---|
| `dos/` | yes | | |
| `win32/` | | yes | |
| `watcom/` (the Open Watcom C library, both targets) | yes | yes | |
| `host/`, `test/` | | | yes |

The compiler calls (`.c` with `wcc`/`wcc386`, `.cpp` with `wpp`/`wpp386`; the module name
cut to 24 characters):

| Target | Flags | Link |
|---|---|---|
| DOS | `-0 -ml -oh -ok -os -s -ei -zp2 -zm -we -zq -bt=dos` | `system dos option eliminate option stack=12288` |
| Win32 | `-bt=nt -3r -mf -oh -ok -os -s -ei -zp4 -zm -we -zq` | `system nt option eliminate`, `library wsock32` |

**mTCP.** A `SOURCE/MTCP` folder is [mTCP](http://www.brutman.com/mTCP/) as it is
vendored: its `TCPLIB` (`PACKET ARP ETH IP TCP TCPSOCKM UDP UTILS DNS TIMER TRACE` and
`IPASM.ASM`) goes into the DOS library, with `SOURCE/STACK.CFG` as its configuration
(`CFG_H`), and the program's `SOURCE/platform/dos/` sources get its headers (in any case:
mTCP includes `Eth.h` for `ETH.H`).

**Code style** (`dos-check`, `FORMAT`). `clang-format --dry-run -Werror` of the image
(the version in `/opt/dos-ci/versions`) over every `.c`, `.cpp` and `.h` of `SOURCE/`
but `lib/` (DOSLIB, formatted in its own repo), `build/`, `test/build/` and the
upper-case folders, with the style of `SOURCE/.clang-format`, else
`SOURCE/lib/.clang-format` (DOSLIB's), else the repo's `.clang-format`.

**Unit tests** (`dos-check`, `TEST`). One host program, `g++ -std=c++98 -Wall -Wextra
-Werror -pedantic -Wno-long-long`, of the host sources (the table above: everything but
`dos/`, `win32/`, `watcom/`, the entries and the vendored code; DOSLIB's
`lib/testing/host/test_main.cpp` is its `main`), run in `SOURCE/`.

Not in the pipeline: the layer check (`lib/tools/check_layers.py`), the end-to-end
tests (`SOURCE/test/run.sh`, `runw32.sh`, `run.py`) and the test builds
(`build.sh test`). They stay in the repos for local runs.

## Release

The pipeline turns `dist/<FOLDER>-<tag>.zip` into the catalog's `cartridge` asset and
the Win32 zip into `win_x86`, keeping the `dos` block in the uploaded metadata. The
engine's shared release step attaches the files of `.release-assets` to the forge
release, with `RELEASE_NOTES.md` as its text. The FTP store
(`ftp://ftp.teletypegames.org/APPS`), where WEDOS installs and updates from, is the
engine's `folders` shelf: from the zip and the `dos` block it writes each folder
without the settings, with an `INFO.INI` (name, description, version, platform `DOS` or
`WIN32`) and a `FILES.LST` (`crc32 size path`) that WEDOS checks downloads against.

Try it on a program locally:

```sh
docker run --rm -v "$PWD:/workspace" git.teletypegames.org/build/dos-builder:latest \
  sh -c 'dos-check && dos-build && TAG=v1.2.3 dos-pack'
```

## Builder image

Open Watcom v2, g++, clang-format, zip, jq and curl for the pipeline; DOSBox Staging (in
`/opt/dosbox-staging`, not on the `PATH`), Debian's DOSBox (on the `PATH`), Wine 32-bit and
Python with pyftpdlib for the repos' end-to-end tests run by hand in the dev container. The
versions are in `/opt/dos-ci/versions`:

```sh
docker build --platform linux/amd64 -f builder.Dockerfile \
  -t git.teletypegames.org/build/dos-builder:latest .
docker push git.teletypegames.org/build/dos-builder:latest
```

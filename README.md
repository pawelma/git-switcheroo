# git-switcheroo 🔀

**`git co my-branch` that actually lands on `my-branch` — even when it's checked out in another worktree.**

Running several AI agents (or just several tasks) in parallel `git worktree`s? Then you've seen this:

| Before | After |
|---|---|
| ![before: checkout fails, you test the wrong code](demo/before.gif) | ![after: your shell hops into the right worktree](demo/after.gif) |

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/pawelma/git-switcheroo/main/install.sh | sh
```

Open a new shell. That's it. Works in **fish**, **zsh** and **bash** (macOS & Linux).

The installer asks which of your commands it may take over — it finds your existing aliases for `checkout`/`switch` (like `co`, `sw`) and pre-selects them. Plain `git checkout` / `git switch` are offered too, but are never taken over unless you pick them. `git sr`, `git land` and `git lift` are always added; the short `git la` (for `land`) and `git li` / `git cow` (for `lift`) are offered but not pre-selected (`la` is a common alias for `log --all`). It also writes a starter `~/.gitswitcheroo` if you don't have one — see [Configuration](#configuration).

Run the same line again to update. Remove with:

```sh
curl -fsSL https://raw.githubusercontent.com/pawelma/git-switcheroo/main/install.sh | sh -s -- --uninstall
```

## Why

- **No more testing the wrong revision.** Every switch ends with one loud line: `✓ on feature-x` or `✗ … still on main`.
- **Branches live where they live.** If another worktree has the branch, your shell jumps there — same subdirectory, no copy-pasting paths.
- **Zero new habits.** Keep typing `git co`. Everything that isn't a plain branch switch (`-b`, files, SHAs, tags) is passed to git untouched.

## What happens when you `git co feature-x`

| Situation | Result |
|---|---|
| `feature-x` is checked out in another worktree | ↪ your shell `cd`s into that worktree (same subdirectory if it exists there) |
| You're already on it | ✓ already on feature-x |
| It's free | normal checkout, then verified: ✓ on feature-x (abc1234 Add login) |
| Checkout fails (dirty tree, conflicts…) | git's error, then ✗ checkout failed — still on main |
| Its worktree folder was deleted | ⚠ stale entry removed, then normal checkout |
| Its worktree folder was deleted but the worktree is locked | ✗ … git worktree unlock … first — nothing touched |
| The branch is your default branch (`main`/`master`) | pinned to the **main checkout**: checked out there, and you hop there — see below |
| You typed `master` but the default is `main` (or vice versa), and no local or remote branch has that name | ⚠ no master branch here — switching to main, the default branch, then all of the above |
| `git co -` | resolves your previous branch, then all of the above |
| `git co -b new`, `git co -- file`, `git co v1.2.0` … | plain git, untouched |

## What happens when you `git land`

`git land` inside a worktree lands its branch; `git land feature-x` works from anywhere in the repo.

| Situation | Result |
|---|---|
| `feature-x` is checked out in a linked worktree | its uncommitted changes (staged, unstaged, untracked) move with it, it's checked out in the main checkout, the worktree is removed, and your shell `cd`s there (same subdirectory if it exists) |
| The main checkout has uncommitted changes to tracked files | ✗ … has uncommitted changes — clean it up first — nothing touched, so you decide what happens to them |
| The main checkout has untracked files | left where they are — unless one has the same path as a file `feature-x` or the carried changes bring in: ✗ untracked files … clash with feature-x, listing just those, nothing touched |
| The main checkout is already on it | ✓ already on feature-x (and you hop there) |
| It's in no worktree | checked out in the main checkout, and you hop there |
| Its worktree is locked | ✗ … git worktree unlock … first — nothing touched |
| No shell wrapper (a script, an agent, a shell opened before installing) and you're inside that worktree | ✗ no shell wrapper to move you out of … — cd … && git land feature-x — nothing touched, so your shell never ends up in a deleted folder |
| The checkout or carrying the changes fails | everything goes back to the worktree, or you're told which stash holds the changes; the worktree is only removed once the branch and its changes are safely in the main checkout |

## What happens when you `git lift feature-y`

`git lift` is the opposite of `git land`: it gives a branch its own sibling worktree and drops you there, without touching the files in your main checkout. Run it from anywhere in the repo.

| Situation | Result |
|---|---|
| `feature-y` is free (local branch) | a worktree is created at `../shop-feature-y` (by default, see `newWorktreePath`), your gitignored `.env` and `.tool-versions` are copied in, any hooks run, then ✓ lifted feature-y to … and ↪ your shell `cd`s there |
| `feature-y` only exists on one remote | a local branch tracking it is created in the new worktree, then as above |
| `feature-y` is already checked out in a worktree | ↪ feature-y lives in … — hopping (nothing created) |
| Its worktree folder was deleted | ⚠ stale entry removed, then a new worktree as above |
| Its worktree folder was deleted but the worktree is locked | ✗ … git worktree unlock … first — nothing touched |
| `feature-y` is checked out in the main checkout | ✗ … can't lift it |
| No such local or remote branch | ✗ no branch feature-y |
| The branch exists on several remotes | ✗ … exists on several remotes — create it locally first |
| The target folder already exists | ✗ … already exists — nothing touched |
| A file copy or a hook fails | ⚠ could not copy … / hook … failed — the worktree is kept, you still hop there, and the exit code is 1 |
| No shell wrapper (a script, an agent, a shell opened before installing) | the worktree is created, then ⚠ no shell wrapper to hop — cd … (exit 0) |
| `~/.gitswitcheroo` can't be parsed, or `newWorktreePath` has no `{branch}` or an unknown placeholder | ✗ … — nothing touched |

## Scenarios

**Reviewing what an agent built.** Agent A works in `../shop-agent-login` on `feature-login`. From your main checkout, `git co feature-login` drops you into `../shop-agent-login` — you're looking at the agent's actual files, not a stale copy.

**Going back.** From inside an agent worktree, `git co main` hops you back to the main checkout.

**Main stays home (pinning).** An agent checked out `main` in its worktree? `git co main` detaches it there (its files and uncommitted changes stay put; commits it makes afterwards land on a detached HEAD, not on `main`), checks out `main` in your main checkout and hops you there. From any linked worktree, `git co main` lands in the main checkout too. If that checkout fails (e.g. local changes in the way), the agent's worktree gets `main` back and you stay where you are. The default branch is `origin/HEAD`, falling back to `main`, then `master`; bare-repo setups have no main checkout and are left alone.

**Testing what an agent built.** The agent finished `feature-x` in its worktree, but trying it out needs the slow setup (dependencies, `.env`, database) that only your main checkout has. `git land` from the worktree moves `feature-x` and its uncommitted work into the main checkout, removes the worktree and drops you there; point the agent at the main checkout to keep going. The worktree's gitignored files (its own `node_modules`, `.env`…) go with it — the main checkout keeps its own.

**Looking at other work while an agent uses the main checkout.** An agent is busy in your main checkout and you want to look at or test `feature-y` without disturbing its files. `git lift feature-y` creates `../shop-feature-y` next to the repo, copies your `.env` and `.tool-versions` into it, runs your `newWorktreeHook` (say, `bun install --frozen-lockfile`) and drops you there. Poke around, run it, and when you're done `cd` out and `git worktree remove ../shop-feature-y` (from anywhere in the repo). Only `git land feature-y` once the agent is finished with the main checkout and you actually want the branch there — it switches the main checkout's files.

**Deep in a subdirectory.** In `app/models`? You land in `app/models` of the other worktree.

**Agent cleaned up its folder.** `rm -rf`'d worktrees leave stale entries that make git refuse the branch forever. switcheroo removes just that entry (never `git worktree prune`, which would touch other agents' worktrees) and checks out.

**Scripts and AI agents.** The wrapper only exists in *interactive* shells, so agents and scripts calling `git co` get plain git. If something runs `git sr` without the wrapper, it can't move the shell — so it stops with `✗ feature-x is checked out at … — cd there` and exit code 2 instead of pretending.

## Configuration

Optional. `git lift` reads `~/.gitswitcheroo` (git-config syntax, `[switcheroo]` section). The installer writes this starter file if it's missing and never overwrites it; uninstalling leaves it alone.

```ini
[switcheroo]
	# where git lift puts worktrees; relative paths are relative to the main checkout
	newWorktreePath = ../{repo}-{branch}
	# gitignored files copied from the main checkout (matched against the file name)
	newWorktreeCopy = .env
	newWorktreeCopy = .env.*
	newWorktreeCopy = *.env
	newWorktreeCopy = .tool-versions
	# run in the new worktree after creation and copying
	# newWorktreeHook = bun install --frozen-lockfile
```

- **`newWorktreePath`** (default `../{repo}-{branch}`). `{repo}` is the folder name of the main checkout, `{branch}` is the branch name with `/` turned into `-`. Relative paths start from the main checkout; `~/` means your home directory. It must contain `{branch}`, or every lift would collide.
- **`newWorktreeCopy`** (repeatable). Glob patterns matched against the file names of *gitignored* files in the main checkout; matches are copied to the same relative path in the new worktree, never overwriting anything. Setting any `newWorktreeCopy` replaces all four defaults, so list the ones you still want; a single empty `newWorktreeCopy =` copies nothing. `node_modules` and nested repos or worktrees are skipped.
- **`newWorktreeHook`** (repeatable). Commands run with `sh -c` inside the new worktree, in order, after copying. They see `SWITCHEROO_BRANCH`, `SWITCHEROO_WORKTREE` (the new worktree) and `SWITCHEROO_MAIN` (the main checkout).

Exit codes for `git lift`: `0` on success (including when there's no shell wrapper to hop with); `1` if a copy or a hook failed — the worktree is kept and you still hop there — or if the lift was refused (the table above); `64` for a usage error; `128` outside a git work tree.

## How it works

A program can't change its parent shell's directory, so switcheroo has two parts:

1. `git-switcheroo` — a small POSIX `sh` script that decides what to do and, for a hop, writes the target directory to a temp file.
2. A tiny `git` function for your shell (fish, or bash/zsh) that hands selected commands to it and `cd`s to whatever it wrote. Everything else goes straight to `command git`.

Installed files:

```
~/.local/bin/git-switcheroo
~/.config/fish/conf.d/git-switcheroo.fish
~/.config/git-switcheroo/git-switcheroo.sh   (sourced from ~/.bashrc / ~/.zshrc)
~/.config/git-switcheroo/config              (commands you picked)
~/.gitswitcheroo                             (git lift settings; only if missing, kept on uninstall)
git config --global alias.sr '!git-switcheroo sr'
git config --global alias.land '!git-switcheroo land'
git config --global alias.lift '!git-switcheroo lift'
git config --global alias.la '!git-switcheroo land'      (only if you picked la)
git config --global alias.li '!git-switcheroo lift'      (only if you picked li)
git config --global alias.cow '!git-switcheroo lift'     (only if you picked cow)
```

`XDG_BIN_HOME`, `XDG_CONFIG_HOME` and `ZDOTDIR` are respected. On macOS, bash login shells read `~/.bash_profile` — make sure it sources `~/.bashrc`.

## FAQ

**Will it break my existing `co` alias?** No. Your aliases are never modified; the shell function intercepts `git co` before git sees it. In shells without the function, your alias works as before.

**Why is `la` opt-in?** Many people already use `git la` for `git log --all`. If you have an `la` alias, the installer leaves it alone.

**Why are `li` and `cow` opt-in?** Same reason as `la`: short aliases are often taken already, so the installer leaves them alone unless you pick them. `git lift` itself is always there.

**Why `sr` and not `sw`?** `sr` (switcheroo) doesn't clash with common aliases. It behaves like `git switch` for anything that isn't a plain branch name.

**Non-interactive install?** `SWITCHEROO_COMMANDS="co sw" sh install.sh` skips the prompt. `SWITCHEROO_REF=<tag>` pins a version.

**Can I turn off default-branch pinning?** `git config --global switcheroo.pinDefaultBranch false` (or drop `--global` for one repo). `git co main` then hops to whichever worktree has it, like any other branch.

**Colors?** Only on a terminal; `NO_COLOR=1` turns them off.

## A short history

It started with a few AI agents, each in its own worktree of the same repo. Switching to review their work, `git checkout feature-x` would print `fatal: 'feature-x' is already used by worktree at …` — a line that's easy to scroll past when you're busy. The next step was manual testing… of `main`. Time lost, tokens burned explaining "bugs" that weren't there. git-switcheroo makes that failure impossible to miss, and in the common case makes it not a failure at all.

## Development

```sh
brew install bats-core shellcheck fish vhs   # or your package manager
bats test/                                   # full suite
vhs demo/before.tape && vhs demo/after.tape  # re-render the GIFs
```

CI runs the suite on Linux and macOS on every push.

## License

MIT

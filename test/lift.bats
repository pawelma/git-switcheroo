load test_helper

setup() {
  setup_sandbox
  make_repo
  CD_FILE="$TEST_ROOT/cd-target"
  : >"$CD_FILE"
}

lift() {
  run env SWITCHEROO_CD_FILE="$CD_FILE" git-switcheroo lift "$@"
}

worktree_count() {
  git -C "$REPO" worktree list | wc -l
}

set_lift_config() {
  git config -f "$HOME/.gitswitcheroo" switcheroo.newWorktreePath "$1"
}

@test "lifts a local branch into a sibling worktree" {
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ -d "$TEST_ROOT/repo-feature" ]
  [ "$(git -C "$TEST_ROOT/repo-feature" symbolic-ref --short HEAD)" = "feature" ]
  [ "$(cat "$CD_FILE")" = "$TEST_ROOT/repo-feature" ]
  assert_output_contains "✓ lifted feature to $TEST_ROOT/repo-feature"
  [ "$(git -C "$REPO" symbolic-ref --short HEAD)" = "main" ]
}

@test "slashes in the branch become dashes in the folder name" {
  git branch feature/login
  lift feature/login
  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_ROOT/repo-feature-login" symbolic-ref --short HEAD)" = "feature/login" ]
}

@test "keeps the subdirectory when lifting from a linked worktree" {
  add_worktree other
  git branch feature
  cd "$WT/app/models"
  lift feature
  [ "$status" -eq 0 ]
  [ -d "$TEST_ROOT/repo-feature" ]
  [ "$(cat "$CD_FILE")" = "$TEST_ROOT/repo-feature/app/models" ]
}

@test "creates a tracking branch from the only remote" {
  git -C "$REPO" branch remote-only
  git clone -q "$REPO" "$TEST_ROOT/clone"
  cd "$TEST_ROOT/clone"
  lift remote-only
  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_ROOT/clone-remote-only" symbolic-ref --short HEAD)" = "remote-only" ]
  [ "$(git -C "$TEST_ROOT/clone-remote-only" rev-parse --abbrev-ref remote-only@{upstream})" = "origin/remote-only" ]
}

@test "refuses HEAD in a clone" {
  git clone -q "$REPO" "$TEST_ROOT/clone"
  cd "$TEST_ROOT/clone"
  lift HEAD
  [ "$status" -eq 1 ]
  assert_output_contains "no branch HEAD"
  [ ! -e "$TEST_ROOT/clone-HEAD" ]
}

@test "refuses a branch on several remotes" {
  git -C "$REPO" branch x
  git clone -q "$REPO" "$TEST_ROOT/clone"
  cd "$TEST_ROOT/clone"
  git remote add upstream "$REPO"
  git fetch -q upstream
  lift x
  [ "$status" -eq 1 ]
  assert_output_contains "x exists on several remotes — create it locally first"
  [ ! -e "$TEST_ROOT/clone-x" ]
  ! git show-ref --verify --quiet refs/heads/x
  [ "$(git worktree list | wc -l)" -eq 1 ]
}

@test "hops to the worktree that already has the branch" {
  add_worktree feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$CD_FILE")" = "$WT" ]
  assert_output_contains "feature lives in $WT"
  [ "$(worktree_count)" -eq 2 ]
}

@test "refuses a branch checked out in the main checkout" {
  lift main
  [ "$status" -eq 1 ]
  assert_output_contains "main is checked out in the main checkout $REPO"
  [ "$(worktree_count)" -eq 1 ]
  [ ! -s "$CD_FILE" ]
}

@test "refuses an unknown branch" {
  lift nope
  [ "$status" -eq 1 ]
  assert_output_contains "no branch nope"
}

@test "refuses when the target path exists" {
  git branch feature
  mkdir "$TEST_ROOT/repo-feature"
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "$TEST_ROOT/repo-feature already exists"
  git show-ref --verify --quiet refs/heads/feature
  [ "$(worktree_count)" -eq 1 ]
}

@test "removes a stale worktree entry then lifts" {
  add_worktree feature
  rm -rf "$WT"
  lift feature
  [ "$status" -eq 0 ]
  assert_output_contains "is gone — removing stale entry"
  [ -d "$TEST_ROOT/repo-feature" ]
}

@test "refuses a locked stale worktree" {
  add_worktree feature
  git worktree lock "$WT"
  rm -rf "$WT"
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "git worktree unlock"
}

@test "uses newWorktreePath from ~/.gitswitcheroo" {
  git branch feature
  set_lift_config '../trees/{repo}/{branch}'
  lift feature
  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_ROOT/trees/repo/feature" symbolic-ref --short HEAD)" = "feature" ]
}

@test "expands ~ and accepts absolute paths in newWorktreePath" {
  git branch feature
  set_lift_config '~/wt/{branch}'
  lift feature
  [ "$status" -eq 0 ]
  [ -d "$HOME/wt/feature" ]
  git worktree remove "$HOME/wt/feature"
  set_lift_config "$TEST_ROOT/abs/{branch}"
  lift feature
  [ "$status" -eq 0 ]
  [ -d "$TEST_ROOT/abs/feature" ]
}

@test "refuses newWorktreePath without {branch}" {
  git branch feature
  set_lift_config '../fixed'
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "{branch}"
  [ ! -e "$TEST_ROOT/fixed" ]
  [ "$(worktree_count)" -eq 1 ]
}

@test "refuses an unknown placeholder" {
  git branch feature
  set_lift_config '../{repo}-{nope}-{branch}'
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "{nope}"
  [ "$(worktree_count)" -eq 1 ]
}

@test "a bad newWorktreePath leaves a stale entry alone" {
  add_worktree feature
  rm -rf "$WT"
  set_lift_config '../{repo}-{nope}-{branch}'
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "{nope}"
  refute_output_contains "removing stale entry"
  git -C "$REPO" worktree list --porcelain | grep -qFx "worktree $WT"
}

@test "refuses an unparseable ~/.gitswitcheroo" {
  git branch feature
  printf '[switcheroo\n' >"$HOME/.gitswitcheroo"
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "$HOME/.gitswitcheroo"
  [ ! -e "$TEST_ROOT/repo-feature" ]
}

@test "without a shell wrapper prints where to cd" {
  git branch feature
  run git-switcheroo lift feature
  [ "$status" -eq 0 ]
  [ -d "$TEST_ROOT/repo-feature" ]
  assert_output_contains "no shell wrapper to hop — cd $TEST_ROOT/repo-feature"
  add_worktree other
  run git-switcheroo lift other
  [ "$status" -eq 0 ]
  assert_output_contains "cd $WT"
}

@test "works through a lift alias" {
  git branch feature
  git config --global alias.li '!git-switcheroo lift'
  run env SWITCHEROO_CD_FILE="$CD_FILE" git-switcheroo li feature
  [ "$status" -eq 0 ]
  [ -d "$TEST_ROOT/repo-feature" ]
}

@test "usage with no or two arguments" {
  lift
  [ "$status" -eq 64 ]
  assert_output_contains "usage: git lift <branch>"
  lift a b
  [ "$status" -eq 64 ]
  assert_output_contains "usage: git lift <branch>"
}

@test "refuses in a bare repository" {
  git clone -q --bare "$REPO" "$TEST_ROOT/bare.git"
  git -C "$TEST_ROOT/bare.git" worktree add -q "$TEST_ROOT/bare-wt" main
  git -C "$TEST_ROOT/bare.git" branch feature
  cd "$TEST_ROOT/bare-wt"
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "bare repository"
}

commit_ignore() {
  printf '%s\n' "$@" >"$REPO/.gitignore"
  git -C "$REPO" add .gitignore
  git -C "$REPO" commit -qm "Ignore $*"
}

@test "copies default local files" {
  commit_ignore .env .env.local .overmind.env .tool-versions notes.txt
  for f in .env .env.local .overmind.env .tool-versions notes.txt; do echo "$f body" >"$REPO/$f"; done
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  for f in .env .env.local .overmind.env .tool-versions; do
    [ "$(cat "$TEST_ROOT/repo-feature/$f")" = "$f body" ]
  done
  [ ! -e "$TEST_ROOT/repo-feature/notes.txt" ]
  assert_output_contains "copied .env"
}

@test "copies matches inside ignored directories" {
  commit_ignore config/
  mkdir "$REPO/config"
  echo x >"$REPO/config/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/config/.env")" = x ]
}

@test "copies matches in tracked subdirectories" {
  commit_ignore .env
  echo x >"$REPO/app/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/app/.env")" = x ]
}

@test "skips node_modules" {
  commit_ignore node_modules/
  mkdir -p "$REPO/node_modules/pkg"
  echo x >"$REPO/node_modules/pkg/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_ROOT/repo-feature/node_modules" ]
}

@test "skips nested worktrees and repos" {
  commit_ignore .claude/
  git worktree add -q "$REPO/.claude/worktrees/agent" -b agent
  echo x >"$REPO/.claude/worktrees/agent/.env"
  echo y >"$REPO/.claude/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/.claude/.env")" = y ]
  [ ! -e "$TEST_ROOT/repo-feature/.claude/worktrees" ]
}

@test "copies paths with spaces" {
  commit_ignore .env
  mkdir "$REPO/my dir"
  echo x >"$REPO/my dir/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/my dir/.env")" = x ]
}

@test "copies from the main checkout when run from a linked worktree" {
  commit_ignore .env
  echo x >"$REPO/.env"
  add_worktree other
  git branch feature
  cd "$WT"
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/.env")" = x ]
}

stub_counting() {
  local real
  mkdir -p "$TEST_ROOT/stubs"
  for cmd in "$@"; do
    real=$(type -P "$cmd")
    printf '#!/bin/sh\necho %s >>"%s"\nexec %s "$@"\n' "$cmd" "$TEST_ROOT/calls" "$real" >"$TEST_ROOT/stubs/$cmd"
    chmod +x "$TEST_ROOT/stubs/$cmd"
  done
  : >"$TEST_ROOT/calls"
}

@test "copy enumeration does not start a process per ignored file" {
  commit_ignore vendor/ '*.log'
  mkdir -p "$REPO/vendor/lib"
  for i in $(seq 1 300); do
    : >"$REPO/vendor/lib/f$i.rb"
    : >"$REPO/app/f$i.log"
  done
  echo x >"$REPO/vendor/lib/.env"
  git branch feature
  stub_counting basename dirname test
  PATH="$TEST_ROOT/stubs:$PATH" lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/vendor/lib/.env")" = x ]
  [ "$(wc -l <"$TEST_ROOT/calls")" -lt 20 ]
}

@test "newWorktreeCopy replaces the defaults" {
  commit_ignore .env db.local
  echo x >"$REPO/.env"
  echo y >"$REPO/db.local"
  git config -f "$HOME/.gitswitcheroo" switcheroo.newWorktreeCopy '*.local'
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/db.local")" = y ]
  [ ! -e "$TEST_ROOT/repo-feature/.env" ]
}

@test "an empty newWorktreeCopy copies nothing" {
  commit_ignore .env
  echo x >"$REPO/.env"
  printf '[switcheroo]\n\tnewWorktreeCopy =\n' >"$HOME/.gitswitcheroo"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_ROOT/repo-feature/.env" ]
}

@test "keeps the file mode" {
  commit_ignore .env
  echo x >"$REPO/.env"
  chmod 600 "$REPO/.env"
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(ls -l "$TEST_ROOT/repo-feature/.env" | cut -c1-10)" = "-rw-------" ]
}

@test "a failed copy warns, keeps the worktree, exits 1, still hops" {
  [ "$(id -u)" -ne 0 ] || skip "root can read anything"
  commit_ignore .env
  echo x >"$REPO/.env"
  chmod 000 "$REPO/.env"
  git branch feature
  lift feature
  chmod 600 "$REPO/.env"
  [ "$status" -eq 1 ]
  assert_output_contains "could not copy .env"
  [ -d "$TEST_ROOT/repo-feature" ]
  [ "$(cat "$CD_FILE")" = "$TEST_ROOT/repo-feature" ]
}

add_hook() {
  git config -f "$HOME/.gitswitcheroo" --add switcheroo.newWorktreeHook "$1"
}

@test "runs hooks in the new worktree with switcheroo env" {
  add_hook 'pwd > hook.out; echo "$SWITCHEROO_BRANCH $SWITCHEROO_WORKTREE $SWITCHEROO_MAIN" >> hook.out'
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$TEST_ROOT/repo-feature/hook.out")" = "$TEST_ROOT/repo-feature" ]
  [ "$(sed -n 2p "$TEST_ROOT/repo-feature/hook.out")" = "feature $TEST_ROOT/repo-feature $REPO" ]
}

@test "runs hooks in file order after copying" {
  commit_ignore .env
  echo x >"$REPO/.env"
  add_hook 'test -f .env && echo one >> order'
  add_hook 'echo two >> order'
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/order")" = "$(printf 'one\ntwo')" ]
}

@test "a failing hook warns, runs the rest, exits 1, still hops" {
  add_hook 'exit 3'
  add_hook 'touch second'
  git branch feature
  lift feature
  [ "$status" -eq 1 ]
  assert_output_contains "failed (exit 3)"
  [ -e "$TEST_ROOT/repo-feature/second" ]
  [ "$(cat "$CD_FILE")" = "$TEST_ROOT/repo-feature" ]
}

@test "hook stdout does not reach the cd file" {
  add_hook 'echo noise'
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$CD_FILE")" = "$TEST_ROOT/repo-feature" ]
  assert_output_contains "noise"
  git worktree remove "$TEST_ROOT/repo-feature"
  run env SWITCHEROO_CD_FILE="$CD_FILE" sh -c 'git-switcheroo lift feature 2>/dev/null'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "copies and runs hooks without a usable TMPDIR" {
  commit_ignore .env
  echo x >"$REPO/.env"
  add_hook 'touch ran'
  git branch feature
  run env SWITCHEROO_CD_FILE="$CD_FILE" TMPDIR="$TEST_ROOT/missing" git-switcheroo lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/.env")" = x ]
  [ -e "$TEST_ROOT/repo-feature/ran" ]
}

@test "hooks do not see the cd file" {
  add_hook 'echo "${SWITCHEROO_CD_FILE-unset}" > cdvar'
  git branch feature
  lift feature
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_ROOT/repo-feature/cdvar")" = unset ]
}

@test "no hooks when the worktree already existed" {
  add_worktree feature
  add_hook 'touch ran'
  lift feature
  [ "$status" -eq 0 ]
  [ ! -e "$WT/ran" ]
}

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

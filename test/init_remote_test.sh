# shellcheck shell=bash
# /clip reads <inbox>/latest. With CLIPPUSH_DIR set, the installed command has to
# look there — otherwise it reads a stale ~/.clippush, or nothing.

# Runs a listing command the way the agent would: in the server's login shell
# (zsh with CLIPPUSH_TEST_REMOTE_SHELL=zsh), with /var/tmp kept in the sandbox.
run_clip_listing() {
  local cmd="${1//\/var\/tmp\//$CLIPPUSH_TEST_VARTMP/}"
  (cd "$REMOTE" && HOME="$REMOTE" "${CLIPPUSH_TEST_REMOTE_SHELL:-bash}" -c "$cmd") > "$SANDBOX/listing" 2>&1
}

run_installed_clip_listing() {
  local cmd
  cmd="$(sed -n 's/.*`\(sh -c [^`]*\)`.*/\1/p' "$REMOTE/.claude/commands/clip.md")"
  [ -n "$cmd" ] || fail "installed /clip has no listing command"
  # The optional share inbox may not exist; check the listing's contents.
  run_clip_listing "$cmd" || true
}

test_init_remote_points_clip_at_an_absolute_CLIPPUSH_DIR() {
  mkdir -p "$SANDBOX/inbox/latest"
  touch "$SANDBOX/inbox/latest/fresh.txt"
  CLIPPUSH_DIR="$SANDBOX/inbox" clippush --init-remote
  assert_status 0
  md="$REMOTE/.claude/commands/clip.md"
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
  assert_not_contains "$md" "~/.clippush"
}

test_init_remote_resolves_a_relative_CLIPPUSH_DIR() {
  mkdir -p "$REMOTE/inbox/latest"
  touch "$REMOTE/inbox/latest/fresh.txt"
  CLIPPUSH_DIR=inbox clippush --init-remote
  assert_status 0
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
}

test_clip_reads_the_batch_clippush_just_pushed() {
  mkdir -p "$REMOTE/.clippush/20200101-000000"
  ln -s "$REMOTE/.clippush/20200101-000000" "$REMOTE/.clippush/latest"   # stale default inbox
  clip_files "$(mkfile fresh.txt)"
  CLIPPUSH_DIR='inbox with spaces' clippush
  assert_status 0
  CLIPPUSH_DIR='inbox with spaces' clippush --init-remote
  assert_status 0
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
}

test_init_remote_takes_special_characters_in_CLIPPUSH_DIR_literally() {
  special='a&b\n'
  mkdir -p "$REMOTE/$special/latest"
  touch "$REMOTE/$special/latest/fresh.txt"
  CLIPPUSH_DIR="$special" clippush --init-remote
  assert_status 0
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
}

test_clip_listing_works_when_the_server_login_shell_is_zsh() {
  command -v zsh >/dev/null || fail "zsh is required for this test (macOS ships it)"
  export CLIPPUSH_TEST_REMOTE_SHELL=zsh
  mkdir -p "$REMOTE/.clippush/latest"
  touch "$REMOTE/.clippush/latest/fresh.txt"
  clippush --init-remote
  assert_status 0
  # Nobody has pushed with --share, so /var/tmp/clippush-*/latest/ matches
  # nothing. zsh aborts the whole command on that glob before ls runs:
  run_clip_listing 'ls -laR ~/.clippush/latest/ /var/tmp/clippush-*/latest/ 2>/dev/null' &&
    fail "old listing should fail under zsh"
  assert_contains "$SANDBOX/listing" 'no matches found'
  assert_not_contains "$SANDBOX/listing" 'fresh.txt'
  # The installed command globs inside sh -c, so the default inbox is listed.
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
  assert_not_contains "$SANDBOX/listing" 'no matches found'
  # And a share inbox, once there is one, is listed too.
  mkdir -p "$CLIPPUSH_TEST_VARTMP/clippush-someone/latest"
  touch "$CLIPPUSH_TEST_VARTMP/clippush-someone/latest/shared.txt"
  run_installed_clip_listing
  assert_contains "$SANDBOX/listing" 'fresh.txt'
  assert_contains "$SANDBOX/listing" 'shared.txt'
}

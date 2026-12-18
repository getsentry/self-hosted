#!/usr/bin/env bash

source _unit-test/_test_setup.sh

FILES_DIR="$_SANDBOX/data/files"
REPLAYS_DIR="$_SANDBOX/data/replays"
RECORDING="90/42/0123456789abcdef0123456789abcdef"
SECOND_RECORDING="90/42/fedcba9876543210fedcba9876543210"
BLOB="ab/cdef/0123456789abcdefghijklmnop"
NOT_A_RECORDING="90/42/not-a-replay-id"

# Runs the migration script on the host instead of in the `web` container, with
# `/data/files` and `/data/replays` pointed at the test directories.
fake_dcr() {
  local env_var=""
  while [[ $# -gt 0 ]]; do
    if [[ "$1" == "-e" ]]; then
      env_var="$2"
    fi
    shift
  done
  env "$env_var" python3 install/migrate-replay-storage.py "$FILES_DIR" "$REPLAYS_DIR"
}
dcr=fake_dcr

fail() {
  echo "$1"
  exit 1
}

# Sets up an install upgraded from before replay storage was configured, with one
# recording and one regular file blob in the default filestore.
reset_state() {
  local filestore_backend="$1"
  rm -rf "$_SANDBOX/data" "$SENTRY_CONFIG_YML"
  source install/ensure-files-from-examples.sh
  sed -i "/^replay.storage.backend/,/location: '\/data\/replays'/d" "$SENTRY_CONFIG_YML"
  sed -i "s/^filestore.backend: 'filesystem'$/filestore.backend: '$filestore_backend'/" "$SENTRY_CONFIG_YML"

  mkdir -p "$FILES_DIR/$RECORDING" "$FILES_DIR/$(dirname $BLOB)" "$FILES_DIR/$NOT_A_RECORDING"
  echo segment >"$FILES_DIR/$RECORDING/0"
  touch -d "100 days ago" "$FILES_DIR/$RECORDING/0"
  echo blob >"$FILES_DIR/$BLOB"
}

replay_config_count() {
  grep -c "^replay.storage.backend" "$SENTRY_CONFIG_YML" || true
}

echo "Test 1 (upgrade with a local filestore)"
reset_state filesystem
export APPLY_AUTOMATIC_CONFIG_UPDATES=1
source install/migrate-replay-storage.sh

test "$(replay_config_count)" == 1 || fail "replay storage config was not added once"
test -f "$REPLAYS_DIR/$RECORDING/0" || fail "recording was not moved"
test ! -e "$FILES_DIR/$RECORDING" || fail "recording was left in the filestore"
test "$(find "$REPLAYS_DIR/$RECORDING/0" -mtime +99)" || fail "recording mtime was not kept"
test -f "$FILES_DIR/$BLOB" || fail "file blob was moved"
test -d "$FILES_DIR/$NOT_A_RECORDING" || fail "non-recording directory was moved"

echo "Test 2 (rerun finishes an interrupted move)"
mkdir -p "$FILES_DIR/$SECOND_RECORDING" "$FILES_DIR/$RECORDING"
echo segment >"$FILES_DIR/$SECOND_RECORDING/0"
echo duplicate >"$FILES_DIR/$RECORDING/0"
source install/migrate-replay-storage.sh

test "$(replay_config_count)" == 1 || fail "replay storage config was added again"
test -f "$REPLAYS_DIR/$SECOND_RECORDING/0" || fail "recording was not moved on rerun"
test "$(cat "$REPLAYS_DIR/$RECORDING/0")" == segment || fail "moved recording was overwritten"
test -f "$FILES_DIR/$RECORDING/0" || fail "recording already in the target was removed"

echo "Test 3 (upgrade with an S3 filestore)"
reset_state s3
source install/migrate-replay-storage.sh

test "$(replay_config_count)" == 0 || fail "replay storage config was added"
test -f "$FILES_DIR/$RECORDING/0" || fail "recording was moved"
test -d "$REPLAYS_DIR" || fail "replays directory was not created"

echo "Test 4 (upgrade that declines automatic config updates)"
reset_state filesystem
export APPLY_AUTOMATIC_CONFIG_UPDATES=0
source install/migrate-replay-storage.sh

test "$(replay_config_count)" == 0 || fail "replay storage config was added"
test -f "$FILES_DIR/$RECORDING/0" || fail "recording was moved"

echo "Test 5 (upgrade with prompt input unavailable)"
reset_state filesystem
if output=$(
  APPLY_AUTOMATIC_CONFIG_UPDATES=""
  source install/migrate-replay-storage.sh </dev/null
); then
  fail "migrate-replay-storage.sh did not fail when prompt input is unavailable"
fi
grep -q "Unable to read a response" <<<"$output" || fail "missing prompt input was not explained"
test "$(replay_config_count)" == 0 || fail "replay storage config was added"
test -f "$FILES_DIR/$RECORDING/0" || fail "recording was moved"

echo "Test 6 (fresh install)"
rm -rf "$_SANDBOX/data" "$SENTRY_CONFIG_YML"
source install/ensure-files-from-examples.sh
source install/migrate-replay-storage.sh

test "$(replay_config_count)" == 1 || fail "replay storage config was changed"
test -d "$REPLAYS_DIR" || fail "replays directory was not created"

rm -rf "$_SANDBOX/data" "$SENTRY_CONFIG_YML"
report_success

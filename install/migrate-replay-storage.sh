echo "${_group}Migrating Session Replay recordings storage ..."

# Session Replay recordings used to go to the default filestore (`/data/files`) because
# `replay.storage.backend` was not set. Sentry writes them straight to storage, without
# `File` rows, so nothing ever deleted them there and they piled up forever.
#
# They now live in `/data/replays`, where `sentry cleanup` deletes them after
# `SENTRY_EVENT_RETENTION_DAYS`. On upgrade, this points `replay.storage.*` there and moves
# existing recordings over so they keep playing back and expire like new ones.
#
# Only installs whose default filestore is the local filesystem are migrated. When the
# filestore is S3 or GCS, recordings already live in that bucket and keep going there;
# pointing them at local disk would break playback of existing recordings.

if ! grep -q "replay.storage.backend" $SENTRY_CONFIG_YML &&
  grep -Eq "^filestore\.backend:[[:space:]]*['\"]?filesystem['\"]?[[:space:]]*$" $SENTRY_CONFIG_YML; then
  apply_config_changes_replays=0
  if [[ -z "$APPLY_AUTOMATIC_CONFIG_UPDATES" ]]; then
    echo
    echo "Session Replay recordings are moving from '/data/files' to '/data/replays',"
    echo "so they are deleted automatically once they pass the retention period."
    echo "To complete this, your sentry/config.yml file needs to be modified and existing"
    echo "recordings need to be moved to the new directory."
    echo "Would you like us to perform this modification automatically?"
    echo

    yn=""
    until [ ! -z "$yn" ]; do
      if ! read -p "y or n? " yn; then
        echo
        echo "Unable to read a response, so install cannot continue safely."
        echo "Rerun with --apply-automatic-config-updates or --no-apply-automatic-config-updates."
        exit 1
      fi
      case $yn in
      y | yes | 1)
        export apply_config_changes_replays=1
        echo
        echo -n "Thank you."
        ;;
      n | no | 0)
        export apply_config_changes_replays=0
        echo
        echo -n "Alright, replay recordings will keep going to '/data/files' and will not be deleted automatically."
        ;;
      *) yn="" ;;
      esac
    done

    echo
    echo "To avoid this prompt in the future, use one of these flags:"
    echo
    echo "  --apply-automatic-config-updates"
    echo "  --no-apply-automatic-config-updates"
    echo
    echo "or set the APPLY_AUTOMATIC_CONFIG_UPDATES environment variable:"
    echo
    echo "  APPLY_AUTOMATIC_CONFIG_UPDATES=1 to apply automatic updates"
    echo "  APPLY_AUTOMATIC_CONFIG_UPDATES=0 to not apply automatic updates"
    echo
    sleep 5
  fi

  if [[ "$APPLY_AUTOMATIC_CONFIG_UPDATES" == 1 || "$apply_config_changes_replays" == 1 ]]; then
    replays_config=$(sed -n "/^replay.storage.backend/,/location: '\/data\/replays'/{p}" sentry/config.example.yml)
    echo "$replays_config" >>$SENTRY_CONFIG_YML
  fi
fi

# Move on every run while recordings are configured to live in `/data/replays`, not only on
# the run that adds the config, so a rerun finishes a move that was interrupted. Once
# everything is moved this only scans `/data/files` and finds nothing to do.
move_replay_recordings=0
if grep -Eq "^[[:space:]]+location:[[:space:]]*['\"]?/data/replays['\"]?[[:space:]]*$" $SENTRY_CONFIG_YML; then
  move_replay_recordings=1
fi

$dcr --no-deps -e MOVE_REPLAY_RECORDINGS=$move_replay_recordings \
  -v "$PWD/install/migrate-replay-storage.py:/migrate-replay-storage.py:ro" \
  --entrypoint python3 web /migrate-replay-storage.py /data/files /data/replays

echo "${_endgroup}"

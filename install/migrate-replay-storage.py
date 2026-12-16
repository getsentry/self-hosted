"""Move Session Replay recordings from the default filestore to their own directory.

Usage: migrate-replay-storage.py SOURCE TARGET

Creates TARGET. When MOVE_REPLAY_RECORDINGS is "1", also moves every recording
under SOURCE into TARGET, keeping its path and mtimes.

Recordings are stored as <retention_days>/<project_id>/<replay_id>/<segment_id>.
Regular file blobs are stored as <2 hex>/<4 hex>/<26 hex> files, so they never
match a <replay_id> directory at the third level and are left alone.
"""

import os
import re
import shutil
import sys

NUMBER = re.compile(r"[0-9]+")
REPLAY_ID = re.compile(r"[0-9a-f]{32}")


def subdirs(path: str, pattern: re.Pattern[str]) -> list[os.DirEntry[str]]:
    return [e for e in os.scandir(path) if e.is_dir() and pattern.fullmatch(e.name)]


def move_recordings(source: str, target: str) -> int:
    moved = 0
    for retention in subdirs(source, NUMBER):
        for project in subdirs(retention.path, NUMBER):
            for replay in subdirs(project.path, REPLAY_ID):
                destination = os.path.join(target, retention.name, project.name, replay.name)
                if os.path.exists(destination):
                    continue
                os.makedirs(os.path.dirname(destination), exist_ok=True)
                shutil.move(replay.path, destination)
                moved += 1
            try:
                os.rmdir(project.path)
            except OSError:
                pass
    return moved


def main(source: str, target: str) -> None:
    os.makedirs(target, exist_ok=True)
    if os.environ["MOVE_REPLAY_RECORDINGS"] == "1" and os.path.isdir(source):
        moved = move_recordings(source, target)
        print(f"Moved {moved} replay recordings from {source} to {target}.")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

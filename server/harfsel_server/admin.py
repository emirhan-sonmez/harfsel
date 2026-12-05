import argparse
import os
import sys
from pathlib import Path

from . import nickname as nick
from .store import Store


def default_db_path():
    data_dir = Path(os.environ.get("HARFSEL_DATA", Path.home() / ".local/share/harfsel"))
    return str(data_dir / "harfsel.db")


def build_parser():
    parser = argparse.ArgumentParser(prog="python3 -m harfsel_server.admin")
    parser.add_argument("--db", default=None)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("reports")
    unhide_cmd = sub.add_parser("unhide")
    unhide_cmd.add_argument("player_id")
    rename_cmd = sub.add_parser("rename")
    rename_cmd.add_argument("player_id")
    rename_cmd.add_argument("name")
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    store = Store(args.db or default_db_path())
    if args.command == "reports":
        rows = store.list_reports()
        if not rows:
            print("No reports.")
            return 0
        for row in rows:
            state = "hidden" if row["hidden"] else "visible"
            print(f"{row['playerId']}\t{row['reports']}\t{state}\t{row['nickname']}")
        return 0
    if args.command == "unhide":
        ok, name = store.unhide_player(args.player_id)
        if not ok:
            sys.stderr.write(f"player not found: {args.player_id}\n")
            return 1
        print(f"unhidden {args.player_id} ({name})")
        return 0
    if args.command == "rename":
        deny = nick.load_deny(Path(__file__).parent / "nickname-deny.txt")
        cleaned = nick.clean(args.name)
        if cleaned is None or nick.is_blocked(cleaned, deny):
            sys.stderr.write(f"invalid nickname: {args.name}\n")
            return 1
        ok, name = store.rename_player(args.player_id, cleaned)
        if not ok:
            sys.stderr.write(f"player not found: {args.player_id}\n")
            return 1
        print(f"renamed {args.player_id} -> {name}")
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

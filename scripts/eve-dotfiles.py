"""Apply eve's managed files without changing unrelated files or directory modes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home().resolve()
CHEZMOI = ["chezmoi", "-S", str(ROOT / "chezmoi"), "-D", str(HOME),
           "--override-data", '{"host":"eve"}']


def output(*args):
    return subprocess.check_output([*CHEZMOI, *args])


def apply(dry_run):
    targets = output("managed", "--include=files").decode().splitlines()
    previous = json.loads(output("state", "data")).get("entryState", {})
    changes = []
    for name in targets:
        path = HOME / name
        if path.parent.resolve() != path.parent:
            raise SystemExit(f"Linked parent directory: {path.parent}")
        if path.is_symlink():
            if not any(path.resolve().is_relative_to(ROOT / pkg) for pkg in ("base", "eve")):
                raise SystemExit(f"Unexpected link: {name}")
        status = output("status", "--exclude=scripts", str(path))
        legacy = any((ROOT / pkg / name).is_file() and path.resolve() == (ROOT / pkg / name).resolve()
                     for pkg in ("eve", "base")) if path.is_symlink() else False
        if path.exists() and not path.is_file():
            raise SystemExit(f"Unexpected file type: {name}")
        if path.exists() and status.strip() and path.read_bytes() != output("cat", str(path)):
            # The Brewfile intentionally replaces the stow dependency with chezmoi.
            clean_brewfile = (legacy and name == ".homebrew/Brewfile" and
                              path.read_bytes() == subprocess.check_output(
                                  ["git", "-C", ROOT, "show", "HEAD:eve/.homebrew/Brewfile"]))
            recorded = json.loads(previous.get(str(path), "{}"))
            unchanged_since_apply = (not path.is_symlink() and
                                     hashlib.sha256(path.read_bytes()).hexdigest() == recorded.get("contentsSHA256"))
            if not (clean_brewfile or unchanged_since_apply):
                raise SystemExit(f"Preserve local change; reconcile before applying: {name}")
        if path.is_symlink() or not path.exists() or status.strip():
            changes.append((name, True))

    # Detach local-only files from legacy package trees without importing their contents.
    names = set(targets)
    for pkg in ("base", "eve"):
        origin = ROOT / pkg
        for src in origin.rglob("*"):
            name = str(src.relative_to(origin))
            dest = HOME / name
            if name != ".codex/rules/default.rules" and name not in names and dest.is_symlink() and src.is_file() and dest.resolve() == src.resolve():
                changes.append((name, False))
                names.add(name)
    if not changes:
        print("eve dotfiles are up to date")
        return
    print(f"{len(changes)} paths to update")
    if dry_run:
        for name, _ in changes:
            print(name)
        return
    state = HOME / ".local/state/dotfiles-backups"
    state.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="eve-", dir=state))
    manifest = {}
    for name, managed in changes:
        path = HOME / name
        if path.is_symlink():
            manifest[name] = {"link": os.readlink(path)}
        elif path.exists():
            saved = backup / "files" / name
            saved.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, saved)
            manifest[name] = {"file": True}
        else:
            manifest[name] = {}
        data = output("cat", str(path)) if managed else path.read_bytes()
        manifest[name]["applied_sha256"] = hashlib.sha256(data).hexdigest()
    (backup / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"Backup: {backup}", flush=True)
    for name, managed in changes:
        path = HOME / name
        if managed:
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            subprocess.run([*CHEZMOI, "--force", "apply", "--exclude=scripts", str(path)], check=True)
        else:
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                tmp_path = Path(tmp.name)
            try:
                shutil.copy2(path, tmp_path)
                os.replace(tmp_path, path)
            finally:
                tmp_path.unlink(missing_ok=True)


def restore(backup):
    manifest = json.loads((backup / "manifest.json").read_text())
    pending = []
    for name, original in reversed(manifest.items()):
        path = HOME / name
        if Path(name).is_absolute() or ".." in Path(name).parts or path.parent.resolve() != path.parent:
            raise SystemExit(f"Invalid backup path: {name}")
        saved = backup / "files" / name
        if "file" in original and not saved.is_file():
            raise SystemExit(f"Missing backup file: {name}")
        if path.is_symlink() and os.readlink(path) == original.get("link"):
            continue
        if path.is_file() and not path.is_symlink():
            if "file" in original and path.read_bytes() == saved.read_bytes() and path.stat().st_mode == saved.stat().st_mode:
                continue
            if hashlib.sha256(path.read_bytes()).hexdigest() != original["applied_sha256"]:
                raise SystemExit(f"Preserve post-migration edits: {name}")
        elif path.exists() or path.is_symlink():
            raise SystemExit(f"Unexpected file type: {name}")
        pending.append((path, original, saved))
    for path, original, saved in pending:
        if "file" in original:
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                staged = Path(tmp.name)
            shutil.copy2(saved, staged)
            os.replace(staged, path)
        elif "link" in original:
            with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
                staged = Path(tmp) / "original"
                staged.symlink_to(original["link"])
                os.replace(staged, path)
        else:
            path.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--restore", type=Path)
    args = parser.parse_args()
    if args.restore:
        restore(args.restore)
    else:
        apply(args.dry_run)

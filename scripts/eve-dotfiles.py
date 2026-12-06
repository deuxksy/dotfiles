"""Apply macOS dotfiles without changing unrelated files or directory modes."""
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
AXIOM_LOCAL = (".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json",
               ".claude/settings.zai")


def apply(dry_run, host):
    chezmoi = ["chezmoi", "-S", str(ROOT / "chezmoi"), "-D", str(HOME),
               "--override-data", json.dumps({"host": host})]
    if dry_run:
        chezmoi.append("--dry-run")

    def output(*args):
        return subprocess.check_output([*chezmoi, *args])

    packages = (host, "base")
    targets = output("managed", "--include=files").decode().splitlines()
    previous = (json.loads(output("state", "data")) or {}).get("entryState", {})
    changes, preserved = [], []
    if host == "axiom":
        for name in AXIOM_LOCAL:
            path = HOME / name
            if path.parent.resolve() != path.parent:
                raise SystemExit(f"Linked parent directory: {path.parent}")
            if path.is_file() and not path.is_symlink():
                if name not in targets or path.read_bytes() != output("cat", str(path)):
                    preserved.append(name)
                    print(f"Preserve local file: {name}")
    for name in targets:
        if name in preserved:
            continue
        path = HOME / name
        if path.parent.resolve() != path.parent:
            raise SystemExit(f"Linked parent directory: {path.parent}")
        if path.is_symlink():
            if not any(path.resolve() == ROOT / pkg / name for pkg in packages):
                raise SystemExit(f"Unexpected link: {name}")
        status = output("status", "--exclude=scripts", str(path))
        if path.exists() and not path.is_file():
            raise SystemExit(f"Unexpected file type: {name}")
        if path.exists() and status.strip() and path.read_bytes() != output("cat", str(path)):
            clean_legacy = False
            if path.is_symlink() and (host == "axiom" or name == ".homebrew/Brewfile"):
                source = path.resolve().relative_to(ROOT)
                committed = subprocess.run(["git", "-C", ROOT, "show", f"HEAD:{source}"],
                                           capture_output=True, check=False)
                clean_legacy = committed.returncode == 0 and path.read_bytes() == committed.stdout
            recorded = json.loads(previous.get(str(path), "{}"))
            unchanged_since_apply = (not path.is_symlink() and
                                     hashlib.sha256(path.read_bytes()).hexdigest() == recorded.get("contentsSHA256"))
            if not (clean_legacy or unchanged_since_apply):
                raise SystemExit(f"Preserve local change; reconcile before applying: {name}")
        if path.is_symlink() or not path.exists() or status.strip():
            changes.append((name, True))

    # Detach local-only files from legacy package trees without importing their contents.
    names = set(targets)
    for pkg in packages:
        origin = ROOT / pkg
        if host == "axiom":
            tracked = subprocess.check_output(
                ["git", "-C", ROOT, "ls-files", "-z", "--", pkg])
            sources = (ROOT / os.fsdecode(name) for name in tracked.split(b"\0") if name)
        else:
            sources = origin.rglob("*")
        for src in sources:
            name = str(src.relative_to(origin))
            dest = HOME / name
            if host == "eve" and name == ".codex/rules/default.rules":
                continue
            if name not in names and dest.is_symlink() and src.is_file() and dest.resolve() == src:
                if dest.parent.resolve() != dest.parent:
                    raise SystemExit(f"Linked parent directory: {dest.parent}")
                changes.append((name, False))
                names.add(name)
    if not changes:
        print(f"{host} dotfiles are up to date")
        return
    print(f"{len(changes)} paths to update")
    if dry_run:
        for name, _ in changes:
            print(name)
        return
    state = HOME / ".local/state/dotfiles-backups"
    if state.resolve() != state:
        raise SystemExit(f"Linked backup directory: {state}")
    state.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix=f"{host}-", dir=state))
    manifest = {}
    for name in preserved:
        saved = backup / "files" / name
        saved.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(HOME / name, saved)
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
        if managed:
            data = output("cat", str(path))
        else:
            snapshot = backup / "detached" / name
            snapshot.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, snapshot)
            data = snapshot.read_bytes()
        manifest[name]["applied_sha256"] = hashlib.sha256(data).hexdigest()
    (backup / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"Backup: {backup}", flush=True)
    for name, managed in changes:
        path = HOME / name
        if managed:
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            subprocess.run([*chezmoi, "--force", "apply", "--exclude=scripts", str(path)], check=True)
        else:
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                tmp_path = Path(tmp.name)
            try:
                shutil.copy2(backup / "detached" / name, tmp_path)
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
    parser.add_argument("--host", choices=("eve", "axiom"), default="eve")
    args = parser.parse_args()
    if args.restore:
        restore(args.restore)
    else:
        apply(args.dry_run, args.host)

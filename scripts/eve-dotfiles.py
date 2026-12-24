"""Apply host dotfiles without changing unrelated files or directory modes."""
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
LOCAL_PRESERVED = {
    "axiom": (".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json",
              ".claude/settings.zai"),
    "eve": (".gemini/antigravity-cli/settings.json",),
    "girl": (".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json"),
}
STOW_IGNORED_NAMES = {".stow-local-ignore", "README.md", "DEPENDENCIES.md"}


def find_folded_dir(path, host, packages):
    """Return repo-owned folded Stow dir relative path on girl, or reject linked parents."""
    rel = path.relative_to(HOME)
    folded = None
    for i in range(1, len(rel.parts)):
        anc = HOME.joinpath(*rel.parts[:i])
        if anc.is_symlink():
            if folded is not None:
                raise SystemExit(f"Linked parent directory: {anc}")
            rel_anc = str(anc.relative_to(HOME))
            if host == "girl" and any(anc.resolve() == ROOT / pkg / rel_anc for pkg in packages):
                folded = rel_anc
            else:
                raise SystemExit(f"Linked parent directory: {anc}")
    return folded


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
    changes, preserved, folded_dirs = [], [], set()
    for name in LOCAL_PRESERVED.get(host, ()):
        path = HOME / name
        if find_folded_dir(path, host, packages) is not None:
            raise SystemExit(f"Linked parent directory: {path.parent}")
        if path.is_file() and not path.is_symlink():
            if name not in targets or path.read_bytes() != output("cat", str(path)):
                preserved.append(name)
                print(f"Preserve local file: {name}")
    for name in targets:
        if name in preserved:
            continue
        path = HOME / name
        folded = find_folded_dir(path, host, packages)
        if folded:
            folded_dirs.add(folded)
        if path.is_symlink():
            if not any(path.resolve() == ROOT / pkg / name for pkg in packages):
                raise SystemExit(f"Unexpected link: {name}")
        status = output("status", "--exclude=scripts", str(path))
        if path.exists() and not path.is_file():
            raise SystemExit(f"Unexpected file type: {name}")
        is_legacy_link = path.is_symlink() or (folded is not None)
        if path.exists() and status.strip() and path.read_bytes() != output("cat", str(path)):
            clean_legacy = False
            if is_legacy_link and (host in ("axiom", "girl") or name == ".homebrew/Brewfile"):
                resolved = path.resolve()
                if resolved.is_relative_to(ROOT):
                    source = resolved.relative_to(ROOT)
                    committed = subprocess.run(["git", "-C", ROOT, "show", f"HEAD:{source}"],
                                               capture_output=True, check=False)
                    clean_legacy = committed.returncode == 0 and path.read_bytes() == committed.stdout
            recorded = json.loads(previous.get(str(path), "{}"))
            unchanged_since_apply = (not is_legacy_link and
                                     hashlib.sha256(path.read_bytes()).hexdigest() == recorded.get("contentsSHA256"))
            if not (clean_legacy or unchanged_since_apply):
                raise SystemExit(f"Preserve local change; reconcile before applying: {name}")
        if is_legacy_link or not path.exists() or status.strip():
            changes.append((name, True))

    # Detach local-only files from legacy package trees without importing their contents.
    names = set(targets)
    for pkg in packages:
        origin = ROOT / pkg
        if host in ("axiom", "girl"):
            tracked = subprocess.check_output(
                ["git", "-C", ROOT, "ls-files", "-z", "--", pkg])
            sources = (ROOT / os.fsdecode(name) for name in tracked.split(b"\0") if name)
        else:
            sources = origin.rglob("*")
        for src in sources:
            name = str(src.relative_to(origin))
            if Path(name).name in STOW_IGNORED_NAMES:
                continue
            dest = HOME / name
            if host == "eve" and name == ".codex/rules/default.rules":
                continue
            if name not in names and src.is_file():
                if dest.is_symlink() and dest.resolve() == src:
                    folded = find_folded_dir(dest, host, packages)
                    if folded:
                        folded_dirs.add(folded)
                    changes.append((name, False))
                    names.add(name)
                elif dest.exists() and not dest.is_symlink() and dest.resolve() == src:
                    folded = find_folded_dir(dest, host, packages)
                    if folded:
                        folded_dirs.add(folded)
                        changes.append((name, False))
                        names.add(name)
    for rel_dir in sorted(folded_dirs):
        root_dir = HOME / rel_dir
        for child in sorted(root_dir.rglob("*")):
            if child.is_file() and child.name not in STOW_IGNORED_NAMES:
                cname = str(child.relative_to(HOME))
                if cname not in names:
                    changes.append((cname, False))
                    names.add(cname)

    if not changes and not folded_dirs:
        print(f"{host} dotfiles are up to date")
        return
    print(f"{len(changes)} paths to update")
    if dry_run:
        for rel_dir in sorted(folded_dirs):
            print(f"[unfold] {rel_dir}")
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
    for rel_dir in sorted(folded_dirs):
        manifest[rel_dir] = {"dir_link": os.readlink(HOME / rel_dir)}
    for name, managed in changes:
        path = HOME / name
        in_folded = any(name.startswith(d + "/") for d in folded_dirs)
        if in_folded:
            manifest[name] = {}
        elif path.is_symlink():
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
    for rel_dir in sorted(folded_dirs):
        dir_path = HOME / rel_dir
        dir_path.unlink()
        dir_path.mkdir(parents=True, exist_ok=True)
        if rel_dir == ".config/shell_gpt":
            (dir_path / "functions").mkdir(exist_ok=True)
    for name, managed in changes:
        if not managed:
            path = HOME / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
                tmp_path = Path(tmp.name)
            try:
                shutil.copy2(backup / "detached" / name, tmp_path)
                os.replace(tmp_path, path)
            finally:
                tmp_path.unlink(missing_ok=True)
    for name, managed in changes:
        if managed:
            path = HOME / name
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            subprocess.run([*chezmoi, "--force", "apply", "--exclude=scripts", str(path)], check=True)


def restore(backup):
    manifest = json.loads((backup / "manifest.json").read_text())
    dir_links = {n: orig["dir_link"] for n, orig in manifest.items() if "dir_link" in orig}
    restored_dir_links = {
        d for d, tgt in dir_links.items()
        if (HOME / d).is_symlink() and os.readlink(HOME / d) == tgt
    }
    pending = []
    for name, original in reversed(manifest.items()):
        path = HOME / name
        if Path(name).is_absolute() or ".." in Path(name).parts:
            raise SystemExit(f"Invalid backup path: {name}")
        if any(name.startswith(d + "/") for d in restored_dir_links):
            continue
        if path.parent.resolve() != path.parent:
            raise SystemExit(f"Invalid backup path: {name}")
        if "dir_link" in original:
            if name in restored_dir_links:
                continue
            if path.is_dir() and not path.is_symlink():
                for child in path.rglob("*"):
                    if not child.is_dir() or child.is_symlink():
                        rel_child = str(child.relative_to(HOME))
                        if rel_child not in manifest:
                            raise SystemExit(f"Preserve post-migration file in directory: {rel_child}")
            elif path.exists() or path.is_symlink():
                raise SystemExit(f"Unexpected file type: {name}")
            pending.append((path, original, None))
            continue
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
        if "dir_link" in original:
            if path.is_dir() and not path.is_symlink():
                shutil.rmtree(path)
            with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
                staged = Path(tmp) / "original"
                staged.symlink_to(original["dir_link"])
                os.replace(staged, path)
        elif "file" in original:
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
    parser.add_argument("--host", choices=("eve", "axiom", "girl"), default="eve")
    args = parser.parse_args()
    if args.restore:
        restore(args.restore)
    else:
        apply(args.dry_run, args.host)

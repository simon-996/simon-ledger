"""Select deployable services and flag SQL changes over a Git revision range."""
import argparse
import json
import subprocess
import sys

SERVICE_PATHS = {
    "api": "simon-ledger-api/",
    "admin": "simon-ledger-admin/",
    "web": "simon_ledger_flutter/",
}

def git(*args):
    return subprocess.check_output(["git", *args])

def changes(base, target):
    common = git("merge-base", base, target).decode().strip()
    if common == target:
        return {"services": [], "migration": False}
    if common != base:
        raise ValueError("The release baseline is outside the target history")
    paths = {path.decode(errors="surrogateescape") for path in
             git("diff", "--no-renames", "--name-only", "-z", base, target).split(b"\0") if path}
    shared = any(path.startswith((".github/", "scripts/release/")) or
                 path == ".gitattributes" for path in paths)
    services = [name for name, prefix in SERVICE_PATHS.items()
                if shared or any(path.startswith(prefix) and not path.endswith(".md") for path in paths)
                or (name == "admin" and paths.intersection({"deploy_admin.sh", "deploy_admin_server.sh"}))]
    migration = any(path.startswith("simon-ledger-api/sql/") and path.endswith(".sql") for path in paths)
    return {"services": services, "migration": migration}

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base")
    parser.add_argument("target")
    args = parser.parse_args()
    try:
        print(json.dumps(changes(args.base, args.target)))
    except (ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))

if __name__ == "__main__":
    main()

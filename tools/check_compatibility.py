"""Compare exact package identities; matching is not flash qualification."""
import argparse
import json
import pathlib
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
URL = "https://raw.githubusercontent.com/GoreeCloud/lineage-os/main/packages.json"

def identity(data):
    names = [(f["name"], f["size"], f["sha256"]) for f in data["files"]]
    if not names or len({n[0] for n in names}) != len(names):
        raise ValueError("empty or duplicate identities")
    return tuple(data[k] for k in ("schema","device","model","architecture","lineage","android","build_date")), sorted(names)

def compatible(lock, public):
    return identity(lock) == identity(public)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=pathlib.Path, help="reviewed local public manifest (offline)")
    args = parser.parse_args()
    try:
        lock = json.loads((ROOT/"compatibility.json").read_text())
        if args.manifest:
            public = json.loads(args.manifest.read_text())
        else:
            with urllib.request.urlopen(URL, timeout=30) as r:
                b = r.read(1024*1024+1)
                if len(b)>1024*1024 or r.geturl()!=URL:
                    raise ValueError("unexpected manifest response")
                public = json.loads(b)
        if not compatible(lock, public):
            print("BLOCKED: public package identities changed; review and requalify.")
            return 1
        print("Metadata identities match. Physical-device qualification remains pending.")
        return 0
    except (OSError, ValueError, KeyError, TypeError):
        print("BLOCKED: unable to validate package identities.", file=sys.stderr)
        return 2

if __name__ == "__main__":
    sys.exit(main())

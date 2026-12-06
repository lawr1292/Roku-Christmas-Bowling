#!/usr/bin/env python3
"""
Build (and optionally sideload) the Elf Bowling Roku app.

    python tools/build.py --exe path/to/elfbowl.exe      # extract assets + zip
    python tools/build.py                                # zip (assets already extracted)
    python tools/build.py --deploy --host 192.168.1.50 --password yourpass

--host / --password can also come from the ROKU_HOST / ROKU_PASSWORD
environment variables. The Roku must be in Developer Mode.
Output: dist/elf-bowling.zip
"""
import argparse
import os
import re
import sys
import uuid
import urllib.error
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ROKU_DIR = os.path.join(ROOT, "roku")
DIST = os.path.join(ROOT, "dist")
ZIP_PATH = os.path.join(DIST, "elf-bowling.zip")

sys.path.insert(0, HERE)


def assets_present():
    return os.path.isfile(os.path.join(ROKU_DIR, "assets.json"))


def make_zip():
    os.makedirs(DIST, exist_ok=True)
    count = 0
    with zipfile.ZipFile(ZIP_PATH, "w", zipfile.ZIP_DEFLATED) as z:
        for folder, _, files in os.walk(ROKU_DIR):
            for f in sorted(files):
                if f.startswith(".") or f == "Thumbs.db":
                    continue
                full = os.path.join(folder, f)
                arc = os.path.relpath(full, ROKU_DIR).replace(os.sep, "/")
                # PNG/WAV are already compressed or tiny; store is faster on device
                ctype = zipfile.ZIP_STORED if f.endswith(".png") else zipfile.ZIP_DEFLATED
                z.write(full, arc, compress_type=ctype)
                count += 1
    print("Built %s (%d files, %.0f KB)" % (os.path.relpath(ZIP_PATH, ROOT), count,
                                            os.path.getsize(ZIP_PATH) / 1024))


def clean_host(raw):
    """Accept '192.168.1.50', '"192.168.1.50"', 'http://192.168.1.50/',
    '<192.168.1.50>' or '192.168.1.50:80' and return just the address."""
    h = raw.strip().strip("\"'<> ")
    h = re.sub(r"^[a-zA-Z]+://", "", h)
    h = h.split("/")[0].split(":")[0]
    return h


def deploy(host, password):
    """Upload the zip to the Roku developer installer (digest auth, user rokudev)."""
    raw = host
    host = clean_host(host)
    password = password.strip().strip("\"'")
    if not host:
        sys.exit("Deploy failed: --host / ROKU_HOST is empty (got %r)" % raw)
    print("Deploying to Roku at %s ..." % host)
    url = "http://%s/plugin_install" % host
    boundary = uuid.uuid4().hex
    with open(ZIP_PATH, "rb") as fh:
        payload = fh.read()
    parts = [
        b"--" + boundary.encode(),
        b'Content-Disposition: form-data; name="mysubmit"', b"", b"Install",
        b"--" + boundary.encode(),
        b'Content-Disposition: form-data; name="archive"; filename="elf-bowling.zip"',
        b"Content-Type: application/zip", b"", payload,
        b"--" + boundary.encode() + b"--", b"",
    ]
    body = b"\r\n".join(parts)

    pm = urllib.request.HTTPPasswordMgrWithDefaultRealm()
    pm.add_password(None, "http://%s/" % host, "rokudev", password)
    # ProxyHandler({}) = never use a system/corporate proxy for the local Roku
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}),
                                         urllib.request.HTTPDigestAuthHandler(pm))
    req = urllib.request.Request(url, data=body, method="POST", headers={
        "Content-Type": "multipart/form-data; boundary=%s" % boundary})
    try:
        with opener.open(req, timeout=60) as r:
            text = r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        sys.exit("Deploy failed: HTTP %s (wrong password?)" % e.code)
    except urllib.error.URLError as e:
        sys.exit("Deploy failed: can't reach %r (%s).\n"
                 "Check the address is exactly what the Roku shows in Settings > Network > About,\n"
                 "e.g. --host 192.168.1.50 (no quotes, no http://)." % (host, e.reason))
    if "Install Success" in text or "Identical to previous version" in text:
        print("Installed on Roku at %s - it should launch now." % host)
    else:
        print("Roku responded, but didn't report success. Check the TV or http://%s" % host)


def main():
    ap = argparse.ArgumentParser(description="Build the Elf Bowling Roku app")
    ap.add_argument("--exe", help="path to elfbowl.exe (re-extracts assets)")
    ap.add_argument("--deploy", action="store_true", help="sideload to a Roku after building")
    ap.add_argument("--host", default=os.environ.get("ROKU_HOST"), help="Roku IP address")
    ap.add_argument("--password", default=os.environ.get("ROKU_PASSWORD"),
                    help="Developer Mode password")
    args = ap.parse_args()

    if args.exe:
        import extract_assets
        extract_assets.main([args.exe])
    elif not assets_present():
        sys.exit("No extracted assets yet. Run once with:  python tools/build.py --exe path/to/elfbowl.exe")

    make_zip()

    if args.deploy:
        if not args.host or not args.password:
            sys.exit("--deploy needs --host and --password (or ROKU_HOST / ROKU_PASSWORD)")
        deploy(args.host, args.password)


if __name__ == "__main__":
    main()

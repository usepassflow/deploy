"""Checks the deploy buttons in a README.

Usage: python3 -I scripts/check_buttons.py README.md vX.Y.Z

The second argument is the pinned Passflow release tag used across the repo.

Every markdown image link [![alt](image)](target) must use an official button
image and a target URL whose parameters match the files in this repo. Prints
each problem and exits 1 if there is any.
"""

import json
import re
import sys
import urllib.parse
from pathlib import Path

REPO = "https://github.com/usepassflow/deploy"
REPO_OWNER = "usepassflow"
IMAGE_PREFIX = "docker.io/passflow/passflow:"
TAG_RE = re.compile(r"v\d+\.\d+\.\d+")
CREDENTIALS = "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS"
PLACEHOLDER = "REQUIRED"

BUTTON_IMAGES = {
    "https://render.com/images/deploy-to-render-button.svg",
    "https://www.deploytodo.com/do-btn-blue.svg",
    "https://vercel.com/button",
    "https://www.koyeb.com/static/images/deploy/button.svg",
    "https://railway.com/button.svg",
}

REQUIRED_PLATFORMS = ("render", "digitalocean", "vercel", "koyeb")

# The published Railway templates. Each needs its own button.
RAILWAY_PATHS = ("/deploy/passflow", "/deploy/passflow-with-your-own-postgres")
RAILWAY_QUERY = {
    "utm_medium": ["integration"],
    "utm_source": ["template"],
    "utm_campaign": ["generic"],
}

IMAGE_LINK = re.compile(r"\[!\[[^\]]*\]\(([^)\s]+)\)\]\(([^)\s]+)\)")


def single(query: dict[str, list[str]], key: str) -> str | None:
    values = query.get(key)
    if not values or len(values) != 1:
        return None
    return values[0]


def check_render(url, query, root: Path, tag: str) -> list[str]:
    errors = []
    if url.path != "/deploy":
        errors.append(f"Render: path must be /deploy, got {url.path}")
    if single(query, "repo") != REPO:
        errors.append(f"Render: repo must be {REPO}")
    if not (root / "render.yaml").is_file():
        errors.append("Render: render.yaml is missing")
    return errors


def check_digitalocean(url, query, root: Path, tag: str) -> list[str]:
    errors = []
    if url.path != "/apps/new":
        errors.append(f"DigitalOcean: path must be /apps/new, got {url.path}")
    if single(query, "repo") != f"{REPO}/tree/main":
        errors.append(f"DigitalOcean: repo must be {REPO}/tree/main")
    if not (root / ".do" / "deploy.template.yaml").is_file():
        errors.append("DigitalOcean: .do/deploy.template.yaml is missing")
    return errors


def check_vercel(url, query, root: Path, tag: str) -> list[str]:
    errors = []
    if url.path != "/new/clone":
        errors.append(f"Vercel: path must be /new/clone, got {url.path}")

    prefix = f"{REPO}/tree/main/"
    repo_url = single(query, "repository-url") or ""
    if not repo_url.startswith(prefix):
        errors.append(f"Vercel: repository-url must start with {prefix}")
    else:
        sub = repo_url[len(prefix):].strip("/")
        folder = root / sub
        if not sub or ".." in Path(sub).parts or not folder.is_dir():
            errors.append(f"Vercel: repository-url names a missing directory: {sub!r}")
        else:
            for name in ("Dockerfile", "vercel.json"):
                if not (folder / name).is_file():
                    errors.append(f"Vercel: {sub}/{name} is missing")

    env = (single(query, "env") or "").split(",")
    if CREDENTIALS not in env:
        errors.append(f"Vercel: env must list {CREDENTIALS}")

    stores_raw = single(query, "stores")
    if stores_raw is None:
        errors.append("Vercel: stores is missing")
    else:
        try:
            stores = json.loads(stores_raw)
        except json.JSONDecodeError as exc:
            errors.append(f"Vercel: stores is not JSON: {exc}")
        else:
            if not isinstance(stores, list) or not stores:
                errors.append("Vercel: stores must be a non-empty JSON array")
            else:
                for item in stores:
                    if not isinstance(item, dict) or not all(
                        item.get(k) for k in ("type", "integrationSlug", "productSlug")
                    ):
                        errors.append(
                            "Vercel: each store needs type, integrationSlug and productSlug"
                        )

    defaults = single(query, "envDefaults")
    if defaults is not None and CREDENTIALS in defaults:
        errors.append(f"Vercel: envDefaults must not hold {CREDENTIALS}")
    return errors


def check_koyeb(url, query, root: Path, tag: str) -> list[str]:
    errors = []
    if url.path != "/deploy":
        errors.append(f"Koyeb: path must be /deploy, got {url.path}")
    if single(query, "type") != "docker":
        errors.append("Koyeb: type must be docker")
    image = single(query, "image") or ""
    image_tag = image[len(IMAGE_PREFIX):] if image.startswith(IMAGE_PREFIX) else ""
    if not TAG_RE.fullmatch(image_tag):
        errors.append(f"Koyeb: image must be {IMAGE_PREFIX}vX.Y.Z, got {image!r}")
    elif image_tag != tag:
        errors.append(f"Koyeb: image tag {image_tag} must match the repo tag {tag}")
    if not (single(query, "ports") or "").startswith("8765;"):
        errors.append("Koyeb: ports must start with 8765;")
    for key in ("DATABASE_URL", CREDENTIALS):
        value = single(query, f"env[{key}]")
        if value != PLACEHOLDER:
            errors.append(f"Koyeb: env[{key}] must be {PLACEHOLDER}, got {value!r}")
    return errors


def check_railway(url, query, root: Path, tag: str) -> list[str]:
    errors = []
    if url.path not in RAILWAY_PATHS:
        errors.append(f"Railway: path must be one of {', '.join(RAILWAY_PATHS)}, got {url.path}")
    if query != RAILWAY_QUERY:
        errors.append("Railway: the query must hold the three utm values and nothing else")
    return errors


CHECKS = {
    "render.com": ("render", check_render),
    "cloud.digitalocean.com": ("digitalocean", check_digitalocean),
    "vercel.com": ("vercel", check_vercel),
    "app.koyeb.com": ("koyeb", check_koyeb),
    "railway.com": ("railway", check_railway),
}


def check_readme(readme: Path, tag: str) -> list[str]:
    root = readme.resolve().parent
    text = readme.read_text(encoding="utf-8")
    errors: list[str] = []
    found: set[str] = set()
    railway_found: set[str] = set()

    for line_no, line in enumerate(text.splitlines(), start=1):
        for image, target in IMAGE_LINK.findall(line):
            where = f"{readme}:{line_no}"
            if not image.startswith("https://") or not target.startswith("https://"):
                errors.append(f"{where}: button URLs must use https")
                continue
            if image not in BUTTON_IMAGES:
                errors.append(f"{where}: not an official button image: {image}")

            url = urllib.parse.urlsplit(target)
            if url.hostname == "github.com":
                owner = url.path.strip("/").split("/")[0]
                if owner != REPO_OWNER:
                    errors.append(f"{where}: button links to another owner's repo: {target}")
                continue

            entry = CHECKS.get(url.hostname or "")
            if entry is None:
                errors.append(f"{where}: unknown button host: {url.hostname}")
                continue
            platform, check = entry
            query = urllib.parse.parse_qs(url.query, keep_blank_values=True)
            problems = check(url, query, root, tag)
            errors.extend(f"{where}: {p}" for p in problems)
            if not problems:
                found.add(platform)
                if platform == "railway":
                    railway_found.add(url.path)

    for platform in REQUIRED_PLATFORMS:
        if platform not in found:
            errors.append(f"{readme}: no valid {platform} button")
    for path in RAILWAY_PATHS:
        if path not in railway_found:
            errors.append(f"{readme}: no valid Railway button for {path}")
    return errors


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("usage: check_buttons.py README.md vX.Y.Z", file=sys.stderr)
        return 2
    if not TAG_RE.fullmatch(argv[2]):
        print(f"FAIL: repo tag must be vX.Y.Z, got {argv[2]!r}")
        return 1
    errors = check_readme(Path(argv[1]), argv[2])
    for error in errors:
        print(f"FAIL: {error}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

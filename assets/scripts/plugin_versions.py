"""Synchronize the native module and Docker build with stable Git release tags."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys


CADDY = "github.com/caddyserver/caddy/v2"
SECURITY = "github.com/greenpau/caddy-security"
CLOUDFLARE = "github.com/caddy-dns/cloudflare"
MODULES = (
    CADDY,
    SECURITY,
    SECURITY + "-aws-dyndb",
    SECURITY + "-consul",
    SECURITY + "-sqlite",
    SECURITY + "-secrets-aws-secrets-manager",
    "github.com/greenpau/caddy-trace",
    "github.com/pteich/caddy-tlsconsul",
)
STABLE_TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")


def latest_tag(module):
    repo = module.removesuffix("/v2") if module == CADDY else module
    result = subprocess.run(
        ["git", "ls-remote", "--exit-code", "--refs", "--tags", f"https://{repo}"],
        capture_output=True, text=True, check=True, timeout=30,
    )
    versions = []
    for line in result.stdout.splitlines():
        _, _, ref = line.partition("\t")
        if not ref.startswith("refs/tags/"):
            continue
        tag = ref.removeprefix("refs/tags/")
        match = STABLE_TAG.fullmatch(tag)
        if match:
            version = tuple(map(int, match.groups()))
            if version[0] in ((2,) if module == CADDY else (0, 1)):
                versions.append((version, tag))
    if not versions:
        raise ValueError(f"{repo} has no compatible stable release tags")
    return max(versions)[1]


def require_pin(text, module):
    pattern = re.compile(
        rf"^([ \t]*(?:require[ \t]+)?{re.escape(module)}[ \t]+)(\S+)",
        re.MULTILINE,
    )
    matches = list(pattern.finditer(text))
    if len(matches) != 1:
        raise ValueError(f"go.mod must contain exactly one requirement for {module}")
    return matches[0]


def render_dockerfile(text, tags):
    image_version = tags[CADDY].removeprefix("v")
    entries = (
        (r"^FROM caddy:\S+-builder AS builder$", f"FROM caddy:{image_version}-builder AS builder"),
        (r"^FROM caddy:\S+$", f"FROM caddy:{image_version}"),
        (r"^RUN xcaddy build v\S+[ \t]+\\$", f"RUN xcaddy build {tags[CADDY]} " + "\\"),
    )
    for pattern, replacement in entries:
        text, count = re.subn(pattern, lambda _: replacement, text, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"Dockerfile must contain one entry matching {pattern}")

    plugins = set()

    def replace_pin(match):
        module, separator, version = match[2].partition("@")
        if not separator or not version:
            raise ValueError(f"Dockerfile must pin a version for {module}")
        if module in plugins:
            raise ValueError(f"Dockerfile has duplicate --with entries for {module}")
        plugins.add(module)
        owner = SECURITY if module.startswith(SECURITY + "/plugins/") else module
        if owner not in tags or owner == CADDY:
            raise ValueError(f"Dockerfile has an unmanaged --with entry for {module}")
        return match[1] + module + "@" + tags[owner]

    text = re.sub(r"^([ \t]+--with[ \t]+)(\S+)", replace_pin, text,
                  flags=re.MULTILINE)
    missing = set(tags) - {CADDY} - plugins
    if missing:
        raise ValueError("Dockerfile is missing --with pins for " + ", ".join(sorted(missing)))
    return text


def main(mode):
    go_mod = Path("go.mod")
    dockerfile = Path("Dockerfile")
    mod_text = go_mod.read_text()
    docker_text = dockerfile.read_text()
    installed = {module: require_pin(mod_text, module)[2] for module in MODULES}

    cloudflare_pins = re.findall(rf"^\s*--with\s+{re.escape(CLOUDFLARE)}@(\S+)",
                                 docker_text, flags=re.MULTILINE)
    if len(cloudflare_pins) != 1 or not STABLE_TAG.fullmatch(cloudflare_pins[0]):
        raise ValueError("Dockerfile must pin one stable Cloudflare module release")
    installed[CLOUDFLARE] = cloudflare_pins[0]
    if mode == "check":
        if render_dockerfile(docker_text, installed) != docker_text:
            raise ValueError("Dockerfile Caddy and plugin pins must match go.mod")
        return

    # Resolve and validate every version before updating any file.
    with ThreadPoolExecutor(max_workers=len(installed)) as pool:
        tags = dict(zip(installed, pool.map(latest_tag, installed), strict=True))
    rendered = render_dockerfile(docker_text, tags)
    if len(re.findall(r"^LABEL org\.opencontainers\.image\.version=", rendered,
                      flags=re.MULTILINE)) != 1:
        raise ValueError("Dockerfile must contain one version label")
    for module in MODULES:
        pin = require_pin(mod_text, module)
        mod_text = mod_text[:pin.start(2)] + tags[module] + mod_text[pin.end(2):]
    go_mod.write_text(mod_text)
    dockerfile.write_text(rendered)
    for module, tag in tags.items():
        print(f"{module} {tag}")


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in {"sync", "check"}:
        sys.exit("usage: plugin_versions.py [sync|check]")
    try:
        main(sys.argv[1])
    except (OSError, ValueError, subprocess.SubprocessError) as failure:
        sys.exit(f"plugin-versions: {failure}")

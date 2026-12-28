"""What CI installs for ansible-lint is what the Ludus server ships, and each collection is pinned to a full commit."""
import pathlib
import re

import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent
PIN = re.compile(r"version: ([0-9a-f]{40}) # (\S+)")


def test_the_same_releases_as_the_reference():
    """Every release of the reference copy is pinned, and nothing else is."""
    shipped = yaml.safe_load((ROOT / "ludus-reference/ansible-requirements.yml").read_text(encoding="utf-8"))["collections"]
    pinned = (ROOT / "requirements-ci.yml").read_text(encoding="utf-8")
    script = (ROOT / "scripts/install_ansible_deps.sh").read_text(encoding="utf-8")
    versions = [version for _, version in PIN.findall(pinned)] + re.findall(r"CHOCOLATEY_COMMIT=[0-9a-f]{40} # (\S+)", script)
    assert sorted(versions) == sorted(str(entry["version"]) for entry in shipped)
    assert f"CHOCOLATEY_VERSION={versions[-1]}\n" in script


def test_every_collection_is_pinned_to_a_commit():
    """A tag can be moved and Galaxy can serve something else, so each list names a repository and a commit."""
    for path in [ROOT / "requirements-ci.yml", *ROOT.glob("templates/*/requirements.yml")]:
        for entry in yaml.safe_load(path.read_text(encoding="utf-8"))["collections"]:
            assert "https://github.com/" in entry["name"], path
            assert re.fullmatch(r"[0-9a-f]{40}", str(entry["version"])), path

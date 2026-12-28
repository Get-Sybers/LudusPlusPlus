#!/usr/bin/env bash
# Install the Ansible collections the Ludus server ships
# (requirements-ci.yml: the releases that ludus-reference/ansible-requirements.yml names, each by its commit)
# plus this source's own collections (ansible/collections/*) into a local collections
# path, so ansible-lint resolves exactly the modules and playbooks a Ludus template build
# would. Prints the ANSIBLE_COLLECTIONS_PATH to export (and sets it for later GitHub
# Actions steps).
#
# Usage: scripts/install_ansible_deps.sh [tools-dir]      (default: <repo>/.tools)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="${1:-${LUDUS_CI_TOOLS:-$ROOT/.tools}}"
DEST="$TOOLS/ansible-collections"
mkdir -p "$DEST"

command -v ansible-galaxy >/dev/null 2>&1 || { echo "ansible-galaxy not found; run: python -m pip install -r requirements-ci.txt" >&2; exit 2; }

echo "installing the collections the Ludus server ships (requirements-ci.yml: the releases of ludus-reference, by commit)"
if ! ansible-galaxy collection install --no-deps -r "$ROOT/requirements-ci.yml" -p "$DEST"; then
  echo "::warning::could not install the Ludus collection set; ansible-lint may report unknown modules" >&2
fi

# The repository of chocolatey.chocolatey leaves its version to the build of a release, so Git alone cannot install it.
CHOCOLATEY_COMMIT=981a9677b6ca07a5b0bc668c9f4410453ca54342 # 1.5.3
CHOCOLATEY_VERSION=1.5.3
source="$(mktemp -d)"
trap 'rm -rf -- "$source"' EXIT
if git -C "$source" init -q && git -C "$source" fetch -q --depth 1 https://github.com/chocolatey/chocolatey-ansible.git "$CHOCOLATEY_COMMIT" &&
  git -C "$source" checkout -q FETCH_HEAD && sed -i "s/{{ REPLACE_VERSION }}/$CHOCOLATEY_VERSION/" "$source/chocolatey/galaxy.yml"; then
  ansible-galaxy collection install --no-deps --force -p "$DEST" "$source/chocolatey"
else
  echo "::warning::could not fetch chocolatey.chocolatey; ansible-lint may report unknown modules" >&2
fi

shopt -s nullglob
# What each template installs for itself at build time (templates/*/requirements.yml:
# git pins and Galaxy names), so ansible-lint resolves the same content a build would.
for req in "$ROOT"/templates/*/requirements.yml; do
  echo "installing the build-time requirements of $(basename "$(dirname "$req")")"
  if ! ansible-galaxy collection install --no-deps -r "$req" -p "$DEST"; then
    echo "::warning::could not install $req; ansible-lint may report unknown modules" >&2
  fi
done

# This source's own collections go LAST: a template's git pin may install an upstream
# copy of the same collection (FGNW's get_sybers.templates, without the Metasploitable
# role this copy keeps), and the repository's content is what the lint must resolve.
for dir in "$ROOT"/ansible/collections/*/; do
  dir="${dir%/}"
  [[ -f "$dir/galaxy.yml" ]] || continue
  echo "installing source collection $(basename "$dir")"
  ansible-galaxy collection install --no-deps --force -p "$DEST" "$dir"
done

echo
echo "export ANSIBLE_COLLECTIONS_PATH=\"$DEST\""
if [[ -n "${GITHUB_ENV:-}" ]]; then echo "ANSIBLE_COLLECTIONS_PATH=$DEST" >> "$GITHUB_ENV"; fi

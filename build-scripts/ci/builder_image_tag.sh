#!/bin/bash
# Prints the content tag of the builder image: the first 16 hex characters of the
# SHA-256 of the files that define the image, in a fixed order.
#
# The tag changes if, and only if, one of these files changes. It is the single
# definition of "which builder image is this", shared by the workflow that
# publishes the image and by anything that needs to key on its toolchain.
#
# Optional env: REPO_ROOT  (defaults to the root of the repository)

set -euo pipefail

repo_root="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
builder_dir="${repo_root}/build-scripts/builder"

# Keep this list in sync with what the Dockerfile COPYs into the image.
files=(
    "${builder_dir}/Dockerfile"
    "${builder_dir}/entrypoint.sh"
)

for file in "${files[@]}"; do
    [ -f "$file" ] || { echo "Error: ${file} not found." >&2; exit 1; }
done

cat "${files[@]}" | sha256sum | cut -c1-16

#!/usr/bin/env bash

set -euo pipefail

# Usage: ./modify_duration.sh NEW_DURATION [ROOT_DIR]
# Example: ./modify_duration.sh 08:00:00 .

NEW_DURATION="${1:-}"
ROOT_DIR="${2:-.}"

if [[ -z "${NEW_DURATION}" ]]; then
  echo "Usage: $0 NEW_DURATION [ROOT_DIR]" >&2
  echo "Example: $0 08:00:00 ." >&2
  exit 1
fi

# Validate the time format (HH:MM:SS)
if [[ ! "${NEW_DURATION}" =~ ^[0-9]{2}:[0-9]{2}:[0-9]{2}$ ]]; then
  echo "ERROR: NEW_DURATION must be in HH:MM:SS format (e.g., 08:00:00)." >&2
  exit 1
fi

NEW="duration = \"${NEW_DURATION}\""

echo "Searching for and replacing all duration values in ${ROOT_DIR}"
echo "New value: ${NEW}"
echo

# Recursively search and modify files, excluding the .git directory
grep -RIl --exclude-dir='.git' -- 'duration = "' "${ROOT_DIR}" | while read -r f; do
  echo "Modifying: $f"

  # Match duration = "HH:MM:SS" and replace it with the new value
  sed -i -E "s/duration = \"[0-9]{2}:[0-9]{2}:[0-9]{2}\"/${NEW}/g" "$f"
done

echo
echo "Replacement completed successfully."
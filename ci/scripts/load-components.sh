# shellcheck shell=bash
# load-components.sh — export the variables of ci/components.yml into the
# environment. SOURCE this file from the repository root:
#
#   source ci/scripts/load-components.sh
#
# Precedence: a variable already set in the environment (pipeline variable,
# `KEY=value ./build-installer.sh`) WINS over the value in the file. That is what
# makes ci/components.yml the default and the environment the override.
#
# The YAML is deliberately simple (`  KEY: "value"` lines under `variables:`)
# so that no YAML parser is required here. Only such lines are read.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

_components_file="${COMPONENTS_FILE:-ci/components.yml}"
[ -f "$_components_file" ] || { echo "ERROR: $_components_file not found (run from the repository root)" >&2; return 1 2>/dev/null || exit 1; }

while IFS= read -r _line; do
    # Match:   KEY: "value"     (leading spaces, optional trailing comment)
    _key=$(printf '%s' "$_line" | sed -nE 's/^[[:space:]]+([A-Z][A-Z0-9_]*):[[:space:]]*"([^"]*)".*$/\1/p')
    [ -n "$_key" ] || continue
    _val=$(printf '%s' "$_line" | sed -nE 's/^[[:space:]]+([A-Z][A-Z0-9_]*):[[:space:]]*"([^"]*)".*$/\2/p')
    # Environment wins: only set when the variable is unset (empty string set on
    # purpose in the environment, e.g. JSIM_VERSION="", also wins).
    if [ -z "${!_key+x}" ]; then
        export "$_key=$_val"
    fi
done < "$_components_file"
unset _components_file _line _key _val

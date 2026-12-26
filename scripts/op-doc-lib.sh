# shellcheck shell=bash
# Shared code for scripts/op-doc-* (op-env-import also uses its example.env
# and .env readers). Settings are concealed fields of one
# "document" ($ONEPASSWORD_DOCUMENT in $ONEPASSWORD_VAULT, set in .envrc), one
# field per setting, labelled with the setting's name. In 1Password terms it's
# a Secure Note item, managed with `op item` (not an `op document` file).
# example.env at the top of the repo lists the settings and explains each one.
#
# Secret values only ever travel through pipes: never as command arguments
# (visible in `ps`) or here-strings (bash 3.2 writes those to a temp file).

# Find example.env and .env; sets OP_DOC_EXAMPLE and OP_DOC_DOTENV.
op_doc_files() {
    local top
    top="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo >&2 "Run inside the git repo"; exit 1; }
    OP_DOC_EXAMPLE="$top/example.env"
    OP_DOC_DOTENV="$top/.env"
    [[ -f "$OP_DOC_EXAMPLE" ]] || { echo >&2 "Missing $OP_DOC_EXAMPLE"; exit 1; }
}

# Check settings and tools, then find the files.
op_doc_init() {
    [[ -n "${ONEPASSWORD_VAULT:-}" ]] || { echo >&2 "ONEPASSWORD_VAULT not set (see .envrc)"; exit 2; }
    [[ -n "${ONEPASSWORD_DOCUMENT:-}" ]] || { echo >&2 "ONEPASSWORD_DOCUMENT not set (see .envrc)"; exit 2; }
    command -v op >/dev/null || { echo >&2 "op (1Password CLI) required"; exit 1; }
    command -v jq >/dev/null || { echo >&2 "jq required"; exit 1; }
    op_doc_files
}

# Setting names in example.env, in file order. Commented-out settings are skipped.
op_doc_names() {
    sed -nE 's/^([A-Za-z_][A-Za-z0-9_]*)=.*/\1/p' "$OP_DOC_EXAMPLE"
}

# The comment that explains NAME in example.env. A comment covers the
# settings below it, up to the next blank line or comment.
op_doc_comment() {
    awk -v name="$1" '
        /^#/ { if (prev == "setting") buf = ""; sub(/^# ?/, ""); buf = buf $0 "\n"; prev = "comment"; next }
        /^[[:space:]]*$/ { buf = ""; prev = ""; next }
        /^[A-Za-z_][A-Za-z0-9_]*=/ { if (index($0, name "=") == 1) { printf "%s", buf; exit } prev = "setting"; next }
        { buf = ""; prev = "" }
    ' "$OP_DOC_EXAMPLE"
}

# The item as JSON, values included. Fails if it doesn't exist.
op_doc_item() {
    op item get "$ONEPASSWORD_DOCUMENT" --vault "$ONEPASSWORD_VAULT" --format=json
}

# Print JSON {NAME: value} for the settings in example.env, after sourcing the
# given files in order (later files win).
op_doc_values() {
    local names
    names="$(op_doc_names)"
    (
        set -a +u   # like .envrc: an unset $VAR in a value expands to ""
        local f
        for f; do
            # shellcheck source=/dev/null
            source "$f"
        done
        set +a
        # shellcheck disable=SC2086 # one argument per name
        jq -n '$ARGS.positional | map({key: ., value: ($ENV[.] // "")}) | from_entries' --args $names
    )
}

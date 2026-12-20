#!/usr/bin/env bash
# PreToolUse hook: enforces role boundaries for Claude Code agents in this repo.
# Claude Code passes the tool call as JSON on stdin. Exit code 2 blocks the call
# and shows stderr to the agent. Exit 0 means "no objection" (normal permission flow).
#
# Rules are documented in docs/SPEC.md section 6 and AGENTS.md.
# NOTE: Bash command checks are string matching and therefore best-effort.
# Hard guarantees come from branch protection and CI, not from this script.
set -u

deny() {
  echo "BLOCKED by .claude/hooks/enforce-agent-boundaries.sh: $1" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || deny "jq is not installed, so this action cannot be checked. Install jq and retry."

INPUT=$(cat)
AGENT=$(jq -r '.agent_type // empty' <<<"$INPUT")   # empty in the main conversation
TOOL=$(jq -r '.tool_name // empty' <<<"$INPUT")
FILE=$(jq -r '.tool_input.file_path // empty' <<<"$INPUT")
CMD=$(jq -r '.tool_input.command // empty' <<<"$INPUT")

PROJECT="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PROJECT="${PROJECT//\\//}"

# ---------------------------------------------------------------- file edits
if [[ -n "$FILE" ]]; then
  FILE="${FILE//\\//}"
  REL="${FILE#"$PROJECT"/}"
  REL="${REL#./}"

  [[ "$REL" == ../* || "$REL" == */../* ]] && deny "path '$FILE' escapes the project directory."

  # --- rules for every agent (also the main conversation)
  [[ "$REL" == .git/* || "$REL" == */.git/* ]] && deny "never edit anything inside .git/."
  case "$REL" in
    .env|.env.*|*/.env|*/.env.*|*.pem|*.key)
      deny "'$REL' may contain secrets. Configuration comes from environment variables." ;;
  esac
  if [[ "$REL" == src/main/resources/db/migration/* ]] \
     && git -C "$PROJECT" ls-files --error-unmatch -- "$REL" >/dev/null 2>&1; then
    deny "'$REL' is an existing Flyway migration. Never edit it; add a new migration instead."
  fi

  # --- role specific rules
  case "$AGENT" in
    test-agent)
      [[ "$REL" == src/test/* ]] \
        || deny "test-agent may only change files under src/test/. '$REL' is outside. Report the problem instead of fixing production code."
      ;;
    code-agent)
      [[ "$REL" == src/test/*IT.java || "$REL" == src/test/*IT.kt ]] \
        && deny "integration tests (*IT) belong to the test-agent. Hand them over in your report."
      [[ "$REL" == .claude/* || "$REL" == .github/* || "$REL" == docs/SPEC.md ]] \
        && deny "'$REL' is project configuration/spec. Ask the human to change it."
      ;;
    reviewer)
      deny "reviewer is read-only and must not modify files. Put the finding in your review."
      ;;
  esac
fi

# ------------------------------------------------------------------- bash
if [[ "$TOOL" == "Bash" && -n "$CMD" ]]; then
  # --- rules for every agent (also the main conversation)
  push_re='(^|[;&|[:space:]])git[[:space:]]+push([[:space:]]|$)'
  if [[ "$CMD" =~ $push_re ]]; then
    force_re='(--force|--force-with-lease|[[:space:]]-f([[:space:]]|$)|[[:space:]]\+[^[:space:]]+)'
    main_re='([[:space:]:/])(main|master)([[:space:]]|$)'
    [[ "$CMD" =~ $force_re ]] && deny "force pushes are not allowed."
    [[ "$CMD" =~ $main_re ]] && deny "never push to main. Push your branch and open a pull request."
  fi
  commit_re='(^|[;&|[:space:]])git[[:space:]]+commit([[:space:]]|$)'
  if [[ "$CMD" =~ $commit_re ]]; then
    BRANCH=$(git -C "$PROJECT" symbolic-ref --short HEAD 2>/dev/null || true)
    [[ "$BRANCH" == "main" || "$BRANCH" == "master" ]] \
      && deny "you are on '$BRANCH'. Create a branch first; never commit to main."
  fi

  # --- role specific rules
  case "$AGENT" in
    test-agent)
      target_re='(src/main|pom\.xml|build\.gradle|settings\.gradle|db/migration)'
      write_re='(>|[[:space:]]tee[[:space:]]|sed[[:space:]]+-i|perl[[:space:]]+-i|[[:space:]]mv[[:space:]]|[[:space:]]cp[[:space:]]|[[:space:]]rm[[:space:]]|truncate|git[[:space:]]+(checkout|restore|apply))'
      if [[ "$CMD" =~ $target_re && "$CMD" =~ $write_re ]]; then
        deny "test-agent must not modify production code, build files or migrations via the shell either."
      fi
      ;;
    reviewer)
      allow_re='^[[:space:]]*(git[[:space:]]+(diff|log|status|show|blame|ls-files)|ls|cat|head|tail|grep|rg|find|wc|pwd)([[:space:]]|$)'
      bad_re='(>|;|&&|\|\||`|\$\(|[[:space:]]tee[[:space:]]|-exec|-delete)'
      [[ "$CMD" =~ $allow_re ]] || deny "reviewer may only run read-only commands (git diff/log/status/show/blame, ls, cat, grep, find, ...)."
      [[ "$CMD" =~ $bad_re ]] && deny "reviewer commands must be simple and read-only (no redirects, chaining or exec)."
      ;;
  esac
fi

exit 0

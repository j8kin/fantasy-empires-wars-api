#!/usr/bin/env bash
# Self-test for enforce-agent-boundaries.sh. Run: bash .claude/hooks/test-enforce-agent-boundaries.sh
# Needs: bash, jq, git. Uses a throw-away git repo; touches nothing in your project.
set -u
HOOK="$(cd "$(dirname "$0")" && pwd)/enforce-agent-boundaries.sh"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export CLAUDE_PROJECT_DIR="$TMP"
git -C "$TMP" init -q -b feature/x
mkdir -p "$TMP/src/main/resources/db/migration" "$TMP/src/test"
echo "select 1;" > "$TMP/src/main/resources/db/migration/V1__init.sql"
git -C "$TMP" add -A >/dev/null

pass=0; fail=0
# check <expected: allow|block> <description> <agent> <tool> <file_path> <command>
check() {
  local expected="$1" desc="$2" agent="$3" tool="$4" file="$5" cmd="$6"
  local json
  json=$(jq -n --arg a "$agent" --arg t "$tool" --arg f "$file" --arg c "$cmd" \
    '{tool_name:$t, tool_input:({file_path:$f, command:$c} | with_entries(select(.value!=""))), agent_type:$a} | with_entries(select(.value!=""))')
  bash "$HOOK" <<<"$json" >/dev/null 2>&1; local code=$?
  local got=allow; [[ $code -eq 2 ]] && got=block
  if [[ "$got" == "$expected" ]]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $desc (expected $expected, got $got, exit $code)"; fi
}
P="$TMP"

# test-agent
check allow "test-agent edits an integration test"      test-agent Write "$P/src/test/java/a/SaveControllerIT.java" ""
check block "test-agent edits production code"          test-agent Edit  "$P/src/main/java/a/Foo.java" ""
check block "test-agent edits build.gradle"              test-agent Edit  "$P/build.gradle" ""
check block "test-agent edits settings.gradle"           test-agent Edit  "$P/settings.gradle" ""
check block "test-agent edits .claude config"           test-agent Write "$P/.claude/settings.json" ""
check block "test-agent writes prod code through shell" test-agent Bash  "" "echo x > src/main/java/Foo.java"
check allow "test-agent runs the build"                 test-agent Bash  "" "./gradlew check"
check block "test-agent changes build.gradle via shell" test-agent Bash  "" "sed -i s/25/21/ build.gradle"
# code-agent
check allow "code-agent edits production code"          code-agent Edit  "$P/src/main/java/a/Foo.java" ""
check allow "code-agent edits a unit test"              code-agent Write "$P/src/test/java/a/FooTest.java" ""
check block "code-agent writes an integration test"     code-agent Write "$P/src/test/java/a/FooIT.java" ""
check block "code-agent edits SPEC.md"                  code-agent Edit  "$P/docs/SPEC.md" ""
check block "code-agent edits agent config"             code-agent Edit  "$P/.claude/agents/test-agent.md" ""
check block "code-agent edits CI workflow"              code-agent Write "$P/.github/workflows/ci.yml" ""
# reviewer
check block "reviewer edits a file"                     reviewer   Edit  "$P/src/main/java/a/Foo.java" ""
check allow "reviewer runs git diff"                    reviewer   Bash  "" "git diff main...HEAD"
check allow "reviewer greps"                            reviewer   Bash  "" "grep -rn password src/main | head -20"
check block "reviewer redirects output"                 reviewer   Bash  "" "git diff > out.txt"
check block "reviewer runs a build"                     reviewer   Bash  "" "./gradlew check"
check block "reviewer chains commands"                  reviewer   Bash  "" "git status && rm -rf target"
# every agent, also the main conversation
check block "existing Flyway migration edited"          ""         Edit  "$P/src/main/resources/db/migration/V1__init.sql" ""
check allow "new Flyway migration created"              ""         Write "$P/src/main/resources/db/migration/V2__users.sql" ""
check block ".env file"                                 ""         Write "$P/.env" ""
check block "inside .git"                               code-agent Write "$P/.git/config" ""
check block "path escape"                               code-agent Write "$P/src/main/../../etc/x" ""
check block "push to main"                              code-agent Bash  "" "git push origin main"
check block "push HEAD:main"                            ""         Bash  "" "git push origin HEAD:main"
check block "force push"                                code-agent Bash  "" "git push --force origin feature/x"
check block "force push with -f"                        ""         Bash  "" "git push -f origin feature/x"
check allow "push a feature branch"                     code-agent Bash  "" "git push -u origin feature/x"
check allow "branch name containing main"               code-agent Bash  "" "git push -u origin feature/main-menu"
check allow "commit on a feature branch"                code-agent Bash  "" "git commit -m 'Add saves'"
git -C "$TMP" checkout -q -b main
check block "commit on main"                            code-agent Bash  "" "git commit -m 'oops'"
check allow "main conversation edits production code"   ""         Edit  "$P/src/main/java/a/Foo.java" ""

echo "passed: $pass  failed: $fail"
[[ $fail -eq 0 ]]

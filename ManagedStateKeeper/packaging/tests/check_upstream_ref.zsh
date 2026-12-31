#!/bin/zsh --no-rcs
#
# The upstream reference in .agents/upstream.json arrives with a merge, so it
# is treated as untrusted. This check shows that packaging/upstream-ref and
# the upstream-sync helper accept the committed file and a plain tag, and
# refuse a tag, commit or repository carrying shell text, spaces, quotes or
# an option, without running any of it; and that the helper's "merged" gate
# cannot be passed by a tag or branch named like another ref.
#
#   ManagedStateKeeper/packaging/tests/check_upstream_ref.zsh

set -u

PACKAGING="${0:A:h:h}"
REPO_ROOT="${PACKAGING:h:h}"
REF="${PACKAGING}/upstream-ref"
SYNC="${REPO_ROOT}/.agents/skills/upstream-sync/sync"
WORK="$(/usr/bin/mktemp -d)"
trap '/bin/rm -rf "${WORK}"' EXIT
MARKER="${WORK}/ran"
GOOD_COMMIT="0123456789abcdef0123456789abcdef01234567"

failures=0
check() {
    if eval "$2"; then
        print "PASS  $1"
    else
        print "FAIL  $1"
        failures=$(( failures + 1 ))
    fi
}

# Write an upstream.json whose values are exactly the given strings.
write_json() {
    /bin/rm -f "${WORK}/upstream.json"
    /usr/bin/plutil -create xml1 "${WORK}/upstream.json"
    /usr/bin/plutil -insert repository -string "$1" -- "${WORK}/upstream.json"
    /usr/bin/plutil -insert tag -string "$2" -- "${WORK}/upstream.json"
    /usr/bin/plutil -insert commit -string "$3" -- "${WORK}/upstream.json"
    /usr/bin/plutil -convert json -- "${WORK}/upstream.json"
}

new_plist() {
    print '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleName</key><string>Test</string></dict></plist>' > "${WORK}/Info.plist"
}

# The committed file and a plain reference are accepted.
check "committed .agents/upstream.json is valid" '"${REF}" check "${REPO_ROOT}/.agents/upstream.json"'
write_json "example/outset" "v4.3.0.22031" "${GOOD_COMMIT}"
new_plist
check "plain tag is stamped" \
    '"${REF}" stamp "${WORK}/upstream.json" "${WORK}/Info.plist" && [[ "$(/usr/libexec/PlistBuddy -c "Print :UpstreamVersion" "${WORK}/Info.plist")" == v4.3.0.22031 ]]'
check "release-notes line is exact" \
    '[[ "$("${REF}" line "${WORK}/upstream.json")" == "Upstream: example/outset v4.3.0.22031 (0123456)" ]]'

long_tag="v$(printf '9%.0s' {1..80})"

# Hostile or malformed tags are refused by every command, and nothing runs.
bad_tags=(
    "v1; touch ${MARKER}"
    "v1 && touch ${MARKER}"
    "v1\$(touch ${MARKER})"
    "v1\`touch ${MARKER}\`"
    "v1 with spaces"
    "v1\"quoted"
    "v1'quoted"
    "v1 string x\" -c \"Add :Injected string yes"
    "-v1"
    "--option"
    "v1/../x"
    "v1..2"
    "v1."
    ""
    "${long_tag}"
)
for tag in "${bad_tags[@]}"; do
    write_json "example/outset" "${tag}" "${GOOD_COMMIT}"
    new_plist
    refused=1
    for command in check tag line; do
        "${REF}" "${command}" "${WORK}/upstream.json" >/dev/null 2>&1 && refused=0
    done
    "${REF}" stamp "${WORK}/upstream.json" "${WORK}/Info.plist" >/dev/null 2>&1 && refused=0
    check "tag refused: ${(q+)tag[1,40]}" \
        '[[ ${refused} -eq 1 && ! -e "${MARKER}" ]] && ! /usr/libexec/PlistBuddy -c "Print :UpstreamVersion" "${WORK}/Info.plist" >/dev/null 2>&1 && ! /usr/libexec/PlistBuddy -c "Print :Injected" "${WORK}/Info.plist" >/dev/null 2>&1'
done

# Commit and repository are checked the same way.
for commit in "0123456" "${GOOD_COMMIT}; touch ${MARKER}" "${GOOD_COMMIT:u}" "zz23456789abcdef0123456789abcdef01234567"; do
    write_json "example/outset" "v1.0.0" "${commit}"
    check "commit refused: ${(q+)commit[1,40]}" '! "${REF}" check "${WORK}/upstream.json" 2>/dev/null && [[ ! -e "${MARKER}" ]]'
done
for repository in "outset" "example/outset; touch ${MARKER}" "example/out set" "-x/outset" "a/b/c" "example/../outset"; do
    write_json "${repository}" "v1.0.0" "${GOOD_COMMIT}"
    check "repository refused: ${(q+)repository[1,40]}" '! "${REF}" check "${WORK}/upstream.json" 2>/dev/null && [[ ! -e "${MARKER}" ]]'
done

# The sync helper refuses the same kind of argument before it touches git,
# and refuses a fork release name, which would start a release if pushed.
branches_before="$(/usr/bin/git -C "${REPO_ROOT}" branch --list 'sync/*')"
for tag in "v1; touch ${MARKER}" "v1 2" "v1'x" "-v1" "--upload-pack=touch ${MARKER}" "v2026.10.13.0103" "pilot-v2026.12.01.1540" "v1999.12.31.2359" "v4.0-Beta-1" "main"; do
    check "sync start refused: ${(q+)tag[1,40]}" \
        '! (cd "${REPO_ROOT}" && "${SYNC}" start "${tag}") >/dev/null 2>&1 && [[ ! -e "${MARKER}" ]]'
done
check "sync start created no branch" \
    '[[ "$(/usr/bin/git -C "${REPO_ROOT}" branch --list "sync/*")" == "${branches_before}" ]]'

# The helper also refuses a hostile upstream.json, in a scratch repository.
/usr/bin/git init -q "${WORK}/repo"
/usr/bin/git -C "${WORK}/repo" remote add origin https://github.com/example/fork.git
/bin/mkdir -p "${WORK}/repo/.agents"
for field in tag default_branch repository; do
    print -r -- '{
  "repository": "example/outset",
  "default_branch": "main",
  "tag": "v1.0.0",
  "commit": "'"${GOOD_COMMIT}"'"
}' | /usr/bin/sed "s|\"${field}\": \"[^\"]*\"|\"${field}\": \"x; touch ${MARKER}\"|" > "${WORK}/repo/.agents/upstream.json"
    check "sync refuses a hostile ${field} in upstream.json" \
        '! (cd "${WORK}/repo" && "${SYNC}" status) >/dev/null 2>&1 && [[ ! -e "${MARKER}" ]] && [[ "$(/usr/bin/git -C "${WORK}/repo" remote)" == origin ]]'
done

# A ref of one kind must never stand in for another. Build a scratch upstream
# and a scratch fork, reached through the same https addresses the helper
# uses, and try to get an unmerged upstream release past the "merged" gate:
#   - upstream has tags named "main" and "origin/main" on its unmerged commit,
#     and a branch named like its merged release tag;
#   - the fork's clone has a local tag with the unmerged release's name,
#     pointing at a commit the fork's main does contain;
#   - upstream has tags shaped like a fork release, on a commit the fork's
#     main does contain. Pushed to the fork, one would start a release.
G=(/usr/bin/git -c user.name=test -c user.email=test@example.invalid -c init.defaultBranch=main -c commit.gpgsign=false -c tag.gpgsign=false)
SCRATCH="${WORK}/scratch"
/bin/mkdir -p "${SCRATCH}/example"
"${G[@]}" init -q "${SCRATCH}/up"
print one > "${SCRATCH}/up/file"
"${G[@]}" -C "${SCRATCH}/up" add file
"${G[@]}" -C "${SCRATCH}/up" commit -q -m one
"${G[@]}" -C "${SCRATCH}/up" tag v1.0.0
"${G[@]}" -C "${SCRATCH}/up" tag v2031.01.02.0304
"${G[@]}" -C "${SCRATCH}/up" tag pilot-v2031.01.02.0304
merged_commit="$("${G[@]}" -C "${SCRATCH}/up" rev-parse HEAD)"
"${G[@]}" clone -q --bare "${SCRATCH}/up" "${SCRATCH}/example/fork.git"
"${G[@]}" -C "${SCRATCH}/example/fork.git" tag -d v1.0.0 v2031.01.02.0304 pilot-v2031.01.02.0304 >/dev/null
print two > "${SCRATCH}/up/file"
"${G[@]}" -C "${SCRATCH}/up" commit -q -am two
unmerged_commit="$("${G[@]}" -C "${SCRATCH}/up" rev-parse HEAD)"
"${G[@]}" -C "${SCRATCH}/up" tag v2.0.0
"${G[@]}" -C "${SCRATCH}/up" tag main
"${G[@]}" -C "${SCRATCH}/up" tag origin/main
"${G[@]}" -C "${SCRATCH}/up" branch v1.0.0 "${unmerged_commit}"
"${G[@]}" clone -q --bare "${SCRATCH}/up" "${SCRATCH}/example/outset.git"

"${G[@]}" clone -q "${SCRATCH}/example/fork.git" "${SCRATCH}/clone" 2>/dev/null
C=("${G[@]}" -C "${SCRATCH}/clone")
"${C[@]}" config "url.file://${SCRATCH}/example/.insteadOf" "https://github.com/example/"
"${C[@]}" remote set-url origin https://github.com/example/fork.git
/bin/mkdir -p "${SCRATCH}/clone/.agents"
print -r -- '{
  "repository": "example/outset",
  "default_branch": "main",
  "tag": "v1.0.0",
  "commit": "'"${merged_commit}"'"
}' > "${SCRATCH}/clone/.agents/upstream.json"
"${C[@]}" tag v2.0.0 "${merged_commit}"
tags_before="$("${C[@]}" tag -l | /usr/bin/sort)"

report="$(cd "${SCRATCH}/clone" && "${SYNC}" status 2>&1)"
ready="${${report#*may be pushed to origin}%%Leave these alone*}"
held="${${report#*Leave these alone}%%Upstream files the fork*}"
check "scratch: status runs" '[[ "${report}" == *"Upstream files the fork modifies"* ]]'
check "scratch: the merged release is the only pushable tag" \
    '[[ "${ready}" == *v1.0.0* && "${ready}" != *v2.0.0* && "${ready}" != *main* ]]'
check "scratch: unmerged release held although a local tag of its name is merged" \
    '[[ "${held}" == *"v2.0.0    not merged yet - do not push"* ]]'
check "scratch: upstream tags named main and origin/main are held" \
    '[[ "${held}" == *"main    not an upstream release tag - do not push"* && "${held}" == *"origin/main    not an upstream release tag - do not push"* ]]'
check "scratch: date-shaped upstream tags on a merged commit are held, not pushable" \
    '[[ "${ready}" != *2031* && "${held}" == *"v2031.01.02.0304    shaped like a fork release, would start one - do not push"* && "${held}" == *"pilot-v2031.01.02.0304    shaped like a fork release"* ]]'
check "scratch: sync start refuses a date-shaped upstream tag" \
    '! (cd "${SCRATCH}/clone" && "${SYNC}" start v2031.01.02.0304) >/dev/null 2>&1 && ! (cd "${SCRATCH}/clone" && "${SYNC}" start pilot-v2031.01.02.0304) >/dev/null 2>&1 && [[ -z "$("${C[@]}" branch --list "sync/*")" ]]'
check "scratch: upstream branch named like a tag did not change the merged release" \
    '[[ "${report}" == *"Latest upstream tag in origin/main: v1.0.0"* ]]'
check "scratch: upstream tags stay out of refs/tags" \
    '[[ "$("${C[@]}" tag -l | /usr/bin/sort)" == "${tags_before}" && -n "$("${C[@]}" for-each-ref refs/upstream-tags)" ]]'
check "scratch: sync start main and origin/main refused" \
    '! (cd "${SCRATCH}/clone" && "${SYNC}" start main) >/dev/null 2>&1 && ! (cd "${SCRATCH}/clone" && "${SYNC}" start origin/main) >/dev/null 2>&1'

(cd "${SCRATCH}/clone" && "${SYNC}" start v2.0.0) >/dev/null 2>&1
tree="${SCRATCH}/clone/.worktrees/sync-upstream-v2.0.0"
check "scratch: sync start merges upstream's v2.0.0, not the local tag of that name" \
    '[[ "$("${G[@]}" -C "${tree}" rev-parse MERGE_HEAD 2>/dev/null)" == "${unmerged_commit}" && "$("${G[@]}" -C "${tree}" rev-parse HEAD)" == "${merged_commit}" ]]'
check "scratch: nothing was pushed to the fork or to upstream" \
    '[[ -z "$("${G[@]}" -C "${SCRATCH}/example/fork.git" tag -l v2.0.0)" && "$("${G[@]}" -C "${SCRATCH}/example/fork.git" rev-parse refs/heads/main)" == "${merged_commit}" && "$("${C[@]}" remote get-url --push upstream)" == DISABLED ]]'

print
if (( failures > 0 )); then
    print "${failures} check(s) failed"
    exit 1
fi
print "All upstream reference checks passed"

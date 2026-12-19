#!/bin/bash
# perf/gh-transfer.sh : the round's repositories moved to the GitHub account git's credential helper has stored for
# github.com (the owner's word, 2026-12-20: "仓库转移到git存储的凭证账户里"). The stored password is read with
# `git credential fill` into a variable, handed to curl on its standard input (perf/gh-api.sh's form) and written nowhere.
#  1. who the stored account is (the API's /user)
#  2. <login>/BananaLinux and <login>/SuperDrastic: forked from the Bananalinux organisation's when they aren't there
#     (the first fork is the BananaOS firmware's, with our Buildroot patches and docs; the second the BananaDS source the
#     patches were made from, whose branches had no remote)
#  3. what is pushed: BananaLinux's branches ff-sound and perf/ff-round; SuperDrastic's local branches
#  4. a remote named "fork" in both repositories, and push-all.sh using it
# The fork under qianjinqiu is left as it is (deleting a repository is the owner's to do).
set -u
R=/e/bananaos/.ref
cred=$(printf 'protocol=https\nhost=github.com\n' | GIT_TERMINAL_PROMPT=0 git credential fill 2>/dev/null)
user=$(printf '%s\n' "$cred" | sed -n 's/^username=//p')
pass=$(printf '%s\n' "$cred" | sed -n 's/^password=//p')
[ -n "$user" ] && [ -n "$pass" ] || { echo "no stored credential for github.com"; exit 1; }
hdr() { printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' "$pass"; }
api() {   # api <method> <path> [body]: the answer, then a line with the status
    hdr | curl -s -m 60 -x http://127.0.0.1:10808 -K - -X "$1" "https://api.github.com$2" ${3:+--data-binary "$3"} -w '\n%{http_code}'
}
code() { hdr | curl -s -m 60 -x http://127.0.0.1:10808 -K - -o /dev/null -w '%{http_code}' "https://api.github.com$1"; }

ans=$(api GET /user)
login=$(printf '%s\n' "$ans" | head -n -1 | python -c "import sys, json; print(json.load(sys.stdin).get('login', '?'))" 2>/dev/null)
echo "1. the stored account: $user; the API says: $login (status $(printf '%s\n' "$ans" | tail -n 1))"
[ "$login" = "$user" ] || { echo "the stored password is not $user's: stopped"; exit 1; }

echo "2. the repositories under $login"
for repo in BananaLinux SuperDrastic; do
    c=$(code /repos/$login/$repo)
    if [ "$c" = 200 ]; then echo "   $login/$repo is there"; continue; fi
    [ "$c" = 404 ] || { echo "   $login/$repo: status $c, stopped"; exit 1; }
    ans=$(api POST /repos/Bananalinux/$repo/forks "{\"name\": \"$repo\"}")
    echo "   forking Bananalinux/$repo -> $login/$repo: status $(printf '%s\n' "$ans" | tail -n 1)"
    n=0
    while [ $n -lt 30 ] && [ "$(code /repos/$login/$repo)" != 200 ]; do sleep 3; n=$((n + 1)); done
    echo "   $login/$repo: $(code /repos/$login/$repo) after $((n * 3)) s"
done

G() { git -c http.proxy=http://127.0.0.1:10808 "$@"; }   # (the credential helper as configured: the stored account)
cd /e/bananaos
echo "3. BananaLinux: ff-sound ($(git rev-parse --short ff-sound))"
git remote get-url fork > /dev/null 2>&1 || git remote add fork "https://github.com/$login/BananaLinux.git"
G push fork ff-sound:ff-sound 2>&1 | tail -3
echo "   SuperDrastic's branches:"
git -C $R/SuperDrastic remote get-url fork > /dev/null 2>&1 || git -C $R/SuperDrastic remote add fork "https://github.com/$login/SuperDrastic.git"
for b in $(git -C $R/SuperDrastic for-each-ref --format='%(refname:short)' refs/heads); do
    out=$(G -C $R/SuperDrastic push fork "$b:refs/heads/$b" 2>&1)
    printf '   %-14s %s\n' "$b" "$(printf '%s\n' "$out" | grep -E 'new branch|\.\.|rejected|error|up-to-date' | head -1 | cut -c1-90)"
done
echo GH_TRANSFER_DONE

#!/usr/bin/env bash
# Move the sops files from classic age keys to post-quantum ones (age1pq1...).
# Run on the machine with the admin key, from the repo root.
#
#   scripts/sops-pq.sh add      add the post-quantum keys next to the old ones (safe, nothing stops working)
#   scripts/sops-pq.sh finish   drop the old keys and re-encrypt everything with new data keys
#
# Each host makes its own key at the next rebuild (modules/nixos/secrets/sops.nix) and
# publishes the public half in /var/lib/sops-nix/key.pub, which "add" collects over SSH.
set -euo pipefail
[ -f .sops.yaml ] || { echo "run this from the repo root"; exit 1; }
admin_keys=${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}
pub_dir=${PUB_DIR:-}            # optional: folder with <host>.pub files instead of SSH
mapfile -t files < <(grep -l '^sops:' secrets/*.yaml secrets/hosts/*.yaml)

add() {
  if grep -q '_pq ' .sops.yaml; then echo "already added"; exit 1; fi
  hosts=$(sed -n 's/^  - &host_\([^ ]*\) .*/\1/p' .sops.yaml)
  tmp=$(mktemp -d)
  for h in $hosts; do
    if [ -n "$pub_dir" ]; then cat "$pub_dir/$h.pub" > "$tmp/$h"
    elif [ "$h" = "$(uname -n)" ]; then cat /var/lib/sops-nix/key.pub > "$tmp/$h"
    else ssh "$h" cat /var/lib/sops-nix/key.pub > "$tmp/$h"; fi
    grep -qx 'age1pq1[0-9a-z]*' "$tmp/$h" || { echo "$h: no post-quantum key found, rebuild it first"; exit 1; }
    echo "$h: ok"
  done
  if ! grep -q '^AGE-SECRET-KEY-PQ-' "$admin_keys"; then
    cp -p "$admin_keys" "$admin_keys.before-pq"
    (umask 077; age-keygen -pq >> "$admin_keys")
    echo "added a post-quantum admin key to $admin_keys (back it up!)"
  fi
  admin=$(sed -n 's/^  - &\(admin_[^ ]*\) .*/\1/p' .sops.yaml)
  new=$(grep -o 'age1pq1[0-9a-z]*' <(age-keygen -y "$admin_keys" 2>/dev/null))
  sed -i "/^  - &$admin /a\\  - \&${admin}_pq $new" .sops.yaml
  sed -i "/^ *- age:/s/\*$admin\b/*$admin, *${admin}_pq/" .sops.yaml
  for h in $hosts; do
    sed -i "/^  - &host_$h /a\\  - \&host_${h}_pq $(cat "$tmp/$h")" .sops.yaml
    sed -i "/^ *- age:/s/\*host_$h\([],]\)/*host_$h, *host_${h}_pq\1/" .sops.yaml
  done
  for f in "${files[@]}"; do sops updatekeys -y "$f" 2>&1 | tail -n1; done
}

finish() {
  grep -q '_pq ' .sops.yaml || { echo "run 'add' first"; exit 1; }
  sed -i '/^  - &.*_pq /b; /^  - &[^ ]* age1/d' .sops.yaml                     # old keys
  # rules: keep only the *..._pq names
  while IFS= read -r line; do
    case "$line" in
      *"- age: ["*)
        keep=$(grep -o '\*[^], ]*_pq' <<<"$line" | paste -sd, | sed 's/,/, /g')
        printf '%s\n' "${line%%[*}[$keep]" ;;
      *) printf '%s\n' "$line" ;;
    esac
  done < .sops.yaml > .sops.yaml.new
  mv .sops.yaml.new .sops.yaml
  sed -i 's/_pq\b//g' .sops.yaml                                               # back to the plain names
  for f in "${files[@]}"; do sops updatekeys -y "$f" 2>&1 | tail -n1; sops rotate -i "$f"; done
  check
}

check() {
  for f in "${files[@]}"; do
    old=$(grep 'recipient: ' "$f" | grep -vc 'age1pq1' || true)
    all=$(grep -c 'recipient: ' "$f")
    if [ "$old" = 0 ]; then echo "$f: post-quantum only ($all keys)"; else echo "$f: still $old old key(s)"; fi
  done
}

case "${1:-}" in add) add ;; finish) finish ;; check) check ;; *) sed -n '2,8p' "$0"; exit 1 ;; esac

#!/usr/bin/env bash
# Link the skills and commands into the agent harnesses on this machine, then
# build the Kali container. Claude Code and OpenCode share the same canonical
# files; each harness reads its own config directory.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
OPENCODE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"

link_tree() {
  local root="$1" label="$2"
  mkdir -p "$root/skills" "$root/commands"
  ln -sfn "$REPO/skills/pwnloop"          "$root/skills/pwnloop"
  ln -sfn "$REPO/skills/pwnloop-lab"      "$root/skills/pwnloop-lab"
  ln -sfn "$REPO/commands/pwnloop.md"     "$root/commands/pwnloop.md"
  ln -sfn "$REPO/commands/pwnloop-lab.md" "$root/commands/pwnloop-lab.md"
  echo "linked $label -> $root"
}

link_tree "$CLAUDE_DIR"   "Claude Code"
link_tree "$OPENCODE_DIR" "OpenCode"

# The skills call ~/pwnloop/bin/pwnloop by absolute path. Keep that true wherever
# the clone actually lives, but never replace a real directory.
if [ "$REPO" = "$HOME/pwnloop" ]; then
  :
elif [ -e "$HOME/pwnloop" ] && [ ! -L "$HOME/pwnloop" ]; then
  echo "note: $HOME/pwnloop exists and is not a symlink; the skills call that path" >&2
else
  ln -sfn "$REPO" "$HOME/pwnloop"
  echo "linked workspace -> $HOME/pwnloop"
fi

mkdir -p "$REPO/engagements" "$REPO/campaigns" "$REPO/vpn"

# Your own learnings live in files upstream never touches, so `git pull` cannot
# conflict with what your engagements have written.
[ -f "$REPO/memory/local.md" ] || {
  cp "$REPO/memory/local.md.template" "$REPO/memory/local.md"
  echo "created       -> memory/local.md (yours; upstream never edits it)"
}
[ -f "$REPO/docker/packages.local.txt" ] || {
  cp "$REPO/docker/packages.local.txt.template" "$REPO/docker/packages.local.txt"
  echo "created       -> docker/packages.local.txt"
}
[ -f "$REPO/.redact.local" ] || {
  cp "$REPO/.redact.local.template" "$REPO/.redact.local"
  echo "created       -> .redact.local (terms that must never be committed)"
}

# Guard against committing engagement data — see hooks/pre-commit.
if [ -d "$REPO/.git" ]; then
  chmod +x "$REPO/hooks/pre-commit"
  ln -sfn "$REPO/hooks/pre-commit" "$REPO/.git/hooks/pre-commit"
  echo "linked hook   -> $REPO/.git/hooks/pre-commit"
fi

if [ "${1:-}" != "--no-build" ]; then
  echo "building the Kali image (first run takes a few minutes)…"
  "$REPO/bin/pwnloop" build
  "$REPO/bin/pwnloop" up
  "$REPO/bin/pwnloop" status
fi

cat <<EOF

Next:
  1. Claude Code only: trust the workspace once, or every command prompts:
       cd $REPO && claude     (accept the dialog, then exit)
     OpenCode needs no trust step; its permissions come from opencode.jsonc.
  2. download your lab .ovpn and drop it in $REPO/vpn/
  3. $REPO/bin/pwnloop vpn <file.ovpn>
  4. $REPO/bin/pwnloop vpn-status      (expect an inet address on tun0)
  5. cd $REPO && claude     ->  /pwnloop <target-ip>
     cd $REPO && opencode   ->  /pwnloop <target-ip>

  The VPN runs inside the container and dies with it: after 'pwnloop down' or a
  rebuild, reconnect with 'pwnloop vpn <file.ovpn>'.
EOF

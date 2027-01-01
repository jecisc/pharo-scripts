#!/bin/bash
# Links the skills into the global skill folders:
# - the personal skills in ~/Library/Preferences/pharo/ai-agents-resources/skills, for Claude Code and opencode
# - the Pharo MCP skills in the Evref-BL/MCP clone, when that clone exists, for opencode only: Claude Code gets them from the pharo-agent plugin
set -euo pipefail

PERSONAL_SKILLS="$HOME/Library/Preferences/pharo/ai-agents-resources/skills"
MCP_SKILLS="$HOME/Library/Preferences/pharo/GitRepositories/Evref-BL/MCP/templates/pharo-skills"
CLAUDE_SKILLS="$HOME/.claude/skills"
OPENCODE_SKILLS="$HOME/.config/opencode/skills"

for src in "$PERSONAL_SKILLS" "$MCP_SKILLS"; do
  if [ ! -d "$src" ]; then
    echo "SKIP $src does not exist"
    continue
  fi
  targets=("$OPENCODE_SKILLS")
  [ "$src" = "$MCP_SKILLS" ] || targets+=("$CLAUDE_SKILLS")
  for dir in "$src"/*/; do
    [ -f "${dir}SKILL.md" ] || continue
    name=$(basename "$dir")
    for target in "${targets[@]}"; do
      mkdir -p "$target"
      link="$target/$name"
      if [ -e "$link" ] && [ ! -L "$link" ]; then
        echo "SKIP $link exists and is not a symlink; not touching it"
        continue
      fi
      ln -sfn "${dir%/}" "$link"
      echo "linked $link -> ${dir%/}"
    done
  done
done

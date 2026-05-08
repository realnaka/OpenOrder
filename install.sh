#!/usr/bin/env bash
# OpenOrder installer
#   - auto-detects installed AI agents
#   - symlinks SKILL.md / AGENTS.md to each agent's expected location
#   - initializes an empty wiki at ${OPENORDER_HOME:-$HOME/openorder}
#
# Usage:
#   ./install.sh                       # install for all detected agents
#   ./install.sh --home ~/my-wiki      # custom wiki home
#   ./install.sh --dry-run             # show what would be done
#   ./install.sh --uninstall           # remove all symlinks (wiki untouched)

set -euo pipefail

# ---- locate the repo (where SKILL.md lives) ----
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_FILE="$REPO_DIR/SKILL.md"
AGENTS_FILE="$REPO_DIR/AGENTS.md"

if [[ ! -f "$SKILL_FILE" ]]; then
  echo "❌ SKILL.md not found at $SKILL_FILE" >&2
  exit 1
fi

# ---- args ----
WIKI_HOME="${OPENORDER_HOME:-$HOME/openorder}"
DRY_RUN=0
UNINSTALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --home)        WIKI_HOME="$2"; shift 2 ;;
    --dry-run)     DRY_RUN=1; shift ;;
    --uninstall)   UNINSTALL=1; shift ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

run() {
  if (( DRY_RUN )); then
    printf '  [dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

# ---- detect / install per agent ----
SKILL_NAME="openorder"

declare -a INSTALLED=()
declare -a SKIPPED=()

install_for_agent() {
  local label="$1" target_dir="$2" target_kind="$3"
  # target_kind: "skill_dir" (mkdir + symlink SKILL.md inside) | "agent_md" (single AGENTS.md file)

  local parent
  parent="$(dirname "$target_dir")"

  if (( UNINSTALL )); then
    if [[ -e "$target_dir" || -L "$target_dir" ]]; then
      printf '  ↺ removing %s (%s)\n' "$target_dir" "$label"
      run rm -rf "$target_dir"
    fi
    return
  fi

  if [[ ! -d "$parent" ]]; then
    SKIPPED+=("$label (parent $parent not found)")
    return
  fi

  case "$target_kind" in
    skill_dir)
      # symlink the whole repo dir as <agent_root>/openorder
      if [[ -e "$target_dir" || -L "$target_dir" ]]; then
        printf '  ↻ replacing existing %s\n' "$target_dir"
        run rm -rf "$target_dir"
      fi
      run ln -snf "$REPO_DIR" "$target_dir"
      INSTALLED+=("$label → $target_dir")
      ;;
    agent_md)
      # symlink AGENTS.md as a single file
      if [[ -e "$target_dir" || -L "$target_dir" ]]; then
        printf '  ↻ replacing existing %s\n' "$target_dir"
        run rm -f "$target_dir"
      fi
      run mkdir -p "$(dirname "$target_dir")"
      run ln -snf "$AGENTS_FILE" "$target_dir"
      INSTALLED+=("$label → $target_dir")
      ;;
  esac
}

echo "OpenOrder installer"
echo "==================="
echo "  Repo:      $REPO_DIR"
echo "  Wiki home: $WIKI_HOME"
[[ $DRY_RUN -eq 1 ]] && echo "  Mode:      DRY RUN (no changes)"
[[ $UNINSTALL -eq 1 ]] && echo "  Mode:      UNINSTALL"
echo

echo "Step 1/2: Wiring agents..."

# --- Claude Code ---
install_for_agent "Claude Code"  "$HOME/.claude/skills/$SKILL_NAME"            skill_dir

# --- Cursor (IDE + CLI share the same user-level skills dir) ---
install_for_agent "Cursor"       "$HOME/.cursor/skills-cursor/$SKILL_NAME"     skill_dir

# --- Codex CLI (OpenAI) ---
install_for_agent "Codex CLI"    "$HOME/.codex/skills/$SKILL_NAME"             skill_dir

# --- Hermes Agent (NousResearch) ---
install_for_agent "Hermes"       "$HOME/.hermes/skills/$SKILL_NAME"            skill_dir

# --- OpenCode (sst) ---
install_for_agent "OpenCode"     "$HOME/.config/opencode/agent/openorder.md"   agent_md

# --- OpenClaw ---
install_for_agent "OpenClaw"     "$HOME/.openclaw/skills/$SKILL_NAME"          skill_dir

# --- Aider (project-local CONVENTIONS.md is opt-in per project; skip global) ---
echo "  ℹ Aider uses project-local CONVENTIONS.md — see docs/compatibility.md"

echo

# ---- init wiki home ----
if (( ! UNINSTALL )); then
  echo "Step 2/2: Initializing wiki at $WIKI_HOME ..."
  run mkdir -p "$WIKI_HOME"/{raw/earnings,raw/articles,raw/filings,raw/research-notes,companies,industries,frameworks,earnings,portfolios,templates}

  # seed files (only if missing — never overwrite user data)
  for src in INDEX.md log.md README.md raw-README.md; do
    case "$src" in
      INDEX.md)      dst="$WIKI_HOME/INDEX.md";          ex="$REPO_DIR/examples/INDEX.example.md" ;;
      log.md)        dst="$WIKI_HOME/log.md";            ex="$REPO_DIR/examples/log.example.md" ;;
      README.md)     dst="$WIKI_HOME/README.md";         ex="$REPO_DIR/examples/wiki-README.example.md" ;;
      raw-README.md) dst="$WIKI_HOME/raw/README.md";     ex="$REPO_DIR/examples/raw-README.example.md" ;;
    esac
    if [[ -e "$dst" ]]; then
      printf '  ✓ keeping existing %s\n' "$dst"
    elif [[ -f "$ex" ]]; then
      run cp "$ex" "$dst"
      printf '  + seeded %s\n' "$dst"
    fi
  done

  # seed templates (only if missing)
  for tpl in company-template.md earnings-template.md; do
    dst="$WIKI_HOME/templates/$tpl"
    src="$REPO_DIR/examples/$tpl"
    if [[ -e "$dst" ]]; then
      printf '  ✓ keeping existing %s\n' "$dst"
    elif [[ -f "$src" ]]; then
      run cp "$src" "$dst"
      printf '  + seeded %s\n' "$dst"
    fi
  done

  # init git in wiki home (silent if already a repo)
  if [[ ! -d "$WIKI_HOME/.git" ]]; then
    run bash -c "cd '$WIKI_HOME' && git init -q -b main 2>/dev/null && {
      echo '.DS_Store'  > .gitignore
      echo '*.pdf'     >> .gitignore
      echo '*.zip'     >> .gitignore
      echo '.obsidian/workspace*' >> .gitignore
    } || true"
  fi
fi

echo
echo "==================="
if (( UNINSTALL )); then
  echo "Uninstall complete. Wiki at $WIKI_HOME left untouched."
else
  if [[ ${#INSTALLED[@]} -gt 0 ]]; then
    echo "✓ Installed for:"
    for line in "${INSTALLED[@]}"; do
      echo "    - $line"
    done
  fi
  if [[ ${#SKIPPED[@]} -gt 0 ]]; then
    echo "○ Skipped:"
    for line in "${SKIPPED[@]}"; do
      echo "    - $line"
    done
  fi
  echo
  echo "Next steps:"
  echo "  1. Open a fresh AI chat session and say: \"AAPL latest earnings — what do you think?\""
  echo "     (Any ticker / industry keyword should auto-trigger the skill.)"
  echo "  2. Browse your wiki:        ls $WIKI_HOME"
  echo "  3. Optional Obsidian vault: open Obsidian → 'Open folder as vault' → $WIKI_HOME"
  echo "  4. Set OPENORDER_HOME in your shell rc if you want a non-default path."
fi

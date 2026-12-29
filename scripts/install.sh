#!/usr/bin/env bash
# =============================================================================
# AI Agents & Skills Installer
# =============================================================================
# Installs agents and skills from this repo into the config directory of your
# chosen AI tool: Claude Code, GitHub Copilot, Amazon Q / Kiro, or Codex CLI.
#
# Each tool has different conventions:
#   Claude Code  — agents:   ~/.claude/agents/<name>.md
#                  commands: ~/.claude/commands/<name>.md
#                  rules:    ~/.claude/rules/<name>.md + @-imports in ~/.claude/CLAUDE.md
#                  skills:   ~/.claude/skills/<name>/SKILL.md
#   Copilot      — agents:   <home>/.copilot/agents/<name>.md
#                  commands: <home>/.copilot/prompts/<name>.prompt.md  (VS Code slash cmds)
#                  rules:    <home>/.copilot/instructions/<name>.instructions.md
#                  skills:   <home>/.copilot/skills/<name>/SKILL.md
#   Kiro         — agents:   <home>/.kiro/agents/<name>.md + <name>.json sidecar
#                  rules:    <home>/.kiro/steering/<name>.md (inclusion: always)
#                  skills:   <home>/.kiro/skills/<name>/SKILL.md
#                  commands: no equivalent — skipped
#   Codex CLI    — agents:   <home>/.codex/agents/<name>.toml (Codex's native custom-agent
#                             format; the Claude `model` field is dropped, Codex picks its own)
#                  rules:    <home>/.codex/AGENTS.md, rules inlined in place of Claude's
#                             @-imports (Codex's AGENTS.md has no import syntax), plus
#                             <home>/.codex/config.toml raising project_doc_max_bytes so the
#                             combined file isn't truncated at Codex's 32 KiB default
#                  skills:   <home>/.agents/skills/<name>/SKILL.md (Codex's current global
#                             skill path, not the legacy ~/.codex/skills)
#                  commands: installed as skills too — Codex removed its prompts/-based
#                             slash commands in CLI 0.117 with no direct replacement
#
# Usage (interactive):
#   bash scripts/install.sh
#
# Usage (non-interactive):
#   bash scripts/install.sh --tool claude
#   bash scripts/install.sh --tool copilot --dir ~/my-workspace
#   bash scripts/install.sh --tool kiro    --dir ~/my-workspace
#   bash scripts/install.sh --tool codex   --dir ~/my-workspace
#
# --with-plugins (Claude Code only): also registers and installs every
#   external Claude Code plugin listed in plugins.txt, via the `claude plugin`
#   CLI. Opt-in — these are third-party plugins (native binaries, their own
#   marketplaces), a different trust tier from the vendored agents/skills/
#   rules above.
#   bash scripts/install.sh --tool claude --with-plugins
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
AGENTS_DIR="$REPO_DIR/agents"
COMMANDS_DIR="$REPO_DIR/commands"
SKILLS_DIR="$REPO_DIR/skills"
RULES_DIR="$REPO_DIR/rules"
HOOKS_DIR="$REPO_DIR/scripts/hooks"
CLAUDE_CONFIG_DIR="$REPO_DIR/claude"
CODEX_CONFIG_DIR="$REPO_DIR/codex"
STATUSLINE_SRC="$REPO_DIR/scripts/statusline.sh"

BOLD="\033[1m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
CYAN="\033[0;36m"
RED="\033[0;31m"
RESET="\033[0m"

info()    { echo -e "${CYAN}[INFO]${RESET}  $1"; }
success() { echo -e "${GREEN}[OK]${RESET}    $1"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $1"; }
error()   { echo -e "${RED}[ERROR]${RESET} $1" >&2; exit 1; }
header()  { echo -e "\n${BOLD}$1${RESET}"; echo "$(printf '─%.0s' {1..60})"; }

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

# Extract a single-line YAML frontmatter field value.
# Returns empty string if field not found or no frontmatter.
frontmatter_field() {
  local file="$1" field="$2"
  awk -v field="$field" '
    /^---$/ { fence++; if (fence == 2) exit; next }
    fence == 1 && $0 ~ ("^" field ": ") {
      sub("^" field ": *", "")
      print
      exit
    }
  ' "$file"
}

# Get the agent name: frontmatter `name:` field, else the filename stem.
agent_name() {
  local file="$1"
  local name
  name=$(frontmatter_field "$file" "name")
  [[ -z "$name" ]] && name=$(basename "$file" .md)
  echo "$name"
}

# Get the agent description: frontmatter `description:` field, else first
# non-empty, non-YAML line of the file body (truncated to 200 chars).
agent_description() {
  local file="$1"
  local desc
  desc=$(frontmatter_field "$file" "description")
  if [[ -z "$desc" ]]; then
    desc=$(grep -m1 '^[A-Za-z]' "$file" | head -c 200)
  fi
  echo "$desc"
}

# Strip a leading YAML frontmatter block (--- ... ---) if the file starts
# with one. A file with no frontmatter passes through unchanged.
strip_frontmatter() {
  local file="$1"
  awk '
    NR==1 && /^---$/ { infm=1; next }
    infm && /^---$/ { infm=0; next }
    infm { next }
    { print }
  ' "$file"
}

# Escape a string for use as a JSON value (handles backslash, double-quote,
# and the most common control characters). TOML basic strings use the same
# escapes for backslash/quote/tab, so this doubles as the TOML escaper below.
json_escape() {
  printf '%s' "$1" \
    | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/\\t/g' \
    | tr -d '\r'
}

# Find all agent source files (exclude README.md), sorted. Scoped to
# depth 2 (agents/<category>/<name>.md) so reference material that lives
# deeper — e.g. agents/ai/reference/*.md — is never installed as an agent.
find_agents() {
  find "$AGENTS_DIR" -maxdepth 2 -name "*.md" ! -name "README.md" -print0 | sort -z
}

# Find all command .md files (exclude README.md), sorted.
find_commands() {
  find "$COMMANDS_DIR" -name "*.md" ! -name "README.md" -print0 | sort -z
}

# Find all skill SKILL.md files, sorted.
find_skills() {
  find "$SKILLS_DIR" -name "SKILL.md" -print0 | sort -z
}

# Find all rule .md files (exclude README.md), sorted.
find_rules() {
  find "$RULES_DIR" -maxdepth 1 -name "*.md" ! -name "README.md" -print0 | sort -z
}

# Copy an agent file to dest, injecting minimal frontmatter if the source
# has none (e.g. bare persona files with no --- block).
write_agent() {
  local src="$1" dest="$2" name="$3"
  if [[ -n "$(frontmatter_field "$src" "name")" ]]; then
    cp "$src" "$dest"
  else
    local desc
    desc=$(grep -m1 '^[A-Za-z]' "$src" | head -c 200)
    { printf -- '---\nname: %s\ndescription: %s\nmodel: claude-sonnet-4-6\n---\n\n' \
        "$name" "$desc"
      cat "$src"
    } > "$dest"
  fi
}

# Remove an entry in $dir only if THIS installer put it there on a prior run
# and no longer lists it in the newline-separated $expected_list — so stale
# skills/agents/rules/commands this repo removed from source don't linger,
# without ever touching something another tool's installer wrote into the
# same directory (e.g. a standalone skill installed alongside this repo's).
# Tracks what it installed last time in $dir/.ai-manifest, a dotfile the `*`
# glob below never matches. A directory with no manifest yet (first run after
# this tracking was added, or a directory this installer has never managed)
# skips pruning once rather than guess which entries are safe to remove.
prune_dir() {
  local dir="$1" expected_list="$2"
  [[ -d "$dir" ]] || return 0
  local manifest="$dir/.ai-manifest"

  if [[ ! -f "$manifest" ]]; then
    warn "  no install manifest yet in $dir — skipping prune this run (prunes normally from the next run on)"
  else
    local previously_installed
    previously_installed=$(cat "$manifest")
    local entry name
    for entry in "$dir"/*; do
      [[ -e "$entry" ]] || continue
      name=$(basename "$entry")
      if grep -Fxq "$name" <<<"$previously_installed" && ! grep -Fxq "$name" <<<"$expected_list"; then
        rm -rf "$entry"
        warn "  pruned stale: $name"
      fi
    done
  fi

  printf '%s' "$expected_list" > "$manifest"
}

# Copy a skill SKILL.md to dest, injecting `user-invocable: true` into the
# frontmatter if it is not already present (required by Claude Code).
write_claude_skill() {
  local src="$1" dest="$2"
  if grep -q '^user-invocable:' "$src"; then
    cp "$src" "$dest"
  else
    # Insert `user-invocable: true` just before the closing --- of the frontmatter
    awk '/^---$/ && ++fence==2 { print "user-invocable: true" } { print }' \
      "$src" > "$dest"
  fi
}

# Convert a command .md file (plain prose, no frontmatter) into a SKILL.md
# for Codex, which has no slash-command equivalent of its own. If the source
# already has frontmatter, copy it as-is instead of double-wrapping it.
write_codex_command_skill() {
  local src="$1" dest="$2" name="$3"
  if [[ -n "$(frontmatter_field "$src" "name")" ]]; then
    cp "$src" "$dest"
  else
    local desc
    desc=$(agent_description "$src")
    { printf -- '---\nname: %s\ndescription: %s\n---\n\n' "$name" "$desc"
      cat "$src"
    } > "$dest"
  fi
}

# -----------------------------------------------------------------------------
# Claude Code — harness (settings.json, hooks, statusline)
# Installs:
#   $home_dir/settings.json           (backed up to .bak before overwrite)
#   $home_dir/hooks/*.sh              (chmod +x)
#   $home_dir/statusline.sh           (chmod +x)
# -----------------------------------------------------------------------------
install_harness_claude() {
  local home_dir="$1"
  local hooks_out="$home_dir/hooks"
  local settings_out="$home_dir/settings.json"
  local statusline_out="$home_dir/statusline.sh"

  if ! command -v jq >/dev/null 2>&1; then
    warn "jq not found on PATH. Hooks parse JSON via jq — install jq for hooks to work."
    warn "  macOS:  brew install jq"
    warn "  Linux:  apt install jq  /  dnf install jq"
  fi

  header "Hooks  →  $hooks_out"
  mkdir -p "$hooks_out"
  local hcount=0
  for f in "$HOOKS_DIR"/*.sh; do
    [[ -e "$f" ]] || continue
    local hook_name
    hook_name=$(basename "$f")
    cp "$f" "$hooks_out/$hook_name"
    chmod +x "$hooks_out/$hook_name"
    success "  $hook_name"
    hcount=$(( hcount + 1 ))
  done
  info "$hcount hooks installed"

  header "Statusline  →  $statusline_out"
  if [[ -f "$STATUSLINE_SRC" ]]; then
    cp "$STATUSLINE_SRC" "$statusline_out"
    chmod +x "$statusline_out"
    success "  statusline.sh"
  else
    warn "  $STATUSLINE_SRC not found, skipped"
  fi

  header "Settings  →  $settings_out"
  local settings_src="$CLAUDE_CONFIG_DIR/settings.json"
  if [[ ! -f "$settings_src" ]]; then
    warn "  $settings_src not found, skipped"
    return
  fi
  if [[ -f "$settings_out" ]] && ! cmp -s "$settings_src" "$settings_out"; then
    cp "$settings_out" "$settings_out.bak"
    info "  existing settings.json backed up to settings.json.bak"
  fi
  cp "$settings_src" "$settings_out"
  success "  settings.json"
}

# -----------------------------------------------------------------------------
# Claude Code — rules
# 1. Installs claude/CLAUDE.md as $home_dir/CLAUDE.md (source of truth).
#    Backs up an existing file only if it differs from the source.
# 2. Copies rules/*.md to $home_dir/rules/.
# 3. Idempotently appends @-import lines for any rule file not already
#    referenced in CLAUDE.md (handles rules added after the initial install).
# -----------------------------------------------------------------------------
install_rules_claude() {
  local home_dir="$1"
  local rules_out="$home_dir/rules"
  local claude_md="$home_dir/CLAUDE.md"
  local claude_md_src="$CLAUDE_CONFIG_DIR/CLAUDE.md"

  header "CLAUDE.md  →  $claude_md"
  if [[ ! -f "$claude_md_src" ]]; then
    warn "  $claude_md_src not found — skipping CLAUDE.md install"
  else
    if [[ -f "$claude_md" ]] && ! cmp -s "$claude_md_src" "$claude_md"; then
      cp "$claude_md" "$claude_md.bak"
      info "  existing CLAUDE.md backed up to CLAUDE.md.bak"
    fi
    cp "$claude_md_src" "$claude_md"
    success "  CLAUDE.md"
  fi

  header "Rules  →  $rules_out"
  mkdir -p "$rules_out"

  # Ensure CLAUDE.md exists (may not if source was missing above).
  if [[ ! -f "$claude_md" ]]; then
    touch "$claude_md"
    info "  Created empty $claude_md"
  fi

  local rcount=0
  local expected_rules=""
  while IFS= read -r -d '' f; do
    local rule_name
    rule_name=$(basename "$f")
    expected_rules+="$rule_name"$'\n'

    # Copy the rule file.
    cp "$f" "$rules_out/$rule_name"

    # Build the import line using the canonical ~/.claude/rules/ path so the
    # reference works regardless of where $home_dir is on any given machine.
    local import_line="@~/.claude/rules/${rule_name}"

    # Append the import line only if it is not already present in CLAUDE.md.
    if grep -qF "$import_line" "$claude_md"; then
      info "  ${rule_name%.md}  (already imported, skipped)"
    else
      printf '\n%s\n' "$import_line" >> "$claude_md"
      success "  ${rule_name%.md}"
    fi

    rcount=$(( rcount + 1 ))
  done < <(find_rules)
  info "$rcount rules installed"
  prune_dir "$rules_out" "$expected_rules"
}

# -----------------------------------------------------------------------------
# Claude Code
# -----------------------------------------------------------------------------
install_claude() {
  local home_dir="$1"
  local agents_out="$home_dir/agents"
  local commands_out="$home_dir/commands"
  local skills_out="$home_dir/skills"

  header "Agents  →  $agents_out"
  mkdir -p "$agents_out"

  local count=0
  local expected_agents=""
  while IFS= read -r -d '' f; do
    local name
    name=$(agent_name "$f")
    expected_agents+="${name}.md"$'\n'
    write_agent "$f" "$agents_out/${name}.md" "$name"
    success "  $name"
    count=$(( count + 1 ))
  done < <(find_agents)
  info "$count agents installed"
  prune_dir "$agents_out" "$expected_agents"

  header "Commands  →  $commands_out"
  mkdir -p "$commands_out"

  local ccount=0
  local expected_commands=""
  while IFS= read -r -d '' f; do
    local cmd_name
    cmd_name=$(basename "$f")
    expected_commands+="$cmd_name"$'\n'
    cp "$f" "$commands_out/$cmd_name"
    success "  ${cmd_name%.md}"
    ccount=$(( ccount + 1 ))
  done < <(find_commands)
  info "$ccount commands installed"
  prune_dir "$commands_out" "$expected_commands"

  header "Skills  →  $skills_out"
  mkdir -p "$skills_out"

  local scount=0
  local expected_skills=""
  while IFS= read -r -d '' f; do
    local skill_name skill_src_dir
    skill_src_dir="$(dirname "$f")"
    skill_name=$(basename "$skill_src_dir")
    expected_skills+="$skill_name"$'\n'
    mkdir -p "$skills_out/$skill_name"
    write_claude_skill "$f" "$skills_out/$skill_name/SKILL.md"
    # Copy any bundled resource files (sibling .md files referenced by SKILL.md)
    find "$skill_src_dir" -maxdepth 1 -type f ! -name "SKILL.md" -print0 \
      | while IFS= read -r -d '' extra; do
          cp "$extra" "$skills_out/$skill_name/$(basename "$extra")"
        done
    success "  $skill_name"
    scount=$(( scount + 1 ))
  done < <(find_skills)
  info "$scount skills installed"
  prune_dir "$skills_out" "$expected_skills"

  install_rules_claude "$home_dir"
  install_harness_claude "$home_dir"
}

# -----------------------------------------------------------------------------
# Codex CLI — rules
# Codex's AGENTS.md has no import syntax (unlike Claude's @-imports), so this
# inlines each rule's content directly in place of the matching @-import line
# from claude/CLAUDE.md, producing one self-contained file.
# -----------------------------------------------------------------------------
install_rules_codex() {
  local home_dir="$1"
  local codex_home="$home_dir/.codex"
  local agents_md="$codex_home/AGENTS.md"
  local claude_md_src="$CLAUDE_CONFIG_DIR/CLAUDE.md"

  header "AGENTS.md  →  $agents_md"
  mkdir -p "$codex_home"

  if [[ ! -f "$claude_md_src" ]]; then
    warn "  $claude_md_src not found — skipping AGENTS.md install"
    return
  fi

  local tmp
  tmp=$(mktemp)
  local rule_name rule_file inlined_rules=""
  while IFS= read -r line; do
    if [[ "$line" =~ ^@~/\.claude/rules/(.+)\.md$ ]]; then
      rule_name="${BASH_REMATCH[1]}"
      rule_file="$RULES_DIR/${rule_name}.md"
      if [[ -f "$rule_file" ]]; then
        { printf '\n## %s\n\n' "$rule_name"; cat "$rule_file"; printf '\n'; } >> "$tmp"
        inlined_rules+="${rule_name}"$'\n'
      fi
    else
      printf '%s\n' "$line" >> "$tmp"
    fi
  done < "$claude_md_src"

  # Inline any rule not already referenced by an @-import line above, the
  # same completeness guarantee install_rules_claude gives its own CLAUDE.md.
  while IFS= read -r -d '' f; do
    rule_name=$(basename "$f" .md)
    if ! grep -Fxq "$rule_name" <<<"$inlined_rules"; then
      { printf '\n## %s\n\n' "$rule_name"; cat "$f"; printf '\n'; } >> "$tmp"
    fi
  done < <(find_rules)

  if [[ -f "$agents_md" ]] && ! cmp -s "$tmp" "$agents_md"; then
    cp "$agents_md" "$agents_md.bak"
    info "  existing AGENTS.md backed up to AGENTS.md.bak"
  fi
  cp "$tmp" "$agents_md"
  rm -f "$tmp"
  success "  AGENTS.md ($(wc -c < "$agents_md" | tr -d ' ') bytes)"
}

# -----------------------------------------------------------------------------
# Codex CLI — harness (config.toml)
# Ships project_doc_max_bytes raised above Codex's 32 KiB default, since the
# inlined AGENTS.md above is bigger than that once every rule is folded in.
# -----------------------------------------------------------------------------
install_harness_codex() {
  local home_dir="$1"
  local codex_home="$home_dir/.codex"
  local config_out="$codex_home/config.toml"
  local config_src="$CODEX_CONFIG_DIR/config.toml"

  header "Settings  →  $config_out"
  mkdir -p "$codex_home"
  if [[ ! -f "$config_src" ]]; then
    warn "  $config_src not found, skipped"
    return
  fi
  if [[ -f "$config_out" ]] && ! cmp -s "$config_src" "$config_out"; then
    cp "$config_out" "$config_out.bak"
    info "  existing config.toml backed up to config.toml.bak"
  fi
  cp "$config_src" "$config_out"
  success "  config.toml"
}

# -----------------------------------------------------------------------------
# Codex CLI
# Agents:   <home>/.codex/agents/<name>.toml  (Codex's native custom-agent format)
# Skills:   <home>/.agents/skills/<name>/SKILL.md  (current global skill path)
# Commands: installed alongside skills, synthesizing frontmatter — Codex
#           removed its prompts/-based slash commands in CLI 0.117 with no
#           direct replacement, and skills are the closest surviving mechanism
# -----------------------------------------------------------------------------
install_codex() {
  local home_dir="$1"
  local agents_out="$home_dir/.codex/agents"
  local skills_out="$home_dir/.agents/skills"

  header "Agents  →  $agents_out"
  mkdir -p "$agents_out"

  local count=0
  local expected_agents=""
  while IFS= read -r -d '' f; do
    local name desc body
    name=$(agent_name "$f")
    desc=$(agent_description "$f")
    body=$(strip_frontmatter "$f")
    expected_agents+="${name}.toml"$'\n'
    if grep -qF "'''" <<<"$body"; then
      # A literal triple-single-quote in the body would terminate a TOML
      # literal string early; fall back to an escaped basic string for it.
      {
        printf 'name = "%s"\n' "$(json_escape "$name")"
        printf 'description = "%s"\n' "$(json_escape "$desc")"
        printf 'developer_instructions = """\n%s\n"""\n' "$(json_escape "$body")"
      } > "$agents_out/${name}.toml"
    else
      # TOML literal strings ('''...''') keep backslashes literal, unlike
      # basic strings ("""..."""), which would reject the raw regex and
      # Windows-path backslashes these agent personas are full of.
      {
        printf 'name = "%s"\n' "$(json_escape "$name")"
        printf 'description = "%s"\n' "$(json_escape "$desc")"
        printf "developer_instructions = '''\n%s\n'''\n" "$body"
      } > "$agents_out/${name}.toml"
    fi
    success "  $name"
    count=$(( count + 1 ))
  done < <(find_agents)
  info "$count agents installed (model fields dropped — Codex picks its own model)"
  prune_dir "$agents_out" "$expected_agents"

  header "Skills  →  $skills_out"
  mkdir -p "$skills_out"

  local scount=0
  local expected_skills=""
  while IFS= read -r -d '' f; do
    local skill_name skill_src_dir
    skill_src_dir="$(dirname "$f")"
    skill_name=$(basename "$skill_src_dir")
    expected_skills+="$skill_name"$'\n'
    mkdir -p "$skills_out/$skill_name"
    cp "$f" "$skills_out/$skill_name/SKILL.md"
    find "$skill_src_dir" -maxdepth 1 -type f ! -name "SKILL.md" -print0 \
      | while IFS= read -r -d '' extra; do
          cp "$extra" "$skills_out/$skill_name/$(basename "$extra")"
        done
    success "  $skill_name"
    scount=$(( scount + 1 ))
  done < <(find_skills)
  info "$scount skills installed"

  header "Commands  →  $skills_out (as skills)"
  local ccount=0
  while IFS= read -r -d '' f; do
    local cmd_name
    cmd_name=$(basename "$f" .md)
    expected_skills+="$cmd_name"$'\n'
    mkdir -p "$skills_out/$cmd_name"
    write_codex_command_skill "$f" "$skills_out/$cmd_name/SKILL.md" "$cmd_name"
    success "  $cmd_name"
    ccount=$(( ccount + 1 ))
  done < <(find_commands)
  info "$ccount commands installed as skills"
  prune_dir "$skills_out" "$expected_skills"

  install_rules_codex "$home_dir"
  install_harness_codex "$home_dir"
}

# -----------------------------------------------------------------------------
# GitHub Copilot
# Agents:   <home>/.copilot/agents/<name>.md
# Commands: <home>/.copilot/prompts/<name>.prompt.md  (VS Code slash commands)
# Rules:    <home>/.copilot/instructions/<name>.instructions.md  (always-on)
# Skills:   <home>/.copilot/skills/<name>/SKILL.md
# -----------------------------------------------------------------------------
install_copilot() {
  local home_dir="$1"
  local agents_out="$home_dir/.copilot/agents"
  local commands_out="$home_dir/.copilot/prompts"
  local rules_out="$home_dir/.copilot/instructions"
  local skills_out="$home_dir/.copilot/skills"

  header "Agents  →  $agents_out"
  mkdir -p "$agents_out"

  local count=0
  local expected_agents=""
  while IFS= read -r -d '' f; do
    local name
    name=$(agent_name "$f")
    expected_agents+="${name}.md"$'\n'
    write_agent "$f" "$agents_out/${name}.md" "$name"
    success "  $name"
    count=$(( count + 1 ))
  done < <(find_agents)
  info "$count agents installed"
  prune_dir "$agents_out" "$expected_agents"

  # Commands → .prompt.md files (surfaced as VS Code slash commands)
  header "Commands  →  $commands_out"
  mkdir -p "$commands_out"

  local ccount=0
  local expected_commands=""
  while IFS= read -r -d '' f; do
    local stem
    stem=$(basename "$f" .md)
    expected_commands+="${stem}.prompt.md"$'\n'
    cp "$f" "$commands_out/${stem}.prompt.md"
    success "  $stem"
    ccount=$(( ccount + 1 ))
  done < <(find_commands)
  info "$ccount commands installed (VS Code only — not supported in gh copilot CLI)"
  prune_dir "$commands_out" "$expected_commands"

  # Rules → .instructions.md files (always-on at user scope, no frontmatter needed)
  header "Rules  →  $rules_out"
  mkdir -p "$rules_out"

  local rcount=0
  local expected_rules=""
  while IFS= read -r -d '' f; do
    local stem
    stem=$(basename "$f" .md)
    expected_rules+="${stem}.instructions.md"$'\n'
    cp "$f" "$rules_out/${stem}.instructions.md"
    success "  $stem"
    rcount=$(( rcount + 1 ))
  done < <(find_rules)
  info "$rcount rules installed"
  prune_dir "$rules_out" "$expected_rules"

  # Skills → SKILL.md (open standard, same as Claude Code and Kiro)
  header "Skills  →  $skills_out"
  mkdir -p "$skills_out"

  local scount=0
  local expected_skills=""
  while IFS= read -r -d '' f; do
    local skill_name skill_src_dir
    skill_src_dir="$(dirname "$f")"
    skill_name=$(basename "$skill_src_dir")
    expected_skills+="$skill_name"$'\n'
    mkdir -p "$skills_out/$skill_name"
    cp "$f" "$skills_out/$skill_name/SKILL.md"
    find "$skill_src_dir" -maxdepth 1 -type f ! -name "SKILL.md" -print0 \
      | while IFS= read -r -d '' extra; do
          cp "$extra" "$skills_out/$skill_name/$(basename "$extra")"
        done
    success "  $skill_name"
    scount=$(( scount + 1 ))
  done < <(find_skills)
  info "$scount skills installed"
  prune_dir "$skills_out" "$expected_skills"
}

# -----------------------------------------------------------------------------
# Amazon Q / Kiro
# Agents:   <home>/.kiro/agents/<name>.md + <name>.json sidecar
# Rules:    <home>/.kiro/steering/<name>.md  (inclusion: always)
# Skills:   <home>/.kiro/skills/<name>/SKILL.md
# Commands: no equivalent — Kiro hooks are JSON and are not compatible with
#           markdown command files; skipped.
# -----------------------------------------------------------------------------

# Copy a rule file to Kiro steering, injecting `inclusion: always` frontmatter
# if the file does not already have it (files without frontmatter default to
# always-on in Kiro CLI, but explicit frontmatter makes the intent clear).
write_kiro_steering() {
  local src="$1" dest="$2"
  if grep -q '^inclusion:' "$src"; then
    cp "$src" "$dest"
  else
    # Prepend an `inclusion: always` frontmatter block before the file body.
    { printf -- '---\ninclusion: always\n---\n\n'
      cat "$src"
    } > "$dest"
  fi
}

install_kiro() {
  local home_dir="$1"
  local agents_out="$home_dir/.kiro/agents"
  local rules_out="$home_dir/.kiro/steering"
  local skills_out="$home_dir/.kiro/skills"

  header "Agents  →  $agents_out"
  mkdir -p "$agents_out"

  local count=0
  local expected_agents=""
  while IFS= read -r -d '' f; do
    local name desc model desc_escaped
    name=$(agent_name "$f")
    desc=$(agent_description "$f")
    model=$(frontmatter_field "$f" "model")
    [[ -z "$model" ]] && model="claude-sonnet-4-6"
    desc_escaped=$(json_escape "$desc")
    expected_agents+="${name}.md"$'\n'"${name}.json"$'\n'

    # Markdown body
    write_agent "$f" "$agents_out/${name}.md" "$name"

    # JSON sidecar required by Kiro
    cat > "$agents_out/${name}.json" <<JSON
{
  "name": "$name",
  "description": "$desc_escaped",
  "tools": ["fs_read", "fs_write", "execute_bash"],
  "allowedTools": ["fs_read", "fs_write", "execute_bash"],
  "model": "$model"
}
JSON

    success "  $name  (+.json)"
    count=$(( count + 1 ))
  done < <(find_agents)
  info "$count agents installed (with JSON sidecars)"
  prune_dir "$agents_out" "$expected_agents"

  # Rules → steering files with `inclusion: always`
  header "Rules  →  $rules_out"
  mkdir -p "$rules_out"

  local rcount=0
  local expected_rules=""
  while IFS= read -r -d '' f; do
    local rule_name
    rule_name=$(basename "$f")
    expected_rules+="$rule_name"$'\n'
    write_kiro_steering "$f" "$rules_out/$rule_name"
    success "  ${rule_name%.md}"
    rcount=$(( rcount + 1 ))
  done < <(find_rules)
  info "$rcount rules installed"
  prune_dir "$rules_out" "$expected_rules"
  warn "Commands skipped — Kiro hooks are JSON and not compatible with markdown command files"

  header "Skills  →  $skills_out"
  mkdir -p "$skills_out"

  local scount=0
  local expected_skills=""
  while IFS= read -r -d '' f; do
    local skill_name skill_src_dir
    skill_src_dir="$(dirname "$f")"
    skill_name=$(basename "$skill_src_dir")
    expected_skills+="$skill_name"$'\n'
    mkdir -p "$skills_out/$skill_name"
    cp "$f" "$skills_out/$skill_name/SKILL.md"
    find "$skill_src_dir" -maxdepth 1 -type f ! -name "SKILL.md" -print0 \
      | while IFS= read -r -d '' extra; do
          cp "$extra" "$skills_out/$skill_name/$(basename "$extra")"
        done
    success "  $skill_name"
    scount=$(( scount + 1 ))
  done < <(find_skills)
  info "$scount skills installed"
  prune_dir "$skills_out" "$expected_skills"
}

# -----------------------------------------------------------------------------
# External plugins (Claude Code only)
# Reads plugins.txt (repo root): one "<marketplace-source> <plugin-id>" pair
# per line, blank lines and #-comments ignored. Registers each marketplace
# then installs the plugin via the `claude plugin` CLI — a separate
# distribution channel from the vendored agents/commands/rules/skills above
# (third-party code, its own marketplace registry), so it stays opt-in behind
# --with-plugins rather than running by default.
# -----------------------------------------------------------------------------
install_plugins() {
  local plugins_file="$REPO_DIR/plugins.txt"
  if [[ ! -f "$plugins_file" ]]; then
    warn "plugins.txt not found, skipping plugin install"
    return
  fi
  if ! command -v claude >/dev/null 2>&1; then
    error "claude CLI not found on PATH — required for --with-plugins"
  fi

  header "Plugins  →  claude plugin install"
  local marketplace plugin
  while read -r marketplace plugin; do
    [[ -z "$marketplace" || "$marketplace" == \#* ]] && continue
    info "  marketplace: $marketplace"
    claude plugin marketplace add "$marketplace" || true
    claude plugin install "$plugin"
    success "  $plugin"
  done < "$plugins_file"
}

# -----------------------------------------------------------------------------
# Argument parsing
# -----------------------------------------------------------------------------
TOOL=""
INSTALL_DIR=""
WITH_PLUGINS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --tool)          TOOL="$2";        shift 2 ;;
    --dir)           INSTALL_DIR="$2"; shift 2 ;;
    --with-plugins)  WITH_PLUGINS=1;   shift ;;
    -h|--help)
      echo "Usage: $0 [--tool claude|copilot|kiro|codex] [--dir <path>] [--with-plugins]"
      exit 0
      ;;
    *) error "Unknown argument: $1. Run with --help for usage." ;;
  esac
done

# -----------------------------------------------------------------------------
# Interactive prompts
# -----------------------------------------------------------------------------
header "AI Agents & Skills Installer"
echo ""
info "Source: $REPO_DIR"
echo ""

if [[ -z "$TOOL" ]]; then
  echo "Which tool would you like to install for?"
  echo "  [1] Claude Code"
  echo "  [2] GitHub Copilot"
  echo "  [3] Amazon Q / Kiro"
  echo "  [4] Codex CLI"
  echo ""
  read -rp "Your choice [1-4]: " TOOL_CHOICE
  case "$TOOL_CHOICE" in
    1) TOOL="claude"  ;;
    2) TOOL="copilot" ;;
    3) TOOL="kiro"    ;;
    4) TOOL="codex"   ;;
    *) error "Invalid choice. Enter 1, 2, 3, or 4." ;;
  esac
fi

# Set default install dir per tool
case "$TOOL" in
  claude)  DEFAULT_DIR="$HOME/.claude" ;;
  copilot) DEFAULT_DIR="$HOME" ;;
  kiro)    DEFAULT_DIR="$HOME" ;;
  codex)   DEFAULT_DIR="$HOME" ;;
  *)       error "Unknown tool '$TOOL'. Valid values: claude, copilot, kiro, codex" ;;
esac

if [[ -z "$INSTALL_DIR" ]]; then
  read -rp "Install directory [default: $DEFAULT_DIR]: " INPUT_DIR
  INSTALL_DIR="${INPUT_DIR:-$DEFAULT_DIR}"
fi

# Expand leading ~ to $HOME
INSTALL_DIR="${INSTALL_DIR/#\~/$HOME}"

echo ""
info "Tool:       $TOOL"
info "Install →   $INSTALL_DIR"
echo ""
read -rp "Proceed? [y/N]: " CONFIRM
[[ "$CONFIRM" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }

# -----------------------------------------------------------------------------
# Run
# -----------------------------------------------------------------------------
case "$TOOL" in
  claude)  install_claude  "$INSTALL_DIR" ;;
  copilot) install_copilot "$INSTALL_DIR" ;;
  kiro)    install_kiro    "$INSTALL_DIR" ;;
  codex)   install_codex   "$INSTALL_DIR" ;;
esac

if [[ "$WITH_PLUGINS" == "1" ]]; then
  if [[ "$TOOL" != "claude" ]]; then
    warn "--with-plugins only applies to Claude Code — skipping"
  else
    install_plugins
  fi
fi

header "Done!"
echo ""
echo -e "  ${GREEN}Agents and skills installed successfully for $TOOL.${RESET}"
echo ""

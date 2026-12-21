#!/bin/bash
set -euo pipefail

# =============================================================================
# OMARCHY — preferências que são comando, não arquivo de config
#
# Fonte, tema e widgets da barra vivem em arquivos que o Omarchy reescreve
# sozinho (o shell.json inteiro é regravado por rename atômico a cada mudança
# na barra, e o omarchy-font-set passa sed no foot.ini/alacritty.toml). Versionar
# esses arquivos faria o repo divergir em silêncio, então a fonte da verdade
# aqui são os comandos — este script apenas os reaplica de forma idempotente.
# =============================================================================

FONT_FAMILY="JetBrainsMono Nerd Font"
FONT_PACKAGE="ttf-jetbrains-mono-nerd-basic"
THEME="Pompeii"
THEME_DIR="$HOME/.config/omarchy/themes/pompeii"
PLUGINS_DIR="$HOME/.config/omarchy/plugins"
# Um clone (manifest com omarchy.clonedFrom) habilitado sem posição ocupa o
# lugar do widget de origem na barra, que é o que se quer aqui.
BAR_WIDGETS=(
  "matheus.microphone --section right --before omarchy.audio"
  "matheus.workspaces"
)

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"

need_cmd omarchy "este script só roda em cima do Omarchy" || _finish 1

# slug <texto> — "Tokyo Night" -> "tokyo-night", para comparar nomes de tema
slug() { echo "${1,,}" | tr -s ' ' '-'; }

# --- 1. Fonte ----------------------------------------------------------------
info "Verificando a fonte do sistema..."
current_font="$(omarchy font current 2>/dev/null || echo "")"
if [[ "$current_font" == "$FONT_FAMILY" ]]; then
  skipped "fonte já é $FONT_FAMILY"
else
  info "Fonte atual: ${current_font:-desconhecida} -> $FONT_FAMILY"
  # `omarchy pkg add` já ignora o que estiver instalado.
  omarchy pkg add "$FONT_PACKAGE"
  omarchy font set "$FONT_FAMILY"
  ok "fonte definida para $FONT_FAMILY"
fi

# --- 2. Tema ------------------------------------------------------------------
info "Verificando o tema..."
# O Omarchy só copia os temas do usuário, nunca os reescreve, e aceita de
# propósito um symlink para uma cópia de trabalho. Por isso, ao contrário dos
# arquivos de config, aqui o symlink é seguro.
theme_source="$DOTFILES_DIR/themes/pompeii"
if [[ "$(readlink "$THEME_DIR" 2>/dev/null || true)" == "$theme_source" ]]; then
  skipped "$THEME_DIR já aponta para o repo"
elif [[ -e "$THEME_DIR" || -L "$THEME_DIR" ]]; then
  err "$THEME_DIR já existe e não aponta para $theme_source"
  _finish 1
else
  mkdir -p "$(dirname "$THEME_DIR")"
  ln -s "$theme_source" "$THEME_DIR"
  ok "$THEME_DIR -> $theme_source"
fi

current_theme="$(omarchy theme current 2>/dev/null || echo "")"
if [[ "$(slug "$current_theme")" == "$(slug "$THEME")" ]]; then
  skipped "tema já é $THEME"
else
  info "Tema atual: ${current_theme:-desconhecido} -> $THEME"
  omarchy theme set "$THEME"
  ok "tema definido para $THEME"
fi

# --- 3. Plugins do shell -----------------------------------------------------
# Mesmo raciocínio do tema: o Omarchy lê ~/.config/omarchy/plugins, não
# reescreve o que está lá e descobre um plugin atrás de symlink. Só o reload
# automático ao salvar não atravessa o link (o inotifywait -r não segue
# symlinks), e o `omarchy-shell shell reloadPlugins` nem sempre recompila um
# widget já carregado: depois de editar no repo, `omarchy restart shell`.
info "Verificando os plugins do shell..."
plugins_linked=0
for plugin_source in "$DOTFILES_DIR"/plugins/*/; do
  plugin_source="${plugin_source%/}"
  [[ -f "$plugin_source/manifest.json" ]] || continue
  plugin_target="$PLUGINS_DIR/$(basename "$plugin_source")"
  if [[ "$(readlink "$plugin_target" 2>/dev/null || true)" == "$plugin_source" ]]; then
    skipped "$plugin_target já aponta para o repo"
  elif [[ -e "$plugin_target" || -L "$plugin_target" ]]; then
    err "$plugin_target já existe e não aponta para $plugin_source"
    _finish 1
  else
    mkdir -p "$PLUGINS_DIR"
    ln -s "$plugin_source" "$plugin_target"
    ok "$plugin_target -> $plugin_source"
    plugins_linked=1
  fi
done
# O shell só vê um plugin novo depois de reescanear a pasta.
if (( plugins_linked )); then
  omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
fi

# --- 4. Widgets da barra ------------------------------------------------------
# `omarchy bar move` só reordena widgets já presentes; quem adiciona é o
# `omarchy plugin enable`. O helper confere o estado antes de chamar.
info "Verificando os widgets da barra..."
ensure_cmd jq || _finish 1
for widget in "${BAR_WIDGETS[@]}"; do
  # shellcheck disable=SC2086 # a placement vai como argumentos separados
  omarchy_plugin_enable $widget
done

ok "Setup do Omarchy concluído."

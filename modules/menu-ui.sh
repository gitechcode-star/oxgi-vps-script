#!/bin/bash

# Shared OXGI VPS logo and terminal palette.
OXGI_LOGO="OXGI - VPS"
OXGI_LOGO_LINE_1='  ___  __  __  ____ ___       ___   ___   ____  _______'
OXGI_LOGO_LINE_2=' / _ \ \/ / / ___|_ \_|       \ \  /  /  |  _ \ |  ___|'
OXGI_LOGO_LINE_3='| | | | \  / | |  _ | |   ___  \  V  /   | |_)  |___ \'
OXGI_LOGO_LINE_4='| |_| | /  \ | |_| || |  |___|  \   /    |  __/  ___) |'
OXGI_LOGO_LINE_5=' \___/ /_/ \_\ \____|___|         V      |_|    |____/'
OXGI_COLOR_RESET=$'\033[0m'
OXGI_COLOR_BOLD=$'\033[1m'
OXGI_COLOR_LINE=$'\033[38;5;63m'
OXGI_COLOR_BRAND_BG=$'\033[41m'
OXGI_COLOR_BRAND_FG=$'\033[97m'
OXGI_COLOR_GREEN=$'\033[38;5;46m'
OXGI_COLOR_RED=$'\033[38;5;196m'
OXGI_COLOR_YELLOW=$'\033[38;5;226m'
OXGI_COLOR_CYAN=$'\033[38;5;51m'
OXGI_COLOR_BLUE=$'\033[38;5;63m'
OXGI_COLOR_WHITE=$'\033[38;5;255m'

ui_logo() {
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_1" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_2" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_3" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_4" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_5" "$OXGI_COLOR_RESET"
    printf '%b%b %s %b\n\n' "$OXGI_COLOR_BRAND_BG" "$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$OXGI_LOGO" "$OXGI_COLOR_RESET"
}

# Existing menus call clear directly; override it so every screen gets the logo.
clear() {
    command clear
    ui_logo
}

ui_menu_start() {
    trap 'printf "\nInterrupción cancelada; regreso al menú.\n"; REPLY=""; continue' INT
    local title="$1"
    local width=38
    local title_length=${#title}
    local left=$(( (width - title_length) / 2 ))
    local right=$(( width - title_length - left ))

    clear
    printf '%b+%*s+%b\n' "$OXGI_COLOR_CYAN" "$width" '' "$OXGI_COLOR_RESET" | tr ' ' '-'
    printf '%b|%*s%s%*s|%b\n' "$OXGI_COLOR_CYAN" "$left" '' "$title" "$right" '' "$OXGI_COLOR_RESET"
    printf '%b+%*s+%b\n\n' "$OXGI_COLOR_CYAN" "$width" '' "$OXGI_COLOR_RESET" | tr ' ' '-'
}

ui_menu_item() {
    local number="$1" label="$2"
    printf '%b[%02d]%b  %s\n' "$OXGI_COLOR_CYAN" "$number" "$OXGI_COLOR_RESET" "$label"
}

ui_menu_exit() {
    local number="$1" label="$2"
    printf '\n%b[%02d]%b  %s\n' "$OXGI_COLOR_RED" "$number" "$OXGI_COLOR_RESET" "$label"
}

ui_menu_prompt() {
    local label="${1:-Option}"
    read -r -p "$label: " REPLY
}

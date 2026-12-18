#!/bin/bash

# Shared terminal style for the OXGI menus.
ui_menu_start() {
    local title="$1"
    local width=38
    local title_length=${#title}
    local left=$(( (width - title_length) / 2 ))
    local right=$(( width - title_length - left ))

    clear
    printf '\033[0;36m+%*s+\033[0m\n' "$width" '' | tr ' ' '-'
    printf '\033[0;36m|%*s%s%*s|\033[0m\n' "$left" '' "$title" "$right" ''
    printf '\033[0;36m+%*s+\033[0m\n\n' "$width" '' | tr ' ' '-'
}

ui_menu_item() {
    local number="$1" label="$2"
    printf '\033[0;36m[%02d]\033[0m  %s\n' "$number" "$label"
}

ui_menu_exit() {
    local number="$1" label="$2"
    printf '\n\033[0;31m[%02d]\033[0m  %s\n' "$number" "$label"
}

ui_menu_prompt() {
    local label="${1:-Option}"
    read -r -p "$label: " REPLY
}

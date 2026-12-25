#!/bin/bash

# Shared OXGI VPS logo and terminal palette.
OXGI_LOGO="script"
OXGI_LOGO_LINE_1='  ___   __    __    _____    ___       ___   ___   ____   _______'
OXGI_LOGO_LINE_2=' / _ \  \  \/  /   / ____|  |   |      \ \  /  /  |  _ \  |  ___|'
OXGI_LOGO_LINE_3='| | | |  \    /   |  |  _    | |   ___  \  V  /   | |_) | |___ \'
OXGI_LOGO_LINE_4='| |_| |  /    \   |  |_| |   | |  |___|  \   /    |  __/   ___) |'
OXGI_LOGO_LINE_5=' \___/  /_ /\__\   \_____|  |___|          V      |_|     |____/'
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
OXGI_MENU_WIDTH=64
OXGI_STATUS_ROW=8

ui_status_row() {
    local label="$1" value="$2"
    printf '\033[2K%b|%b %b%-8.8s%b : %b%-51.51s%b %b|%b\n' \
        "$OXGI_COLOR_CYAN" "$OXGI_COLOR_CYAN" "$OXGI_COLOR_CYAN$OXGI_COLOR_BOLD" "$label" \
        "$OXGI_COLOR_RESET" "$OXGI_COLOR_WHITE" "$value" "$OXGI_COLOR_RESET" \
        "$OXGI_COLOR_CYAN" "$OXGI_COLOR_RESET"
}

ui_status_cpu_percent() {
    local user nice system idle iowait irq softirq steal total_before idle_before
    local total_after idle_after user2 nice2 system2 idle2 iowait2 irq2 softirq2 steal2
    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
    idle_before=$((idle + iowait))
    total_before=$((user + nice + system + idle + iowait + irq + softirq + steal))
    sleep 0.15
    read -r _ user2 nice2 system2 idle2 iowait2 irq2 softirq2 steal2 _ < /proc/stat
    idle_after=$((idle2 + iowait2))
    total_after=$((user2 + nice2 + system2 + idle2 + iowait2 + irq2 + softirq2 + steal2))
    awk -v total="$((total_after - total_before))" -v idle="$((idle_after - idle_before))" \
        'BEGIN { if (total > 0) printf "%.1f", 100 * (total - idle) / total; else printf "0.0" }'
}

ui_status_render() {
    local mode="${1:-refresh}" os_name ram_info cpu_percent cpu_cores domain server_ip rule
    local ssl_state online_count expired_count total_count name created expiry devices expiry_ts now
    os_name=$(awk -F= '$1 == "PRETTY_NAME" {gsub(/^"|"$/, "", $2); print $2; exit}' /etc/os-release 2>/dev/null)
    [[ -n "$os_name" ]] || os_name="Linux"
    ram_info=$(awk '/MemTotal:/ {total=$2} /MemAvailable:/ {available=$2} END {used=total-available; if (total>0) printf "%.1f GiB libre | Uso: %.0f%%",available/1048576,100*used/total; else print "sin datos"}' /proc/meminfo)
    cpu_percent=$(ui_status_cpu_percent)
    cpu_cores=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo "?")
    domain=$(cat /etc/oxgi/domain.conf 2>/dev/null | tr -d '\r\n')
    [[ -n "$domain" ]] || domain="No configurado"
    server_ip=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<=NF;i++) if ($i == "src") {print $(i+1); exit}}')
    [[ -n "$server_ip" ]] || server_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [[ -n "$server_ip" ]] || server_ip="No disponible"
    ssl_state="OFF"
    if [[ -s "/etc/letsencrypt/live/${domain}/fullchain.pem" ]] && \
       openssl x509 -in "/etc/letsencrypt/live/${domain}/fullchain.pem" -noout -checkend 0 >/dev/null 2>&1 && \
       systemctl is-active --quiet nginx; then
        ssl_state="ON"
    fi
    online_count=0
    expired_count=0
    total_count=0
    now=$(date +%s)
    if [[ -r /etc/oxgi/ssh_users.db ]]; then
        while IFS=: read -r name created expiry devices; do
            [[ -n "$name" ]] || continue
            ((total_count += 1))
            if ps -eo user=,args= 2>/dev/null | awk -v target="$name" '$1 == target && $0 ~ /sshd: .*@/ {found=1} END {exit !found}'; then
                ((online_count += 1))
            fi
            expiry_ts=$(date -d "$expiry" +%s 2>/dev/null || echo 0)
            (( expiry_ts > 0 && expiry_ts < now )) && ((expired_count += 1))
        done < /etc/oxgi/ssh_users.db
    fi
    printf -v rule '%*s' 64 ''
    rule=${rule// /-}
    if [[ "$mode" == "initial" ]]; then
        printf '%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
    else
        printf '\033[s\033[%s;1H\033[2K%b+%s+%b\n' "$OXGI_STATUS_ROW" "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
    fi
    ui_status_row "SO" "$os_name"
    ui_status_row "RAM" "$ram_info"
    ui_status_row "CPU" "$cpu_cores nucleos | Uso: ${cpu_percent}%"
    ui_status_row "Dominio" "$domain"
    ui_status_row "IP" "$server_ip"
    if [[ "$mode" == "initial" ]]; then
        printf '%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
        ui_status_summary "$ssl_state" "$online_count" "$expired_count" "$total_count"
    else
        printf '\033[2K%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
        ui_status_summary "$ssl_state" "$online_count" "$expired_count" "$total_count"
        printf '\033[u'
    fi
}

ui_status_summary() {
    local ssl_state="$1" online_count="$2" expired_count="$3" total_count="$4" ssl_color
    ssl_color="$OXGI_COLOR_RED"
    [[ "$ssl_state" == "ON" ]] && ssl_color="$OXGI_COLOR_BLUE"
    printf '\033[2K%bSSL:%b %b%s%b   %bOnline:%b %s   %bExpirados:%b %s   %bTotal:%b %s\n' \
        "$OXGI_COLOR_CYAN$OXGI_COLOR_BOLD" "$OXGI_COLOR_RESET" "$ssl_color" "$ssl_state" "$OXGI_COLOR_RESET" \
        "$OXGI_COLOR_GREEN$OXGI_COLOR_BOLD" "$OXGI_COLOR_RESET" "$online_count" \
        "$OXGI_COLOR_RED$OXGI_COLOR_BOLD" "$OXGI_COLOR_RESET" "$expired_count" \
        "$OXGI_COLOR_YELLOW$OXGI_COLOR_BOLD" "$OXGI_COLOR_RESET" "$total_count"
}

ui_logo() {
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_1" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_2" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_3" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_4" "$OXGI_COLOR_RESET"
    printf '%b%s%b\n' "$OXGI_COLOR_LINE" "$OXGI_LOGO_LINE_5" "$OXGI_COLOR_RESET"
    printf '%b%b %s %b\n\n' "$OXGI_COLOR_BRAND_BG" "$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$OXGI_LOGO" "$OXGI_COLOR_RESET"
}

# Existing utility screens call clear directly; keep the brand consistent.
clear() {
    command clear
    ui_logo
}

ui_menu_start() {
    trap 'printf "\\nInterruption canceled; returning to menu.\\n"; REPLY=""' INT
    local title="$1" width=$OXGI_MENU_WIDTH title_length=${#1}
    local left=$(( (width - title_length) / 2 ))
    local right=$(( width - title_length - left ))
    local rule
    rule=$(printf '%*s' "$width" '' | tr ' ' '-')

    clear
    ui_status_render initial
    printf '\n'
    printf '%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
    printf '%b|%*s%b%s%b%*s|%b\n' "$OXGI_COLOR_CYAN" "$left" '' "$OXGI_COLOR_BRAND_BG$OXGI_COLOR_BRAND_FG$OXGI_COLOR_BOLD" "$title" "$OXGI_COLOR_RESET$OXGI_COLOR_CYAN" "$right" '' "$OXGI_COLOR_RESET"
    printf '%b+%s+%b\n' "$OXGI_COLOR_CYAN" "$rule" "$OXGI_COLOR_RESET"
    printf '\n'
}

ui_menu_section() {
    printf '\n%b  %s%b\n' "$OXGI_COLOR_GREEN$OXGI_COLOR_BOLD" "$1" "$OXGI_COLOR_RESET"
}

ui_menu_item() {
    local number="$1" label="$2"
    printf '  %b[%02d]%b  %b•%b  %s\n' "$OXGI_COLOR_CYAN$OXGI_COLOR_BOLD" "$number" "$OXGI_COLOR_RESET" "$OXGI_COLOR_BLUE" "$OXGI_COLOR_RESET" "$label"
}

ui_menu_exit() {
    local number="$1" label="$2"
    printf '\n  %b[%02d]%b  %b•%b  %s\n' "$OXGI_COLOR_RED$OXGI_COLOR_BOLD" "$number" "$OXGI_COLOR_RESET" "$OXGI_COLOR_RED" "$OXGI_COLOR_RESET" "$label"
}

ui_menu_prompt() {
    local label="${1:-Selecciona una opción}"
    printf '\n%b%s%b ' "$OXGI_COLOR_YELLOW$OXGI_COLOR_BOLD" "$label ›" "$OXGI_COLOR_RESET"
    local read_status
    while true; do
        if IFS= read -r -t 1 REPLY; then
            return 0
        else
            read_status=$?
        fi
        (( read_status > 128 )) || return "$read_status"
        ui_status_render
    done
}

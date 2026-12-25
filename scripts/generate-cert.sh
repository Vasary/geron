#!/usr/bin/env bash
set -euo pipefail
umask 077
PATH="/run/current-system/sw/bin:/run/wrappers/bin:$PATH"

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cert_dir="$repo_dir/certs"
acme_home="$cert_dir/.acme-home"
secret_file="$repo_dir/helm/secrets/cloudflare-api-token.sops.yaml"

fail() { printf 'Ошибка: %s\n' "$1" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Не найдена зависимость: $1"; }

need acme.sh
need openssl

if [[ ${1:-} == --renew ]]; then
  [[ $# == 1 ]] || fail 'Использование: generate-cert.sh [--renew]'
  [[ -f "$acme_home/account.conf" ]] || fail 'Данные acme.sh не найдены. Сначала выпустите сертификат.'
  acme.sh --renew-all --treat-skip-as-success --home "$acme_home" >/dev/null 2>&1 || fail 'Продление не удалось. Проверьте доступ к Cloudflare и срок действия токена.'
  [[ ! -f "$cert_dir/privkey.pem" ]] || chmod 600 -- "$cert_dir/privkey.pem"
  exit 0
fi
[[ $# == 0 ]] || fail 'Использование: generate-cert.sh [--renew]'
[[ -t 0 ]] || fail 'Для первичного выпуска нужен интерактивный терминал.'

read -r -p 'Доменное имя: ' domain
read -r -p 'Email для Let’s Encrypt: ' email
# При вставке из буфера обмена на конце строки может остаться пробел или CR.
domain="${domain#"${domain%%[![:space:]]*}"}"
domain="${domain%"${domain##*[![:space:]]}"}"

[[ "$domain" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ && "$domain" == *.* && "$domain" != *..* ]] || fail "Некорректный домен $(printf '%q' "$domain"). Укажите имя без схемы и порта."
[[ "$email" =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] || fail 'Укажите корректный email.'

read -r -s -p 'Cloudflare API Token (Enter — взять из SOPS-секрета): ' token
printf '\n'

if [[ -z "$token" ]]; then
  need sops
  [[ -f "$secret_file" ]] || fail 'SOPS-секрет Cloudflare не найден.'
  token="$(sops --decrypt --extract '["stringData"]["api-token"]' "$secret_file" 2>/dev/null)" || fail 'Не удалось расшифровать Cloudflare-токен. Проверьте ключ SOPS/age.'
  [[ -n "$token" ]] || fail 'В SOPS-секрете нет Cloudflare API Token.'
fi

mkdir -p -- "$cert_dir" "$acme_home"
chmod 700 -- "$cert_dir" "$acme_home"

# acme.sh сохраняет CF_Token в account.conf для последующих DNS-01 продлений.
export CF_Token="$token"
unset token
acme.sh --issue --dns dns_cf --dnssleep 120 --server letsencrypt --home "$acme_home" \
  --accountemail "$email" -d "$domain" >/dev/null 2>&1 || fail 'Выпуск не удался. Проверьте домен, Cloudflare-токен (Zone:Read и DNS:Edit) и DNS.'
unset CF_Token
[[ -f "$acme_home/account.conf" ]] || fail 'acme.sh не сохранил данные для продления.'
chmod 600 -- "$acme_home/account.conf"

acme.sh --install-cert -d "$domain" --home "$acme_home" \
  --fullchain-file "$cert_dir/fullchain.pem" \
  --key-file "$cert_dir/privkey.pem" >/dev/null 2>&1 || fail 'Сертификат выпущен, но не удалось установить файлы в certs/.'
chmod 600 -- "$cert_dir/privkey.pem"

expiry="$(openssl x509 -in "$cert_dir/fullchain.pem" -noout -enddate 2>/dev/null)" || fail 'Не удалось определить срок действия сертификата.'
printf 'Сертификат выпущен для %s.\n' "$domain"
printf 'Полная цепочка: %s\nЗакрытый ключ: %s\n' "$cert_dir/fullchain.pem" "$cert_dir/privkey.pem"
printf 'Срок действия: %s\n' "${expiry#notAfter=}"
printf 'Для проверки срока и продления выполните: make cert-renew\n'
printf 'AdGuard Home: Настройки → Шифрование → Сертификаты; укажите эти файлы или вставьте их содержимое. После продления перезапустите AdGuard Home, если он не перечитывает файлы автоматически.\n'

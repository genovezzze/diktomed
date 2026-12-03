#!/usr/bin/env bash
# Sets a new temporary password for a user (e.g. a forgotten administrator
# password). The user must choose their own at the next login; all their
# current sessions end. Run in the install directory:
#   sudo ./reset-admin.sh admin@slimnica.lv
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib.sh"
cd "$DIR"
EMAIL=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
[ -n "$EMAIL" ] || die "Norādiet e-pastu: sudo ./reset-admin.sh admin@slimnica.lv"
need_docker

PASSWORD=$(random_secret 16)
# bcryptjs is in the migrate image; the password goes in through stdin, never the command line.
HASH=$(printf '%s' "$PASSWORD" | docker compose run --rm --no-deps -T --entrypoint node migrate \
  -e "let p='';process.stdin.on('data',d=>p+=d).on('end',()=>process.stdout.write(require('bcryptjs').hashSync(p,12)))")
[ "${HASH:0:4}" = '$2a$' ] || die "Neizdevās izveidot paroles jaucējkodu."

UPDATED=$(printf "UPDATE users SET password_hash = :'hash', must_change_password = true, active = true, session_version = session_version + 1 WHERE email = :'email';\n" |
  docker compose exec -T db psql -U diktomed -d diktomed -v ON_ERROR_STOP=1 -v email="$EMAIL" -v hash="$HASH" -tA)
[ "$UPDATED" = "UPDATE 1" ] || die "Lietotājs $EMAIL nav atrasts."

cat <<EOT

Lietotājam $EMAIL iestatīta pagaidu parole: $PASSWORD
Pirmajā pieslēgšanās reizē tā jānomaina. Visas iepriekšējās sesijas ir beigtas.
EOT

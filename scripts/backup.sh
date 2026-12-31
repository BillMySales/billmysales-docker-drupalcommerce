#!/bin/bash
# Backups of the Drupal database and its files (public and private). The
# hash salt (DRUPAL_HASH_SALT, in .env) isn't in them: keep it.
#
#   backup.sh            # loop: back up now, then every BACKUP_INTERVAL_HOURS
#   backup.sh now        # one backup
#   backup.sh list       # list backups
#   backup.sh restore <timestamp>   # restore database and files
#   backup.sh health     # healthcheck: last backup is recent enough
#
# Files: /backups/<timestamp>-db.sql.gz and /backups/<timestamp>-files.tar.gz
# (files/ and private/), deleted after BACKUP_KEEP_DAYS days.
set -euo pipefail
# Backups contain password hashes and customer data: owner-only files.
umask 077

BACKUP_DIR=/backups
DATA_DIR=/data

# Credentials in a temp file, not on the command line.
DB_CNF="$(mktemp)"
# Files of the backup in progress (".<timestamp>-*"), deleted if it fails.
partial=""
trap 'rm -f "${DB_CNF}" ${partial:+"${partial}"-*}' EXIT
# Quoted: an unquoted # starts a comment. Inside the quotes, \ and " are escaped.
escaped_password="$(printf '%s' "${DB_PASSWORD}" | sed 's/[\\"]/\\&/g')"
cat > "${DB_CNF}" <<CNF
[client]
host=${DB_HOST}
user=${DB_USER}
password="${escaped_password}"
CNF

backup() {
    local ts tmp
    ts="$(date -u +%Y%m%dT%H%M%SZ)"
    echo "==> Backup ${ts}"
    tmp="${BACKUP_DIR}/.${ts}"
    partial="${tmp}"
    mariadb-dump --defaults-extra-file="${DB_CNF}" --single-transaction --quick \
        --routines --triggers --events "${DB_NAME}" | gzip > "${tmp}-db.sql.gz"
    # Exit code 1: a file changed or was deleted while tar read it (the site is
    # running). The archive is readable and the log names the file; real errors
    # exit with 2.
    tar -C "${DATA_DIR}" -czf "${tmp}-files.tar.gz" files private || [ $? -eq 1 ]
    mv "${tmp}-db.sql.gz" "${BACKUP_DIR}/${ts}-db.sql.gz"
    mv "${tmp}-files.tar.gz" "${BACKUP_DIR}/${ts}-files.tar.gz"
    find "${BACKUP_DIR}" -maxdepth 1 -name '*-db.sql.gz' -mtime +"${BACKUP_KEEP_DAYS}" -delete
    find "${BACKUP_DIR}" -maxdepth 1 -name '*-files.tar.gz' -mtime +"${BACKUP_KEEP_DAYS}" -delete
    ls -lh "${BACKUP_DIR}/${ts}"-*
}

restore() {
    local ts="${1:?Usage: backup.sh restore <timestamp> (see: backup.sh list)}"
    local db="${BACKUP_DIR}/${ts}-db.sql.gz" files="${BACKUP_DIR}/${ts}-files.tar.gz"
    [ -f "${db}" ] && [ -f "${files}" ] || { echo "Backup ${ts} not found" >&2; exit 1; }
    echo "==> Restoring database from ${db}"
    # Drop the tables first: nothing created after the backup remains.
    mariadb --defaults-extra-file="${DB_CNF}" --batch --skip-column-names -e \
        "SELECT CONCAT('DROP TABLE IF EXISTS \`', table_name, '\`;') FROM information_schema.tables WHERE table_schema = '${DB_NAME}'" |
        { echo 'SET FOREIGN_KEY_CHECKS = 0;'; cat; } | mariadb --defaults-extra-file="${DB_CNF}" "${DB_NAME}"
    gunzip -c "${db}" | mariadb --defaults-extra-file="${DB_CNF}" "${DB_NAME}"
    echo "==> Restoring files from ${files}"
    find "${DATA_DIR}/files" "${DATA_DIR}/private" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
    tar -C "${DATA_DIR}" -xzpf "${files}"
    echo "==> Restored ${ts}"
}

case "${1:-loop}" in
    now) backup ;;
    list) find "${BACKUP_DIR}" -maxdepth 1 -name '2*-db.sql.gz' -printf '%f\n' | sed 's/-db\.sql\.gz$//' | sort ;;
    restore) restore "${2:-}" ;;
    health)
        [ -n "$(find "${BACKUP_DIR}" -maxdepth 1 -name '2*-db.sql.gz' \
            -mmin -$(( BACKUP_INTERVAL_HOURS * 60 + 60 )) 2>/dev/null)" ]
        ;;
    loop)
        while :; do
            # As its own process: bash ignores `set -e` inside a function called
            # with `||`, and a failed dump would be kept as a good backup.
            bash "$0" now || echo "Backup failed" >&2
            sleep $(( BACKUP_INTERVAL_HOURS * 3600 ))
        done
        ;;
    *) echo "Unknown command: $1" >&2; exit 2 ;;
esac

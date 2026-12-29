#!/bin/bash
set -e

FTP_PASSWORD="$(cat /run/secrets/ftp_password)"
: "${FTP_USER:?FTP_USER is not set}"
FTP_PASV_ADDRESS="${FTP_PASV_ADDRESS:-127.0.0.1}"

# The FTP user gets the uid/gid of www-data (33), so the files it uploads
# belong to www-data and php-fpm can read and update them.
if ! id "$FTP_USER" > /dev/null 2>&1; then
    echo "[ftp] creating user '${FTP_USER}'"
    useradd --non-unique -u 33 -g 33 -d /var/www/html -s /bin/bash "$FTP_USER"
fi
echo "${FTP_USER}:${FTP_PASSWORD}" | chpasswd
echo "$FTP_USER" > /etc/vsftpd.userlist

sed "s/__FTP_PASV_ADDRESS__/${FTP_PASV_ADDRESS}/" \
    /etc/vsftpd.conf.template > /etc/vsftpd.conf

# vsftpd replaces the shell and becomes PID 1.
exec "$@"

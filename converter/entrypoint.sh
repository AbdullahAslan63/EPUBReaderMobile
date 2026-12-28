#!/bin/sh
# Eski kurulumun /data dosyaları root'a aittir; sahiplik düzeltilip yetki bırakılır.
set -e
if [ "$(id -u)" = 0 ]; then
  find /data ! -user node -exec chown node:node {} +
  exec setpriv --reuid=node --regid=node --clear-groups --no-new-privs "$@"
fi
exec "$@"

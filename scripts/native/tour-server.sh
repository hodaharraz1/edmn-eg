#!/usr/bin/env bash
# The native purchase tour's own server (LocalPurchaseTourUITests): a fresh local Postgres with the demo seed, a
# production build of the web app on http://127.0.0.1:3000, and scripts/native/tour-operator.ts beside it. Nothing here
# reaches staging or any shared database: the database URL must be local, and every key is generated for this run only
# and never written outside $TOUR_DIR.
#
#   bash scripts/native/tour-server.sh start   # leaves the server and the operator running in the background
#   bash scripts/native/tour-server.sh stop
#
# Postgres comes from PATH, or from Homebrew's postgresql@16 on a macOS runner (installed when missing).
set -euo pipefail

TOUR_DIR="${TOUR_DIR:-${RUNNER_TEMP:-/tmp}/edmn-tour}"
PORT="${TOUR_PORT:-3000}"
PGPORT="${TOUR_PGPORT:-55432}"
DB_NAME=edmn_tour

pg_bin() {
  if command -v initdb >/dev/null 2>&1; then dirname "$(command -v initdb)"; return; fi
  if command -v brew >/dev/null 2>&1 && brew list postgresql@16 >/dev/null 2>&1; then
    echo "$(brew --prefix postgresql@16)/bin"
    return
  fi
  if [ "$(uname -s)" = Darwin ]; then
    # Homebrew builds no bottles for Intel macOS (Tier 3), so `brew install postgresql@16` compiles it and its
    # dependencies from source, which ran past an hour on the Intel runner. EnterpriseDB's macOS zip holds universal
    # (x86_64 + arm64) binaries with pg_trgm; it is pinned by sha256 and unpacked once per machine.
    local dir="${TOUR_PG_CACHE:-$HOME/.cache/edmn-tour}/pgsql-16.10-1"
    if [ ! -x "$dir/pgsql/bin/initdb" ]; then
      mkdir -p "$dir"
      curl -fsSL --retry 3 -o "$dir/pg.zip" "https://get.enterprisedb.com/postgresql/postgresql-16.10-1-osx-binaries.zip"
      echo "769e9f362e169f89195ed0e17e20d222adfb59133dc95d0e964e334adfa7eba0  $dir/pg.zip" | shasum -a 256 -c - >/dev/null \
        || { echo "tour-server: Postgres download does not match its pinned sha256" >&2; rm -f "$dir/pg.zip"; exit 1; }
      unzip -q -o "$dir/pg.zip" 'pgsql/bin/*' 'pgsql/lib/*' 'pgsql/share/*' -d "$dir"
      rm -f "$dir/pg.zip"
    fi
    echo "$dir/pgsql/bin"
    return
  fi
  echo "tour-server: no Postgres found" >&2
  exit 1
}

# A certificate authority and a localhost certificate, valid for this run's day only (well inside Apple's 398-day
# limit), with the serverAuth usage iOS requires. tour-ca.pem is the only file a device is given.
make_certificate() {
  local d="$TOUR_DIR/tls"
  mkdir -p "$d" && chmod 700 "$d"
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 2 -subj "/CN=EDMN tour CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" \
    -keyout "$d/ca.key" -out "$d/ca.pem" 2>/dev/null
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj "/CN=localhost" \
    -keyout "$d/server.key" -out "$d/server.csr" 2>/dev/null
  printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' > "$d/ext.cnf"
  openssl x509 -req -in "$d/server.csr" -CA "$d/ca.pem" -CAkey "$d/ca.key" -CAcreateserial -days 2 \
    -extfile "$d/ext.cnf" -out "$d/server.pem" 2>/dev/null
  cp "$d/ca.pem" "$TOUR_DIR/tour-ca.pem"
}

start() {
  mkdir -p "$TOUR_DIR"
  # TOUR_DATABASE_URL reuses an existing, empty local database (a developer's own Postgres) instead of starting one.
  local url="${TOUR_DATABASE_URL:-}"
  if [ -z "$url" ]; then
    local bin
    bin="$(pg_bin)"
    if [ ! -d "$TOUR_DIR/pg" ]; then
      "$bin/initdb" -D "$TOUR_DIR/pg" -U tour --auth=trust >/dev/null
    fi
    "$bin/pg_ctl" -D "$TOUR_DIR/pg" -o "-p $PGPORT -k $TOUR_DIR" -l "$TOUR_DIR/pg.log" -w start >/dev/null
    "$bin/dropdb" -h 127.0.0.1 -p "$PGPORT" -U tour --if-exists "$DB_NAME"
    "$bin/createdb" -h 127.0.0.1 -p "$PGPORT" -U tour "$DB_NAME"
    url="postgresql://tour@127.0.0.1:$PGPORT/$DB_NAME"
  fi
  case "$url" in
    *@localhost[:/]*|*@127.0.0.1[:/]*) ;;
    *) echo "tour-server: refused, the database must be local" >&2; exit 2 ;;
  esac

  # Keys for this run only: generated here, kept in $TOUR_DIR, gone with the runner.
  {
    echo "export DATABASE_URL=$url"
    for name in SESSION_SECRET DATA_ENCRYPTION_KEY DELIVERY_OTP_KEY MOBILE_TOKEN_KEY; do
      echo "export $name=$(openssl rand -base64 48 | tr -d '\n=' | tr '+/' '-_')"
    done
    node -e "const k=require('web-push').generateVAPIDKeys();console.log('export VAPID_PUBLIC_KEY='+k.publicKey+'\nexport VAPID_PRIVATE_KEY='+k.privateKey)"
    echo "export VAPID_SUBJECT=mailto:tour@edmn.local"
    echo "export STORAGE_LOCAL_ROOT=$TOUR_DIR/storage"
    echo "export MAIL_DRIVER=log"
    echo "export SMS_DRIVER=log"
  } > "$TOUR_DIR/env"
  chmod 600 "$TOUR_DIR/env"
  # shellcheck disable=SC1091
  . "$TOUR_DIR/env"

  # The schema and the demo data go in the way the web E2E suite puts them (tests/e2e/global-setup.ts): as a local
  # database, before the server is told it is a hosted environment.
  NODE_ENV=development npm run -s db:migrate
  NODE_ENV=development npm run -s db:seed:demo > "$TOUR_DIR/seed.log"
  # The server itself runs as the web E2E suite runs it (playwright.config.ts): a hosted environment on plain HTTP.
  export APP_URL="https://localhost:$PORT" EDMN_ENVIRONMENT=staging
  if [ -z "${TOUR_SKIP_BUILD:-}" ]; then npx next build > "$TOUR_DIR/build.log" 2>&1 || { tail -40 "$TOUR_DIR/build.log"; exit 1; }; fi
  # TOUR_MEDIA_TLS=1: APP_URL is https, so the API's image links are https://localhost:$PORT/media/... A front on
  # $PORT (scripts/native/tour-front.mjs) answers TLS with this run's certificate and passes plain HTTP through, and
  # the server itself moves to the next port. The certificate authority is made here, for this run only, and only the
  # tour's simulator or emulator is told to trust it (tour-ca.pem); its key never leaves $TOUR_DIR.
  local inner="$PORT"
  if [ -n "${TOUR_MEDIA_TLS:-}" ]; then
    inner=$((PORT + 1))
    make_certificate
    nohup node scripts/native/tour-front.mjs "$PORT" "$inner" "$TOUR_DIR/tls/server.key" "$TOUR_DIR/tls/server.pem" \
      > "$TOUR_DIR/front.log" 2>&1 &
    echo $! > "$TOUR_DIR/front.pid"
  fi
  nohup npx next start -p "$inner" -H 127.0.0.1 > "$TOUR_DIR/server.log" 2>&1 &
  echo $! > "$TOUR_DIR/server.pid"
  for _ in $(seq 1 60); do
    curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null 2>&1 && break
    sleep 2
  done
  curl -fsS "http://127.0.0.1:$PORT/api/health" >/dev/null || { tail -40 "$TOUR_DIR/server.log"; exit 1; }
  # A fresh `next start` loads each route's code on its first request. On the macOS runner, with the simulator
  # booting beside it, those first loads outlasted the app's 60-second request timeout (NSURLErrorDomain -1001 on
  # the home screen's catalog calls), so every route the tour opens is asked for once before the app starts, and
  # each answer's status and time are kept for the logs step.
  warm_id=$(openssl rand -hex 16)
  for path in /api/v1/catalog/categories "/api/v1/catalog/products?sort=newest&page=1&pageSize=8" \
      "/api/v1/catalog/products?sort=recommended&page=1&pageSize=8" /api/v1/catalog/flash-deals \
      /api/v1/catalog/coupons /api/v1/governorates /api/v1/cart /api/v1/me/recently-viewed; do
    curl -s -o /dev/null -m 180 -w "%{http_code} %{time_total}s $path\n" "http://127.0.0.1:$PORT$path" \
      -H "X-EDMN-Installation: $warm_id" >> "$TOUR_DIR/warmup.log" || echo "failed $path" >> "$TOUR_DIR/warmup.log"
  done
  # The operator runs as the server runs: the money controls refuse any movement when the environment a process sees
  # differs from the one the storage and database were marked with.
  EDMN_TOUR_OPERATOR=1 nohup npx tsx scripts/native/tour-operator.ts > "$TOUR_DIR/operator.log" 2>&1 &
  echo $! > "$TOUR_DIR/operator.pid"
  for _ in $(seq 1 30); do
    grep -q "tour-operator: ready" "$TOUR_DIR/operator.log" && break
    sleep 2
  done
  grep -q "tour-operator: ready" "$TOUR_DIR/operator.log" || { cat "$TOUR_DIR/operator.log"; exit 1; }
  echo "tour-server: http://127.0.0.1:$PORT ready, operator running"
}

# npx starts the real process as a child (next-server, tsx's node), so the whole tree under the recorded pid goes.
kill_tree() {
  local child
  for child in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$child"; done
  kill "$1" 2>/dev/null || true
}

stop() {
  for name in operator server front; do
    [ -f "$TOUR_DIR/$name.pid" ] && kill_tree "$(cat "$TOUR_DIR/$name.pid")"
    rm -f "$TOUR_DIR/$name.pid"
  done
  [ -d "$TOUR_DIR/pg" ] && "$(pg_bin)/pg_ctl" -D "$TOUR_DIR/pg" -m fast stop >/dev/null 2>&1 || true
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  *) echo "usage: $0 start|stop" >&2; exit 2 ;;
esac

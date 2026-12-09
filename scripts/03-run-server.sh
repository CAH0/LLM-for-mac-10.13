#!/bin/bash
# 03-run-server.sh — поднимает llama-server с веб-интерфейсом на 127.0.0.1:8080.
#
#   bash scripts/03-run-server.sh                       # модель по умолчанию
#   bash scripts/03-run-server.sh ~/llm/models/xxx.gguf  # своя модель
#   PORT=8090 CTX=1024 bash scripts/03-run-server.sh     # другой порт / контекст
#
# Остановить сервер: Ctrl+C в этом терминале.

set -eu

MODEL="${1:-$HOME/llm/models/qwen2.5-0.5b-instruct-q4_k_m.gguf}"
PORT="${PORT:-8080}"
CTX="${CTX:-2048}"
THREADS="${THREADS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 2)}"

# На старом 2-4 ядерном CPU больше потоков обычно не ускоряет, а замедляет.
if [ "$THREADS" -gt 4 ]; then
  THREADS=4
fi

if [ ! -f "$MODEL" ]; then
  echo "Файл модели не найден: $MODEL" >&2
  echo "Сначала: bash scripts/02-download-model.sh small" >&2
  exit 1
fi

# Ищем бинарник: рядом со скриптом, в подкаталогах сборки, потом в PATH.
# В разных версиях llama.cpp сервер назывался llama-server или просто server.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT_DIR=$(cd "$SCRIPT_DIR/.." && pwd)

BIN=""
for c in \
  "$ROOT_DIR/llama-server" \
  "$ROOT_DIR/bin/llama-server" \
  "$ROOT_DIR/build/bin/llama-server" \
  "$ROOT_DIR/server" \
  "$ROOT_DIR/bin/server" \
  "$ROOT_DIR/build/bin/server"
do
  if [ -x "$c" ]; then BIN="$c"; break; fi
done

if [ -z "$BIN" ]; then
  if command -v llama-server >/dev/null 2>&1; then
    BIN=$(command -v llama-server)
  elif command -v server >/dev/null 2>&1; then
    BIN=$(command -v server)
  fi
fi

if [ -z "$BIN" ]; then
  cat >&2 <<EOF
Не найден llama-server (или server).

Положите распакованный бинарник в $ROOT_DIR
или соберите его:  bash scripts/04-build-llama-cpp.sh

Тогда скрипт увидит $ROOT_DIR/llama-server или $ROOT_DIR/build/bin/llama-server.
EOF
  exit 1
fi

echo "Бинарник : $BIN"
echo "Модель   : $MODEL"
echo "Адрес    : http://127.0.0.1:${PORT}"
echo "Контекст : ${CTX} токенов, потоков: ${THREADS}"
echo "Выход    : Ctrl+C"
echo

# -ngl 0 не передаём: CPU-сборка и так считает на CPU, а в старых версиях
# такого ключа может не быть.
exec "$BIN" \
  -m "$MODEL" \
  -c "$CTX" \
  -t "$THREADS" \
  --host 127.0.0.1 \
  --port "$PORT"

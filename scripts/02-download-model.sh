#!/bin/bash
# 02-download-model.sh — скачивает GGUF-модель Qwen2.5 с Hugging Face.
#
#   bash scripts/02-download-model.sh small    # 0.5B, ~0.5 ГБ  (по умолчанию)
#   bash scripts/02-download-model.sh medium   # 1.5B, ~1.1 ГБ
#   bash scripts/02-download-model.sh small ~/llm/models
#
# Качать можно и на другом компьютере — файл .gguf потом просто копируется на Mac.

set -eu

SIZE="${1:-small}"
DIR="${2:-$HOME/llm/models}"

case "$SIZE" in
  small)
    REPO="Qwen/Qwen2.5-0.5B-Instruct-GGUF"
    FILE="qwen2.5-0.5b-instruct-q4_k_m.gguf"
    WANT=491400032
    ;;
  medium)
    REPO="Qwen/Qwen2.5-1.5B-Instruct-GGUF"
    FILE="qwen2.5-1.5b-instruct-q4_k_m.gguf"
    WANT=1117320736
    ;;
  *)
    echo "Неизвестный размер: $SIZE (ожидается small или medium)" >&2
    exit 2
    ;;
esac

URL="https://huggingface.co/${REPO}/resolve/main/${FILE}"
TARGET="${DIR}/${FILE}"

mkdir -p "$DIR"

NEED_MB=$(( WANT / 1048576 + 200 ))
FREE_MB=$(df -m "$DIR" | awk 'NR==2 {print $4}')
if [ -n "$FREE_MB" ] && [ "$FREE_MB" -lt "$NEED_MB" ]; then
  echo "Мало места в $DIR: свободно ${FREE_MB} МБ, нужно ~${NEED_MB} МБ." >&2
  echo "Укажите другой каталог: bash scripts/02-download-model.sh $SIZE /Volumes/USB" >&2
  exit 1
fi

echo "Модель : $REPO"
echo "Файл   : $TARGET"
echo "Размер : ~$(( WANT / 1048576 )) МБ"
echo

# -C - докачивает недокачанное, --retry переживает обрывы связи.
if curl -L --fail --retry 5 --retry-delay 3 -C - --progress-bar -o "$TARGET" "$URL"; then
  :
else
  echo >&2
  echo "curl не смог скачать файл." >&2
  echo "Скорее всего старый curl на 10.13 не договорился с TLS-сертификатом Hugging Face." >&2
  echo "Обход: скачайте файл на другом компьютере по ссылке" >&2
  echo "  $URL" >&2
  echo "и скопируйте его в $DIR" >&2
  exit 1
fi

GOT=$(stat -f%z "$TARGET" 2>/dev/null || echo 0)
if [ "$GOT" -ne "$WANT" ]; then
  echo
  echo "Внимание: размер $GOT байт, ожидалось $WANT." >&2
  echo "Файл недокачан или это другая ревизия модели." >&2
  echo "Повторите команду — curl продолжит с места обрыва (-C -)." >&2
  exit 1
fi

echo
echo "Готово: $TARGET"
echo "Дальше: bash scripts/03-run-server.sh \"$TARGET\""

#!/bin/bash
# 01-check-mac.sh — быстрая инвентаризация: что за Mac и что уже установлено.
# Ничего не меняет и не устанавливает. Запуск:  bash scripts/01-check-mac.sh

set -u

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }
row()  { printf '  %-14s %s\n' "$1:" "$2"; }

OS=$(sw_vers -productVersion 2>/dev/null || echo "unknown")
BUILD=$(sw_vers -buildVersion 2>/dev/null || echo "?")
ARCH=$(uname -m)
CPU=$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "?")
NCORE=$(sysctl -n hw.ncpu 2>/dev/null || echo 0)
BYTES=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
RAM_GB=$((BYTES / 1073741824))
MAJMIN=$(printf '%s' "$OS" | awk -F. '{print $1"."$2}')

bold "1. Система"
row "macOS" "$OS ($BUILD)"
row "Архитектура" "$ARCH"
row "Процессор" "$CPU"
row "Ядер" "$NCORE"
row "Память" "${RAM_GB} ГБ"

bold "2. Набор инструкций CPU (важно для скорости)"
FEAT=$(sysctl -n machdep.cpu.features 2>/dev/null | tr 'A-Z' 'a-z')
LEAF7=$(sysctl -n machdep.cpu.leaf7_features 2>/dev/null | tr 'A-Z' 'a-z')
case " $FEAT " in *" avx "*) AVX=yes ;; *) AVX=no ;; esac
case " $FEAT $LEAF7 " in *" avx2 "*) AVX2=yes ;; *) AVX2=no ;; esac
row "AVX" "$AVX"
row "AVX2" "$AVX2"
if [ "$AVX2" = "no" ]; then
  printf '  %-14s %s\n' "" "без AVX2 модель будет считать примерно в 2-3 раза медленнее"
fi

bold "3. Инструменты"
have() { command -v "$1" >/dev/null 2>&1 && echo "есть" || echo "НЕТ"; }
row "clang" "$(have clang)"; clang --version 2>/dev/null | head -n 1 | sed 's/^/                 /'
row "make" "$(have make)"
row "cmake" "$(have cmake)"; cmake --version 2>/dev/null | head -n 1 | sed 's/^/                 /'
row "curl" "$(have curl)"
row "tar" "$(have tar)"
row "xattr" "$(have xattr)"
XPATH=$(xcode-select -p 2>/dev/null || echo "не настроен")
row "xcode-select" "$XPATH"
if xcode-select -p >/dev/null 2>&1; then
  SDK=$(xcrun --show-sdk-version 2>/dev/null || echo "?")
  row "SDK" "macOS $SDK"
fi

bold "4. Вывод"
case "$ARCH" in
  arm64)
    echo "  Это Apple Silicon. Нативный Metal в llama.cpp работает с macOS 13.3+,"
    echo "  но на 10.13 таких машин не бывает — проверьте версию системы выше."
    ;;
esac

case "$MAJMIN" in
  10.13|10.14|10.15|10.16)
    echo "  Официальные готовые бинарники llama.cpp собраны с минимальной"
    echo "  версией macOS 13.3 (это зашито в release-workflow проекта)."
    echo "  На $OS они не запустятся: dyld: Symbol not found ... built for newer macOS."
    echo "  Рабочий путь для этой машины — сборка из исходников (см. README, шаг 3B)."
    ;;
  *)
    echo "  Если версия macOS >= 13.3, можно брать готовый бинарник с GitHub Releases."
    ;;
esac

if [ "$RAM_GB" -le 4 ]; then
  echo "  Память ${RAM_GB} ГБ: берите модель 0.5B (Q4_K_M, ~0.5 ГБ) и контекст 1024-2048."
elif [ "$RAM_GB" -le 8 ]; then
  echo "  Память ${RAM_GB} ГБ: комфортно 0.5B, нормально 1.5B (Q4_K_M, ~1.1 ГБ)."
else
  echo "  Память ${RAM_GB} ГБ: можно 1.5B или 3B (Q4_K_M)."
fi
echo
echo "  Дальше: bash scripts/02-download-model.sh small"

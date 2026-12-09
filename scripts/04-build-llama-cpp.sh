#!/bin/bash
# 04-build-llama-cpp.sh — собирает llama.cpp на macOS 10.13 (High Sierra, Intel x64).
#
# Тег по умолчанию b4200 (27.11.2024) — последний, который компилируется
# компилятором Apple clang 10.1: начиная со следующего коммита в ggml появился
# <filesystem>, а он есть только с macOS 10.15.
#
#   bash scripts/04-build-llama-cpp.sh
#   TAG=b4000 bash scripts/04-build-llama-cpp.sh          # другой тег (<= b4200)
#   WORK=/Volumes/External/llm bash scripts/04-build-llama-cpp.sh
#
# Требуется: Command Line Tools (clang 10.1) и CMake >= 3.14.

set -eu

TAG="${TAG:-b4200}"
WORK="${WORK:-$HOME/llm}"
SRC="$WORK/src"
ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { printf '\nОШИБКА: %s\n' "$*" >&2; exit 1; }

# --- зависимости ------------------------------------------------------------

command -v clang >/dev/null 2>&1 || die \
  "нет clang. Поставьте Command Line Tools: xcode-select --install
       или скачайте «Command Line Tools for Xcode 10.1» с developer.apple.com/download/more"

command -v cmake >/dev/null 2>&1 || die \
  "нет cmake. Скачайте сборку «macOS 10.13 or later» с https://cmake.org/download/,
       установите .dmg и добавьте /Applications/CMake.app/Contents/bin в PATH"

command -v curl >/dev/null 2>&1 || die "нет curl (странно для macOS)"
command -v tar >/dev/null 2>&1 || die "нет tar"

CMAKE_VER=$(cmake --version | head -n 1 | awk '{print $3}')
[ -n "$CMAKE_VER" ] || die "не удалось определить версию cmake"
CM_OK=$(printf '%s\n' "$CMAKE_VER" | awk -F. '{ if ($1 > 3 || ($1 == 3 && $2 >= 14)) print "ok" }')
[ "$CM_OK" = "ok" ] || die "cmake $CMAKE_VER слишком старый, нужен >= 3.14"

say "Компилятор: $(clang --version | head -n 1)"
say "CMake ${CMAKE_VER}, macOS $(sw_vers -productVersion), тег llama.cpp: ${TAG}"

# --- исходники --------------------------------------------------------------

mkdir -p "$SRC"
cd "$SRC"

if [ -d "llama.cpp-$TAG" ]; then
  say "Исходники уже на месте: $SRC/llama.cpp-$TAG"
else
  URL="https://github.com/ggml-org/llama.cpp/archive/refs/tags/${TAG}.tar.gz"
  say "Скачиваем $URL"
  curl -L --fail --retry 3 -o "llama-${TAG}.tar.gz" "$URL"
  tar xzf "llama-${TAG}.tar.gz"
fi

cd "llama.cpp-$TAG"

JOBS=$(sysctl -n hw.ncpu 2>/dev/null || echo 2)
if [ "$JOBS" -gt 4 ]; then JOBS=4; fi

# --- конфигурация -----------------------------------------------------------

say "Конфигурация"
cmake -B build -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=10.13 \
  -DGGML_METAL=OFF \
  -DGGML_OPENMP=OFF \
  -DGGML_BLAS=OFF \
  -DGGML_ACCELERATE=OFF \
  -DLLAMA_CURL=OFF \
  -DBUILD_SHARED_LIBS=OFF \
  -DLLAMA_BUILD_TESTS=OFF

# --- сборка ----------------------------------------------------------------

say "Сборка, потоков: ${JOBS}. На старом CPU это 15-40 минут"
if ! cmake --build build --config Release -j "$JOBS" --target llama-server llama-cli; then
  cat >&2 <<EOF

Сборка упала. Самые частые причины:

  error: 'filesystem' file not found
      => тег слишком новый. Нужен b4200 или старше:
         TAG=b4200 bash scripts/04-build-llama-cpp.sh

  Undefined symbols: ___kmpc_barrier / _ggml_barrier
      => OpenMP. Убедитесь, что в конфигурации есть -DGGML_OPENMP=OFF

  ld: malformed version number
      => нужен -DBUILD_SHARED_LIBS=OFF

  ld: symbol(s) not found for architecture x86_64
      => проверьте, что clang системный: which clang -> /usr/bin/clang

Если ничего не помогло — путь B из README: sudo port install llama.cpp
EOF
  exit 1
fi

# --- результат --------------------------------------------------------------

say "Копируем бинарники в $ROOT_DIR"
cp build/bin/llama-server "$ROOT_DIR/"
cp build/bin/llama-cli "$ROOT_DIR/"
chmod +x "$ROOT_DIR/llama-server" "$ROOT_DIR/llama-cli"

say "Готово"
"$ROOT_DIR/llama-server" --help 2>&1 | head -n 4 || true

cat <<EOF

Бинарники:
  $ROOT_DIR/llama-server
  $ROOT_DIR/llama-cli

Дальше:
  bash scripts/02-download-model.sh small
  bash scripts/03-run-server.sh
EOF

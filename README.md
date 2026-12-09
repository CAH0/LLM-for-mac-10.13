# Локальная LLM на старом Mac (macOS 10.13 High Sierra, Intel)

Пошаговая инструкция: поднять `llama-server` с веб-интерфейсом на
`http://127.0.0.1:8080` и общаться с моделью Qwen2.5 в браузере.

Всё, что нужно, — этот каталог и четыре скрипта в `scripts/`.

---

## 0. Коротко: почему так, а не «скачать готовый бинарник»

**llama.cpp — правильный выбор для этой машины.** Один самодостаточный бинарник,
никакого Python, никакого менеджера пакетов, CPU-режим по умолчанию, встроенный
чат в браузере и OpenAI-совместимый API на том же порту. Ollama, LM Studio и MLX
отпадают: они требуют macOS 12–14+ и (для MLX) Apple Silicon.

**Но есть нюанс, который ломает самый очевидный план.** Официальные готовые сборки
llama.cpp для macOS **не запустятся на 10.13** — и не запускались никогда:

- в текущем `release.yml` macOS-x64 собирается с `-DCMAKE_OSX_DEPLOYMENT_TARGET=13.3`
  (а arm64 — на раннере `macos-26`), то есть минимальная версия системы в бинарнике — **13.3**;
- в 2024–2025 годах x64 собирался на раннерах `macos-12`/`macos-13` без явного
  deployment target, и в бинарник попадала версия системы раннера — 12/13;
- в 2023-м macOS-бинарников в релизах вообще не было (только Windows).

Итог: любой официальный `llama-*-bin-macos-x64` на 10.13 падает при старте с
`dyld: Symbol not found ... (built for macOS 13.3 which is newer than running OS)`
или с ошибкой по символу из `libSystem`/`Accelerate`. Проверяется это одной
командой (см. шаг 2).

Поэтому рабочий маршрут для 10.13 один: **собрать llama.cpp на самой машине** из
исходников той версии, которая ещё компилируется компилятором High Sierra
(Apple clang 10.1 / SDK 10.13). Подходящая версия есть — тег **`b4200`** (27.11.2024):

- последний тег до коммита `3420909`, который принёс `#include <filesystem>`
  в `ggml/src/ggml-backend-reg.cpp`. `std::filesystem` появился в macOS 10.15,
  на 10.13 его нет вообще — начиная с этой версии сборка невозможна;
- Qwen2/Qwen2.5 уже поддерживаются (`qwen2` + BPE-претокенизатор из PR #7114);
- сборка — обычный CMake, без Python и без внешних библиотек;
- сервер называется `llama-server`, порт по умолчанию 8080, WebUI встроен.

Дальше — два пути. **Путь A** (рекомендуемый) — собрать `b4200` на Mac.
**Путь B** — если сборка не завелась: MacPorts (там для 10.13/10.14 сборка
llama.cpp поддерживается отдельными патчами, но это долго).

---

## 1. Что понадобится

| Что | Зачем | Где взять |
|---|---|---|
| macOS 10.13, Intel x64 | — | уже есть |
| 4 ГБ RAM минимум, 8 ГБ комфортно | модель + контекст | — |
| ~5 ГБ свободного диска | исходники + сборка + модель | — |
| Command Line Tools (clang 10.1) | компилятор | `xcode-select --install` или [developer.apple.com/download/more](https://developer.apple.com/download/more/) → «Command Line Tools for Xcode 10.1» |
| CMake ≥ 3.14 | сборка | [cmake.org/download](https://cmake.org/download/) → сборка с пометкой **«macOS 10.13 or later»** (`.dmg`) |

Brew не нужен. Python не нужен. Модель уже в GGUF — конвертировать нечего.

---

## 2. Проверить машину (2 минуты)

```bash
bash scripts/01-check-mac.sh
```

Скрипт печатает версию системы, архитектуру, RAM, наличие AVX/AVX2, наличие
`clang`/`make`/`cmake`/`curl` и делает вывод, какой путь вам подходит.

Если хочется убедиться в проблеме готового бинарника своими глазами — скачайте
любой свежий `llama-*-bin-macos-x64.tar.gz` со [страницы релизов](https://github.com/ggml-org/llama.cpp/releases),
распакуйте и выполните:

```bash
otool -l ./llama-cli | grep -A3 LC_BUILD_VERSION
```

Увидите `minos 13.3` — это и есть причина, по которой бинарник не стартует на 10.13.
(В релизах 2024–2025 годов расширение архива `.zip`, в 2026-м — `.tar.gz`.)

### Готовый бинарник — вариант для macOS 13.3+ (на 10.13 не подойдёт)

Если когда-нибудь эта же инструкция понадобится на машине с macOS 13.3 или новее,
самый простой путь — вообще без сборки:

```bash
mkdir -p ~/llm && cd ~/llm
curl -L -o llama.tar.gz \
  https://github.com/ggml-org/llama.cpp/releases/download/b13097/llama-b13097-bin-macos-x64.tar.gz
tar xzf llama.tar.gz
xattr -dr com.apple.quarantine llama-b13097          # снять карантин Gatekeeper
./llama-b13097/llama-server -m ~/llm/models/qwen2.5-0.5b-instruct-q4_k_m.gguf \
  --host 127.0.0.1 --port 8080 -ngl 0
```

Номер сборки (`b13097`) — это просто последний релиз на момент написания; на
[странице релизов](https://github.com/ggml-org/llama.cpp/releases) берите
актуальный `llama-<номер>-bin-macos-x64.tar.gz`. **На High Sierra так делать
нельзя** — см. выше.

---

## 3A. Путь A: сборка llama.cpp на самом Mac (рекомендуется)

### 3A.1. Компилятор

```bash
xcode-select --install
clang --version      # ожидаем Apple LLVM version 10.0.0 (clang-1000.11.45.5)
```

Если `xcode-select --install` отвечает «не найдено» (Apple убрала старые пакеты
из автоматической выдачи) — скачайте **Command Line Tools for Xcode 10.1** вручную:
[developer.apple.com/download/more](https://developer.apple.com/download/more/)
(нужен бесплатный Apple ID), установите `.dmg`.

### 3A.2. CMake

Скачайте с [cmake.org/download](https://cmake.org/download/) вариант
**macOS 10.13 or later**, установите `.dmg`, затем в самом CMake:

`Tools → How to Install For Command Line Use` — либо просто добавьте в `PATH`:

```bash
echo 'export PATH="/Applications/CMake.app/Contents/bin:$PATH"' >> ~/.bash_profile
source ~/.bash_profile
cmake --version    # нужно >= 3.14
```

### 3A.3. Сборка

```bash
bash scripts/04-build-llama-cpp.sh
```

Скрипт скачивает исходники тега `b4200`, конфигурирует и собирает. Ключевые
флаги (можете выполнить руками то же самое):

```bash
curl -L -o llama-b4200.tar.gz \
  https://github.com/ggml-org/llama.cpp/archive/refs/tags/b4200.tar.gz
tar xzf llama-b4200.tar.gz
cd llama.cpp-b4200

cmake -B build -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=10.13 \
  -DGGML_METAL=OFF \
  -DGGML_OPENMP=OFF \
  -DGGML_BLAS=OFF \
  -DGGML_ACCELERATE=OFF \
  -DLLAMA_CURL=OFF \
  -DBUILD_SHARED_LIBS=OFF \
  -DLLAMA_BUILD_TESTS=OFF

cmake --build build --config Release -j2 --target llama-server llama-cli
```

Почему каждый флаг:

- `CMAKE_OSX_DEPLOYMENT_TARGET=10.13` — чтобы бинарник вообще согласился работать на 10.13;
- `GGML_METAL=OFF` — Metal-бэкенду нужен более новый SDK, на старых GPU он всё равно бесполезен;
- `GGML_OPENMP=OFF` — иначе на 10.13 падает линковка (`Undefined symbols: ___kmpc_barrier`);
- `GGML_BLAS=OFF`, `GGML_ACCELERATE=OFF` — «новый LAPACK» в Accelerate требует macOS 13.3;
- `LLAMA_CURL=OFF` — не тянем libcurl;
- `BUILD_SHARED_LIBS=OFF` — статическая сборка, лечит `ld: malformed version number` на старом линкере;
- `-j2` — на 2-ядерном CPU больше потоков только мешает. Сборка идёт 15–40 минут,
  это нормально, прогресс виден по строкам `[ 42%] Building ...`.

Готовые бинарники появятся в `build/bin/llama-server` и `build/bin/llama-cli`;
скрипт копирует их в корень проекта, чтобы `scripts/03-run-server.sh` их нашёл.

Честно о доказательствах: этот маршрут собран из документации проекта и
issue-трекеров — тег `b4200` действительно последний до появления `<filesystem>`,
флаги взяты из отчётов о сборке под старые macOS (issue #11612, MacPorts Trac #71870).
Первого подтверждённого отчёта «стоковый clang 10.1 + SDK 10.13, сборка прошла»
в трекере нет, поэтому шаги диагностики встроены в скрипт, а в разделе 7 есть
что делать при каждом типе ошибки.

## 3B. Если сборка не завелась: MacPorts

MacPorts до сих пор собирает llama.cpp на 10.13/10.14 — в порте за это отвечают
`legacysupport.use_mp_libcxx`, свой `clang-20` и `-DGGML_OPENMP=OFF`.

```bash
# 1) поставить MacPorts для High Sierra: https://www.macports.org/install.php
# 2) затем:
sudo port selfupdate
sudo port install llama.cpp
```

Это долго (часы на старом CPU) и требует Xcode CLT, но это единственный
подтверждённый в трекере вариант сборки свежих версий на 10.13. Готовый
`llama-server` окажется в `/opt/local/bin/`.

---

## 4. Модель

```bash
bash scripts/02-download-model.sh small     # Qwen2.5-0.5B, ~0.5 ГБ
bash scripts/02-download-model.sh medium    # Qwen2.5-1.5B, ~1.1 ГБ
```

Или руками:

```bash
mkdir -p ~/llm/models && cd ~/llm/models

# 0.5B — для 4 ГБ RAM и слабых CPU
curl -L -C - -o qwen2.5-0.5b-instruct-q4_k_m.gguf \
  https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf

# 1.5B — заметно умнее, но в 2-3 раза медленнее
curl -L -C - -o qwen2.5-1.5b-instruct-q4_k_m.gguf \
  https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf
```

| Модель | Файл | Размер | RAM под неё | Ориентир скорости на Core i5 2012 |
|---|---|---|---|---|
| Qwen2.5-0.5B-Instruct Q4_K_M | `qwen2.5-0.5b-instruct-q4_k_m.gguf` | 0.49 ГБ | ~1 ГБ | 8–20 ток/с |
| Qwen2.5-1.5B-Instruct Q4_K_M | `qwen2.5-1.5b-instruct-q4_k_m.gguf` | 1.12 ГБ | ~1.8 ГБ | 3–8 ток/с |

Модель влезает в память с запасом даже на 4 ГБ. Если совсем тяжко — есть
`q2_k` (0.4 ГБ) и `q3_k_m` (0.43 ГБ) в тех же репозиториях, качество ниже.

Если curl на 10.13 не договорится с TLS-сертификатом Hugging Face — скачайте
файл на другом компьютере по той же ссылке и перенесите на Mac (флешка, AirDrop
не нужен, подойдёт обычная сеть).

---

## 5. Запуск сервера

```bash
bash scripts/03-run-server.sh
```

Или вручную:

```bash
./llama-server \
  -m ~/llm/models/qwen2.5-0.5b-instruct-q4_k_m.gguf \
  --host 127.0.0.1 \
  --port 8080 \
  -c 2048 \
  -t 2 \
  -ngl 0
```

- `-c 2048` — контекст. На 4 ГБ RAM ставьте `-c 1024`, на 8 ГБ можно `-c 4096`.
- `-t 2` — число потоков = физические ядра (не гипертрейдинг). На 4-ядерном — `-t 4`.
- `-ngl 0` — «0 слоёв на GPU», то есть чистый CPU. В CPU-сборке это no-op, но
  команда остаётся корректной и для сборок с GPU-бэкендом.

В терминале появится примерно такое:

```
llama_model_loader: loaded meta data with 27 key-value pairs ...
llama_new_context_with_model: n_ctx = 2048
main: server is listening on http://127.0.0.1:8080 - starting the main loop
srv  update_slots: all slots are idle
```

Останавливается сервер через `Ctrl+C`.

---

## 6. Проверка

**Браузер.** Откройте <http://127.0.0.1:8080>. Должен открыться встроенный чат:
поле ввода, настройки сэмплинга справа, ответ печатается по мере генерации.

> Safari 13 на High Sierra может не переварить современный WebUI. Если страница
> пустая — откройте адрес в Chrome (последняя версия для 10.13 — 116) или
> Firefox 115 ESR. Это не проблема сервера.

**Терминал (быстрее всего проверить, что модель жива), из каталога проекта:**

```bash
./llama-cli -m ~/llm/models/qwen2.5-0.5b-instruct-q4_k_m.gguf \
  -p "Привет! Кто ты?" -n 64
```

**API (если WebUI не открывается):**

```bash
curl http://127.0.0.1:8080/health
# {"status":"ok"}

curl http://127.0.0.1:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"Скажи привет по-русски"}],"max_tokens":64}'
```

Это стандартный OpenAI-совместимый эндпоинт: к нему можно подключить любой
лёгкий клиент, который умеет «OpenAI Compatible → Base URL `http://127.0.0.1:8080/v1`»
(например, старый Chatbox, Open WebUI на другой машине, или свой скрипт).

---

## 7. Возможные проблемы

**`dyld: Symbol not found ... built for macOS 13.3 which is newer than running OS`**
Это готовый бинарник с GitHub. На 10.13 он не заработает никак — только сборка (шаг 3A).

**`error: 'filesystem' file not found` при сборке**
Взяли слишком новый тег. Нужен `b4200` или более ранний (до 01.12.2024).
Проверьте: `grep -n filesystem ggml/src/ggml-backend-reg.cpp` не должен ничего находить.

**`Undefined symbols: ___kmpc_barrier`, `_ggml_barrier`**
OpenMP. Пересоберите с `-DGGML_OPENMP=OFF`.

**`ld: malformed version number`**
Добавьте `-DBUILD_SHARED_LIBS=OFF`.

**Ошибка про Metal, `xcrun: error`, `metal: command not found`**
В `build/` осталась конфигурация с `GGML_METAL=ON`. Удалите каталог сборки
(`rm -rf build`) и запустите `cmake` заново с `-DGGML_METAL=OFF`.

**`cmake: command not found`, хотя CMake.app установлен**
Не прописан `PATH`:

```bash
export PATH="/Applications/CMake.app/Contents/bin:$PATH"
```

**Модель не грузится, `failed to allocate`, `Killed: 9`, система свопится**
Не хватает RAM. Уменьшите контекст (`-c 1024`), возьмите `q3_k_m`/`q2_k`,
закройте браузер и другие приложения. На 4 ГБ RAM 1.5B лучше не запускать.

**Очень медленно, 1–2 ток/с**
Ожидаемо для CPU без AVX2 (проверьте шаг 2). Что помогает: `-t` = число физических
ядер, модель 0.5B, квант Q4_K_M/Q3_K_M, контекст 1024–2048. GPU тут не поможет:
Metal в этой сборке выключен, а драйверы старых GPU всё равно не потянут.

**Safari показывает пустую страницу, в терминале ошибок нет**
Смените браузер (Chrome 116 / Firefox 115 ESR) или работайте через API/`llama-cli`.

**`Address already in use`, порт 8080 занят**

```bash
lsof -i :8080          # кто занял
PORT=8090 bash scripts/03-run-server.sh
```

**Gatekeeper: «Не удаётся открыть программу, так как она от неустановленного разработчика»**
Бывает с *скачанными* бинарниками (собранные локально не карантинятся):

```bash
xattr -dr com.apple.quarantine ./llama-server ./llama-cli
```

Либо «Системные настройки» → «Защита и безопасность» → «Всё равно открыть»,
либо правый клик по файлу → «Открыть».

**Ответы модели — мусор, обрывки, повторяет вопрос**
Не применился chat-шаблон. Добавьте `--chat-template chatml` (Qwen использует ChatML)
или обновитесь в пределах допустимых тегов (≤ `b4200`).

**`xcode-select: error: no developer tools were found`**
CLT не установлены или слетели: `sudo xcode-select --reset`, при необходимости
переустановите CLT 10.1.

**Мало места на диске**
Исходники + сборка ≈ 1.5 ГБ, модель 0.5–1.1 ГБ. Ставьте `WORK`/`DEST` на внешний диск:
`WORK=/Volumes/External/llm bash scripts/04-build-llama-cpp.sh`.

**Сборка падает, а причину понять не удаётся**
Не тратьте вечер: путь 3B (MacPorts) собирает llama.cpp на 10.13 с уже готовыми
патчами — просто долго. Либо соберите бинарник на другой машине с macOS и
`-DCMAKE_OSX_DEPLOYMENT_TARGET=10.13` и перенесите его сюда.

---

## 8. Все команды подряд (для копирования)

```bash
# 0) что за машина
bash scripts/01-check-mac.sh

# 1) инструменты: clang 10.1 и CMake >= 3.14 (ставится один раз, вручную)

# 2) сборка (15-40 мин)
bash scripts/04-build-llama-cpp.sh

# 3) модель (~0.5 ГБ)
bash scripts/02-download-model.sh small

# 4) сервер — занимает это окно Терминала, остановка по Ctrl+C
bash scripts/03-run-server.sh

# 5) в другом окне Терминала или в браузере:
open http://127.0.0.1:8080
```

---

## 9. Ссылки

- llama.cpp, релизы и теги: <https://github.com/ggml-org/llama.cpp/releases>
- Тег `b4200` (целевая версия для 10.13): <https://github.com/ggml-org/llama.cpp/tree/b4200>
- Архив исходников этого тега: <https://github.com/ggml-org/llama.cpp/archive/refs/tags/b4200.tar.gz>
- CMake: <https://cmake.org/download/>
- Apple Developer Downloads (CLT 10.1): <https://developer.apple.com/download/more/>
- MacPorts: <https://www.macports.org/install.php>
- Qwen2.5-0.5B-Instruct-GGUF: <https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF>
- Qwen2.5-1.5B-Instruct-GGUF: <https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF>
- Зеркало (альтернативные кванты): <https://huggingface.co/bartowski/Qwen2.5-0.5B-Instruct-GGUF>

Доказательства по версиям macOS:
[issue #26370](https://github.com/ggml-org/llama.cpp/issues/26370) (dyld и minos),
[PR #26375](https://github.com/ggml-org/llama.cpp/pull/26375) (откуда взялся deployment target),
[issue #11612](https://github.com/ggml-org/llama.cpp/issues/11612) (`std::filesystem` и 10.13).

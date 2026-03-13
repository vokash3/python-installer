#!/bin/bash

# По умолчанию строгий режим выключен
# set -euo pipefail

trap 'echo "Ошибка на строке $LINENO"' ERR

DEFAULT_VERSION="3.14.3"
VERSION="${1:-$DEFAULT_VERSION}"
DIR="${2:-$HOME/src/python-${VERSION}}"

# Для venv:
PY_MAJOR_MINOR="${VERSION%.*}"       # 3.14.x -> 3.14
PY_BIN="python${PY_MAJOR_MINOR}"     # python3.14
VENV_DIR="${HOME}/venv-python-${PY_MAJOR_MINOR}"

# Список полезных тулзов: name;pip_package(ы);краткое_описание
DEV_TOOLS=(
"IPython;ipython;Интерактивная оболочка IPython"
"Black;black;Форматтер кода"
"Mypy;mypy;Статическая типизация"
"Pylint;pylint;Линтер кода"
"Pytest;pytest;Тестовый фреймворк"
"HTTPX;httpx[http2,cli];HTTP клиент (sync/async, HTTP/2, CLI)"
"Pydantic;pydantic[email];Валидация данных, EmailStr и схемы"
"Locust;locust;Нагрузочное тестирование HTTP/гRPC"
"Aiogram;aiogram;Телеграм-боты (async)"
"Gunicorn;gunicorn;WSGI/ASGI сервер"
"Flask;flask;Минималистичный веб-фреймворк"
"FastAPI;fastapi;ASGI веб-фреймворк"
"SQLAlchemy;SQLAlchemy;ORM и работа с БД"
"python-dotenv;python-dotenv;Загрузка переменных окружения из .env"
"PyYAML;PyYAML;Парсер/эмиттер YAML"
"Cryptography;cryptography;Криптографическая библиотека"
"Nuitka;nuitka;Компилятор Python → бинарники (Nuitka)"
"Kivy;kivy;GUI/мобильные приложения (Kivy)"
)

# Группа data/ML-инструментов
DATA_TOOLS=(
"Pandas;pandas;Табличные данные и анализ"
"NumPy;numpy;Базовые массивы и математика"
"Matplotlib;matplotlib;Построение графиков"
"Faker;Faker;Генерация фейковых данных"
"PyTorch;torch;Библиотека для глубокого обучения"
"Seaborn;seaborn;Статистические визуализации поверх Matplotlib"
"scikit-learn;scikit-learn;Классический ML (sklearn)"
)

# Группа сред разработки
IDES=(
"JupyterLab;jupyterlab;Веб-интерфейс для ноутбуков"
"Spyder;spyder;IDE в стиле MATLAB"
)

confirm() {
  local prompt="$1"
  read -r -p "$prompt [y/N] " answer
  case "$answer" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *)                 return 1 ;;
  esac
}

confirm_yes_default() {
  local prompt="$1"
  read -r -p "$prompt [Y/n] " answer
  case "$answer" in
    [nN]|[nN][oO]) return 1 ;;  # явное нет
    *)             return 0 ;;  # Enter, y, yes → да
  esac
}

create_venv() {
  local py_bin="$1"
  local venv_dir="$2"

  echo ">>> Создаём venv в ${venv_dir} с помощью ${py_bin}"
  "$py_bin" -m venv "$venv_dir"
  # shellcheck disable=SC1090
  source "${venv_dir}/bin/activate"
  echo ">>> Обновляем pip"
  pip install --upgrade pip
}

download_dependencies() {
  echo "ПОДТЯГИВАЕМ НЕОБХОДИМЫЕ БИБЛИОТЕКИ ДЛЯ СБОРКИ ИЗ ИСХОДНИКОВ"

  sudo apt update
  sudo apt install -y build-essential libreadline-dev libncursesw5-dev \
    libssl-dev libsqlite3-dev tk-dev libgdbm-dev libc6-dev \
    libbz2-dev libffi-dev zlib1g-dev
}

install_python_from_source() {
  local version="$1"
  local dir="$2"

  download_dependencies

  echo ">>> Готовим каталог: ${dir}"
  mkdir -p "$dir"
  cd "$dir"

  local tarball="Python-${version}.tgz"
  local src_dir="Python-${version}"

  if [[ ! -f "$tarball" ]]; then
    echo ">>> Загружаем Python ${version} через wget"
    if command -v wget >/dev/null 2>&1; then
      wget "https://www.python.org/ftp/python/${version}/${tarball}"
    elif command -v curl >/dev/null 2>&1; then
      curl -LO "https://www.python.org/ftp/python/${version}/${tarball}"
    else
      echo "Нужен wget или curl для скачивания Python."
      exit 1
    fi
  else
    echo ">>> Архив уже есть: ${tarball}"
  fi

  if [[ -d "$src_dir" ]]; then
    echo ">>> Каталог ${src_dir} уже существует, переиспользуем"
  else
    echo ">>> Распаковка архива в ${dir}"
    tar -xzf "$tarball"
  fi

  cd "$src_dir"

  echo ">>> Конфигурируем сборку"
  ./configure --enable-optimizations

  echo ">>> Сборка (make -j\"$(nproc)\")"
  make -j"$(nproc)"

  echo ">>> Установка через make altinstall (не трогаем системный python)"
  sudo make altinstall

  echo ">>> Готово. Проверка версии:"
  command -v "python${version%.*}" || true
  "python${version%.*}" --version || true
}

install_qt_designer_for_pyqt5() {
  echo ">>> Устанавливаем Qt Designer (Qt5) из пакетов дистрибутива"
  sudo apt update
  sudo apt install -y qttools5-dev-tools  # содержит designer-qt5
}

install_qt_designer_for_pyside6() {
  echo ">>> Устанавливаем Qt Designer (Qt6) из пакетов дистрибутива"
  sudo apt update
  sudo apt install -y designer-qt6 || {
    echo "designer-qt6 недоступен в репозитории — пропускаем."
  }
}

choose_qt_stack_and_install() {
  echo
  echo "=== Выбор Qt-стека (GUI) ==="
  echo "1) PyQt5 + Qt Designer (Qt5)"
  echo "2) PySide6 + Qt Designer (Qt6, если доступен)"
  echo "3) Ничего не ставить"
  read -r -p "Выберите вариант [1/2/3] (по умолчанию 3): " qt_choice

  case "$qt_choice" in
    1)
      if confirm "Установить PyQt5? (Qt bindings для Python, PyQt5)"; then
        echo ">>> Устанавливаем PyQt5 в venv"
        pip install PyQt5
        if confirm "Установить Qt Designer (Qt5, пакет qttools5-dev-tools)?"; then
          install_qt_designer_for_pyqt5
        else
          echo "Пропускаем Qt Designer (Qt5)."
        fi
      else
        echo "Пропускаем PyQt5 и Qt Designer (Qt5)."
      fi
    ;;
    2)
      if confirm "Установить PySide6? (Qt bindings для Python, PySide6)"; then
        echo ">>> Устанавливаем PySide6 в venv"
        pip install PySide6
        if confirm "Установить Qt Designer для PySide6 (designer-qt6/pyside6-designer)?"; then
          install_qt_designer_for_pyside6
          echo "В venv будет доступен инструмент pyside6-designer."
        else
          echo "Пропускаем Qt Designer для PySide6."
        fi
      else
        echo "Пропускаем PySide6 и Qt Designer (Qt6)."
      fi
    ;;
    *)
      echo "Qt-стек не будет установлен."
    ;;
  esac
}

install_tool_in_venv() {
  local name="$1"
  local pip_pkgs="$2"
  local desc="$3"

  if confirm "Установить ${name}? (${desc})"; then
    echo ">>> Устанавливаем ${name}: pip install ${pip_pkgs}"
    pip install ${pip_pkgs}
  else
    echo "Пропускаем ${name}."
  fi
}

install_tools_in_venv() {
  echo
  echo "=== ДОПОЛНИТЕЛЬНЫЕ ИНСТРУМЕНТЫ (ставим в venv ${VENV_DIR}) ==="
  echo

  # DEV-набор
  if confirm "Установить весь dev-набор (линтеры, тесты, веб, httpx, pydantic и т.д.) без дополнительных вопросов?"; then
    for item in "${DEV_TOOLS[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      echo ">>> [DEV AUTO] ${name}: pip install ${pkgs}"
      pip install ${pkgs}
    done
  else
    echo ">>> Поштучная установка dev-инструментов:"
    for item in "${DEV_TOOLS[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      install_tool_in_venv "$name" "$pkgs" "$desc"
    done
  fi

  echo
  # DATA/ML-набор
  if confirm "Установить весь data/ML-набор (pandas, numpy, matplotlib, torch и т.д.) без дополнительных вопросов?"; then
    for item in "${DATA_TOOLS[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      echo ">>> [DATA AUTO] ${name}: pip install ${pkgs}"
      pip install ${pkgs}
    done
  else
    echo ">>> Поштучная установка data/ML-инструментов:"
    for item in "${DATA_TOOLS[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      install_tool_in_venv "$name" "$pkgs" "$desc"
    done
  fi

  # DEV-набор
  if confirm "Установить IDE (Spyder, JupyterLab) без дополнительных вопросов?"; then
    for item in "${IDES[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      echo ">>> [DEV AUTO] ${name}: pip install ${pkgs}"
      pip install ${pkgs}
    done
  else
    echo ">>> Поштучная установка IDEs:"
    for item in "${IDES[@]}"; do
      IFS=';' read -r name pkgs desc <<< "$item"
      install_tool_in_venv "$name" "$pkgs" "$desc"
    done
  fi

  echo
}

echo "УСТАНОВЩИК PYTHON ${VERSION} ИЗ ИСХОДНИКОВ"
if ! command -v apt >/dev/null 2>&1; then
  echo "Этот скрипт рассчитан на Debian/Ubuntu/Linux Mint."
  exit 1
fi
echo "ПРОВЕРЕНО НА Linux Mint 21.3 x64"

echo "УСТАНОВЛЕННЫЕ ВЕРСИИ PYTHON В СИСТЕМЕ:"
compgen -c | grep -E '^python3(\.[0-9]+)?$' | sort -u

echo "******************************"

echo "Вы выбрали установку Python версии: ${VERSION}"
echo "Каталог для исходников: ${DIR}"
echo "Ожидаемый бинарь: ${PY_BIN}"
echo "Venv будет создан в: ${VENV_DIR}"
echo

PYTHON_INSTALLED=0

if confirm "ВЫ ДЕЙСТВИТЕЛЬНО ХОТИТЕ УСТАНОВИТЬ PYTHON ${VERSION}?"; then
  install_python_from_source "$VERSION" "$DIR"
  PYTHON_INSTALLED=1
else
  echo ">>> Установка Python пропущена по решению пользователя."
fi

# --- Блок работы с venv и доп. инструментами ---

# Если Python не ставили в этом запуске — проверим, есть ли он
if [[ "$PYTHON_INSTALLED" -eq 0 ]]; then
  if ! command -v "$PY_BIN" >/dev/null 2>&1; then
    echo ">>> ${PY_BIN} не найден в PATH, не сможем создать venv под него."
    echo "Дополнительные инструменты будут пропущены."
    exit 0
  fi
fi

if ! confirm_yes_default "Создать и использовать venv (${VENV_DIR}) под ${PY_BIN} для доп. инструментов?"; then
  echo ">>> Пользователь отказался от venv, доп. инструменты ставить не будем."
  exit 0
fi

if [[ -d "$VENV_DIR" ]]; then
  echo ">>> Venv ${VENV_DIR} уже существует."
  if confirm_yes_default "Использовать существующий venv и показать установленные пакеты?"; then
    # shellcheck disable=SC1090
    source "${VENV_DIR}/bin/activate"
    echo ">>> Используем существующее окружение."
    echo ">>> Установленные пакеты (pip list):"
    pip list
  else
    echo ">>> Пересоздаём venv ${VENV_DIR}"
    rm -rf "${VENV_DIR}"
    create_venv "$PY_BIN" "$VENV_DIR"   # внутри сделает source + upgrade pip
  fi
else
  create_venv "$PY_BIN" "$VENV_DIR"     # тоже делает source + upgrade pip
fi

echo
choose_qt_stack_and_install

echo
echo "=== ДОПОЛНИТЕЛЬНЫЕ ИНСТРУМЕНТЫ (ставим в venv ${VENV_DIR}) ==="
echo

install_tools_in_venv

echo
echo "Готово."
echo "Чтобы работать в этом окружении:"
echo "  source ${VENV_DIR}/bin/activate"
echo "После активации доступны выбранные Qt-инструменты и остальные тулзы."

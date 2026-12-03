# Флаги, допустимые только для компиляции C++.
#
# PlatformIO передаёт build_flags и в C-, и в C++-компиляцию. Для C-файлов
# фреймворка CMSIS (system_stm32f1xx.c) GCC отвечает
#   cc1: error: command line option '-fno-rtti' is valid for C++/ObjC++ but
#   not for C [-Werror]
# и валит сборку: -Werror превращает это предупреждение в ошибку. Проверено
# и на -fno-exceptions, -fno-threadsafe-statics, -fno-use-cxa-atexit.
#
# Поэтому C++-специфичные флаги вынесены из build_flags сюда и добавляются
# только в CXXFLAGS. Скрипт подключается как pre: для обоих окружений.

Import("env")

env.Append(
    CXXFLAGS=[
        "-fno-exceptions",
        "-fno-rtti",
        "-fno-threadsafe-statics",
        "-fno-use-cxa-atexit",
    ]
)

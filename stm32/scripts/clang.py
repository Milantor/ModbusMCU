# Подмена GCC на clang 21 для сборки под cortex-m3.
#
# Зачем: GCC из пакета PlatformIO — 7.2.1 (платформа ststm32 20.0.0 тянет
# toolchain-gccarmnoneeabi@1.70201.0), он знает максимум -std=gnu++17.
# clang 21 даёт настоящий C++23 и более строгие диагностики.
#
# Из пакета GCC берём только то, чего у clang нет:
#   newlib-nano и libgcc (готовые бинарники под thumb/v7-m) + binutils (ld, objcopy, size).
# Библиотеки и хедеры берутся из второй установленной версии тулчейна — 9.2.1
# (toolchain-gccarmnoneeabi), она лежит рядом и платформой не выбирается.
#
# Скрипт подключается как pre:scripts/clang.py — см. комментарий у apply_clang,
# почему одного Replace(CC=...) при загрузке скрипта недостаточно.
#
# Почему столько флагов руками:
#   --sysroot        без него clang не находит ни <stdint.h>, ни newlib
#   -isystem ...c++  хедеры libstdc++ сами не находятся, GCC-инсталляцию clang не детектит
#   --ld-path        иначе берётся хостовый ld.bfd и падает на "unrecognized emulation armelf"
#   -nostdlib        иначе clang подставляет хостовые -lc++ и -lgcc_s
#   -nostartfiles    crt-объекты не нужны, стартовый код даёт CMSIS
#   -fshort-enums    ABI: newlib и libgcc собраны GCC с короткими enum
#   -specs=...       clang не поддерживает вовсе (игнорирует с warning), поэтому
#                    libc_nano и nosys линкуются явно через LIBS

import os
from pathlib import Path

Import("env")

CLANG = "/usr/bin/clang-21"
CLANGXX = "/usr/bin/clang++-21"

TC = Path(os.path.expanduser("~/.platformio/packages/toolchain-gccarmnoneeabi"))
SYSROOT = TC / "arm-none-eabi"
BIN = TC / "bin"
CXX_INC = SYSROOT / "include" / "c++" / "9.2.1"
GCC_LIB = TC / "lib" / "gcc" / "arm-none-eabi" / "9.2.1" / "thumb" / "v7-m" / "nofp"
NEWLIB = SYSROOT / "lib" / "thumb" / "v7-m" / "nofp"

for path in (CLANG, CLANGXX, CXX_INC, GCC_LIB, NEWLIB):
    if not Path(path).exists():
        raise SystemExit(f"clang.py: не найдено {path}")

target_flags = [
    "--target=thumbv7m-none-eabi",
    f"--sysroot={SYSROOT}",
    "-mcpu=cortex-m3",
    "-mthumb",
]

compile_flags = target_flags + [
    f"-isystem{CXX_INC}",
    f"-isystem{CXX_INC / 'arm-none-eabi'}",
    "-ffreestanding",
    "-fshort-enums",
]
link_flags = target_flags + [
    f"--ld-path={BIN / 'arm-none-eabi-ld'}",
    "-nostdlib",
    "-nostartfiles",
    "-fshort-enums",
    f"-L{NEWLIB}",
    f"-L{GCC_LIB}",
]


def apply_clang(tool_env):
    """Подменяет инструменты и добавляет флаги в переданное окружение."""
    tool_env.Replace(
        CC=CLANG,
        CXX=CLANGXX,
        AS=CLANGXX,
        LINK=CLANGXX,
        AR=str(BIN / "arm-none-eabi-ar"),
        OBJCOPY=str(BIN / "arm-none-eabi-objcopy"),
        SIZE=str(BIN / "arm-none-eabi-size"),
    )
    tool_env.Append(
        CCFLAGS=compile_flags,
        ASFLAGS=target_flags,
        LINKFLAGS=link_flags,
    )
    # Порядок важен: libc_nano и libgcc ссылаются друг на друга,
    # поэтому libc_nano идёт дважды — стандартный приём против
    # "undefined reference" на __aeabi_* из кода newlib.
    tool_env.Append(LIBS=["c_nano", "nosys", "m", "gcc", "c_nano"])


# Точка применения — не загрузка скрипта, а вызов env.BuildProgram().
#
# SCons фиксирует команду компиляции в момент создания узла сборки, а узлы
# создаёт env.BuildProgram() внутри платформенного build-скрипта
# (ststm32/builder/main.py). Скрипт подключён как pre:, то есть до этого вызова,
# но платформа в начале своего скрипта сама делает Replace(CC="arm-none-eabi-gcc").
# Поэтому единственный момент, когда наше значение никто не перезапишет,
# а узлы ещё не созданы, — начало env.BuildProgram(). Заодно это гарантирует,
# что клон projenv (piolib.py: self.env = env.Clone()) унаследует clang.
_platform_build_program = env.BuildProgram


def _build_program_with_clang(*args, **kwargs):
    # SCons уже передал окружение в args (AddMethod подставляет его сам),
    # а _platform_build_program — метод, привязанный к env: повторно его не передаём.
    apply_clang(env)

    program = _platform_build_program()
    # Фреймворк CMSIS добавляет --specs=nano.specs/nosys.specs уже внутри
    # BuildProgram; clang их не поддерживает и предупреждает. Библиотеки
    # линкуются явно через LIBS, поэтому спецификации просто убираем.
    env.Replace(
        LINKFLAGS=[f for f in env["LINKFLAGS"] if not str(f).startswith("--specs=")]
    )
    return program


env.AddMethod(_build_program_with_clang, "BuildProgram")

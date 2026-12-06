/*
 * Linker script for STM32F103C8T6: 64 KiB flash at 0x08000000, 20 KiB SRAM at
 * 0x20000000. Written for this project instead of copying the ST template, so
 * that every section has a reason to exist.
 *
 * Section map:
 *   FLASH: .isr_vector -> .text -> .rodata -> .ARM.exidx -> .init_array
 *   RAM:   .data (loaded from flash, copied by the startup code) -> .bss
 *          -> ._user_heap_stack (reserved, not loaded)
 */

ENTRY(Reset_Handler)

/* The stack grows down from the top of SRAM. The startup code loads this symbol
 * into MSP before main() runs, which is why it must be the highest RAM address. */
_estack = ORIGIN(RAM) + LENGTH(RAM);

/* Reserved space checked by the linker: the project allocates nothing at run
 * time and keeps recursion shallow, so 512 B of heap and 1 KiB of stack headroom
 * are enough. Exceeding them is a link error, not a silent overflow. */
_Min_Heap_Size  = 0x200;
_Min_Stack_Size = 0x400;

MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 64K
    RAM   (xrw) : ORIGIN = 0x20000000, LENGTH = 20K
}

SECTIONS
{
    /* The vector table must sit at address 0 of flash: the core reads it from
     * there after reset. KEEP prevents --gc-sections from dropping it, because
     * nothing in the code references it by name. */
    .isr_vector :
    {
        . = ALIGN(4);
        KEEP(*(.isr_vector))
        . = ALIGN(4);
    } >FLASH

    .text :
    {
        . = ALIGN(4);
        *(.text)
        *(.text*)
        *(.glue_7)
        *(.glue_7t)
        *(.eh_frame)
        KEEP(*(.init))
        KEEP(*(.fini))
        . = ALIGN(4);
        _etext = .;
    } >FLASH

    .rodata :
    {
        . = ALIGN(4);
        *(.rodata)
        *(.rodata*)
        . = ALIGN(4);
    } >FLASH

    /* Exception tables: needed by the C++ unwinder. Exceptions are disabled, but
     * libgcc still references the section, and the linker complains without it. */
    .ARM.extab :
    {
        *(.ARM.extab* .gnu.linkonce.armextab.*)
    } >FLASH

    .ARM :
    {
        __exidx_start = .;
        *(.ARM.exidx*)
        __exidx_end = .;
    } >FLASH

    /* Constructor tables walked by __libc_init_array() from the startup code. */
    .preinit_array :
    {
        PROVIDE_HIDDEN(__preinit_array_start = .);
        KEEP(*(.preinit_array*))
        PROVIDE_HIDDEN(__preinit_array_end = .);
    } >FLASH

    .init_array :
    {
        PROVIDE_HIDDEN(__init_array_start = .);
        KEEP(*(SORT(.init_array.*)))
        KEEP(*(.init_array*))
        PROVIDE_HIDDEN(__init_array_end = .);
    } >FLASH

    .fini_array :
    {
        PROVIDE_HIDDEN(__fini_array_start = .);
        KEEP(*(SORT(.fini_array.*)))
        KEEP(*(.fini_array*))
        PROVIDE_HIDDEN(__fini_array_end = .);
    } >FLASH

    /* .data has two addresses: VMA in RAM, LMA in flash. The startup code copies
     * _sidata.._edata into RAM before main(). */
    _sidata = LOADADDR(.data);

    .data :
    {
        . = ALIGN(4);
        _sdata = .;
        *(.data)
        *(.data*)
        . = ALIGN(4);
        _edata = .;
    } >RAM AT> FLASH

    /* .bss is not loaded from flash: the startup code only zeroes it. */
    .bss :
    {
        . = ALIGN(4);
        _sbss = .;
        __bss_start__ = _sbss;
        *(.bss)
        *(.bss*)
        *(COMMON)
        . = ALIGN(4);
        _ebss = .;
        __bss_end__ = _ebss;
    } >RAM

    /* Fails the link if RAM overflows: without this section the linker happily
     * places .bss past the end of SRAM. */
    ._user_heap_stack :
    {
        . = ALIGN(8);
        PROVIDE(end = .);
        PROVIDE(_end = .);
        . = . + _Min_Heap_Size;
        . = . + _Min_Stack_Size;
        . = ALIGN(8);
    } >RAM

    .ARM.attributes 0 : { *(.ARM.attributes) }

    /* Nothing from the C library is linked against these sections; dropping them
     * keeps the image free of unused library code. */
    /DISCARD/ :
    {
        libc.a(*)
        libm.a(*)
        libgcc.a(*)
    }
}

/**
 * @file
 * @brief Stubs for _init and _fini, required by the -nostdlib clang build.
 *
 * Design rationale: the CMSIS startup code calls __libc_init_array() from
 * newlib, and that routine references _init and _fini. The GCC crt objects
 * (crti.o) normally provide both symbols, but this configuration links without
 * crt, so they have to be defined here.
 *
 * The bodies are intentionally empty: the project holds no static objects with
 * constructors, so there is nothing to initialise. If such an object ever
 * appears, the link fails with __libc_init_array() named as the caller, which
 * is the right signal instead of a silently uninitialised global.
 */

extern "C" {

void _init() {}
void _fini() {}

} // extern "C"

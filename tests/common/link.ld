/* Memory map: docs/microarchitecture/module_descriptions/memory_map.txt */
OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    IMEM (rx) : ORIGIN = 0x80000000, LENGTH = 128K
    DMEM (rw) : ORIGIN = 0x80020000, LENGTH = 64K
}

SECTIONS
{
    .text : { *(.text.init) *(.text*) } > IMEM
    .data : { *(.tohost) *(.rodata* .srodata*) *(.data* .sdata*) } > DMEM  /* tohost comes first */
    .bss  : ALIGN(4) { _bss_start = .; *(.bss* .sbss* COMMON) . = ALIGN(4); _bss_end = .; } > DMEM
    _stack_top = ORIGIN(DMEM) + LENGTH(DMEM);
}

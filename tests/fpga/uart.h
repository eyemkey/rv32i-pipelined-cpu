// The UART, see memory_map.txt
#ifndef UART_H
#define UART_H

#include <stdint.h>

#define UART_DATA   (*(volatile uint32_t *)0x10000000)  // a store sends bits [7:0]
#define UART_STATUS (*(volatile uint32_t *)0x10000004)  // bit 0 is 1 when a byte can be sent

static inline void put_char(char c)
{
    while ((UART_STATUS & 1) == 0)
        ;
    UART_DATA = (uint8_t)c;
}

static inline void put_string(const char *s)
{
    while (*s)
        put_char(*s++);
}

#endif

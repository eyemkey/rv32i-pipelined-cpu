// A small printf that sends its text over the UART. It knows %d %u %x %c %s and %%, without widths.
#ifndef PRINTF_H
#define PRINTF_H

#include <stdarg.h>

#include "uart.h"

// The last digit comes out first, so the digits are saved and then sent backwards
static void print_number(uint32_t value, uint32_t base)
{
    char digits[10];  // 4294967295 is the longest
    int count = 0;
    do {
        digits[count++] = "0123456789abcdef"[value % base];
        value /= base;
    } while (value != 0);
    while (count > 0)
        put_char(digits[--count]);
}

// The attribute lets gcc check the arguments against the format, like it does for the real printf
__attribute__((format(printf, 1, 2))) static void printf(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    for (; *format; format++) {
        if (*format == '\n')
            put_char('\r');  // the terminal needs both to start a new line
        if (*format != '%') {
            put_char(*format);
            continue;
        }
        format++;
        if (*format == 'd') {
            int value = va_arg(arguments, int);
            if (value < 0)
                put_char('-');
            print_number(value < 0 ? 0 - (uint32_t)value : (uint32_t)value, 10);
        } else if (*format == 'u') {
            print_number(va_arg(arguments, uint32_t), 10);
        } else if (*format == 'x') {
            print_number(va_arg(arguments, uint32_t), 16);
        } else if (*format == 'c') {
            put_char((char)va_arg(arguments, int));
        } else if (*format == 's') {
            put_string(va_arg(arguments, const char *));
        } else if (*format == '%') {
            put_char('%');
        } else {
            break;  // not supported, or the text ended after a %
        }
    }
    va_end(arguments);
}

#endif

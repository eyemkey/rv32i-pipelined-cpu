// Does a loaded program start with fresh data? start_count is in .data. A reset doesn't restore it, so
// it counts the starts since the program was loaded. Prints the count and then "!", or "X" if the
// rest of .data or .bss is wrong.
#include "uart.h"

static volatile uint32_t start_count = 1;
static volatile uint32_t pattern[4] = {0x01234567, 0x89ABCDEF, 0xDEADBEEF, 0x80000001};
static volatile uint32_t zeros[4];

int main(void)
{
    int good = pattern[0] == 0x01234567 && pattern[1] == 0x89ABCDEF && pattern[2] == 0xDEADBEEF
        && pattern[3] == 0x80000001;
    for (int i = 0; i < 4; i++)
        good = good && zeros[i] == 0;
    put_char((char)('0' + start_count));
    start_count++;
    put_char(good ? '!' : 'X');
    return good ? 0 : 1;
}

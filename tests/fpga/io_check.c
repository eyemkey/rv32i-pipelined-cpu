// Checks that memory and the UART don't mix. Prints "ok", or "oX" if a UART store reached memory.
#include "uart.h"

extern volatile uint32_t tohost;  // the word a UART store would hit if it weren't decoded
static volatile uint32_t memory[4];

int main(void)
{
    // Stores to memory while the UART is idle. If one of them started a byte, "o" wouldn't be first
    for (int i = 0; i < 4; i++)
        memory[i] = 0x55;
    for (volatile int wait = 0; wait < 10; wait++)
        ;
    put_char('o');
    put_char(tohost == 0 ? 'k' : 'X');
    return 0;
}

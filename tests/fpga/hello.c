// Prints one line over the UART. The CPU RESET button runs it again.
// It has no initialized variables, because a reset doesn't restore them (see dmem.txt).
#include "uart.h"

int main(void)
{
    put_string("hello world from RV32I\r\n");
    return 0;
}

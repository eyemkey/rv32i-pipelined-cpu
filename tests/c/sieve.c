// There are 168 primes below 1000, and they add up to 76127.
#include <stdint.h>

static uint8_t composite[1000];

int main(void)
{
    int count = 0, sum = 0;
    for (int i = 2; i < 1000; i++) {
        if (composite[i])
            continue;
        count++;
        sum += i;
        for (int j = i + i; j < 1000; j += i)
            composite[j] = 1;
    }
    if (count != 168)
        return 1;
    return sum == 76127 ? 0 : 2;
}

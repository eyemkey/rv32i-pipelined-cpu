// The sieve of Eratosthenes: finds every prime below LIMIT without a single division.
// Each prime crosses out its multiples. A number that nobody crossed out is a prime.
#include "printf.h"

#define LIMIT 30000

static uint8_t crossed_out[LIMIT];  // start.S clears it at every start, so all begin at 0

int main(void)
{
    // Smaller multiples of p were already crossed out by smaller primes, so start at p * p
    for (int p = 2; p * p < LIMIT; p++)
        if (!crossed_out[p])
            for (int multiple = p * p; multiple < LIMIT; multiple += p)
                crossed_out[multiple] = 1;

    int count = 0, largest = 0;
    printf("\nPrimes below 100:");
    for (int n = 2; n < LIMIT; n++) {
        if (crossed_out[n])
            continue;
        count++;
        largest = n;
        if (n < 100)
            printf(" %d", n);
    }
    printf("\nThere are %d primes below %d, the largest is %d\n", count, LIMIT, largest);
    return 0;
}

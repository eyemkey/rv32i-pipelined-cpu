// Matrix multiply. The core has no multiplier, so GCC calls a software routine for each product.
// Powers of [1 1; 1 0] give Fibonacci numbers, and the sum 1..n check uses a division.
#include <stdint.h>

typedef struct { int32_t m[2][2]; } matrix_t;

static matrix_t multiply(matrix_t a, matrix_t b)
{
    matrix_t r;
    for (int i = 0; i < 2; i++)
        for (int j = 0; j < 2; j++) {
            r.m[i][j] = 0;
            for (int k = 0; k < 2; k++)
                r.m[i][j] += a.m[i][k] * b.m[k][j];
        }
    return r;
}

int main(void)
{
    volatile int n = 40;
    matrix_t power = {{{1, 0}, {0, 1}}}, step = {{{1, 1}, {1, 0}}};
    for (int i = 0; i < n; i++)
        power = multiply(power, step);
    if (power.m[0][1] != 102334155)
        return 1;
    int sum = 0;
    for (int i = 1; i <= n; i++)
        sum += i;
    if (sum != n * (n + 1) / 2)
        return 2;
    if (-1000 / (n - 33) != -142 || -1000 % (n - 33) != -6)
        return 3;
    volatile int64_t wide = 0x123456789LL;
    return (int32_t)((wide * 10) >> 4) == (int32_t)0xB60B60B5 ? 0 : 4;
}

// Recursive quicksort on bytes, halfwords and words.
#include <stdint.h>

#define N 64

#define MAKE_SORT(type)                                     \
    static void sort_##type(type *a, int low, int high)     \
    {                                                       \
        if (low >= high)                                    \
            return;                                         \
        type pivot = a[(low + high) / 2];                   \
        int i = low, j = high;                              \
        while (i <= j) {                                    \
            while (a[i] < pivot) i++;                       \
            while (a[j] > pivot) j--;                       \
            if (i <= j) {                                   \
                type t = a[i];                              \
                a[i++] = a[j];                              \
                a[j--] = t;                                 \
            }                                               \
        }                                                   \
        sort_##type(a, low, j);                             \
        sort_##type(a, i, high);                            \
    }                                                       \
    static int check_##type(void)                           \
    {                                                       \
        static type a[N];                                   \
        uint32_t x = 12345, before = 0, after = 0;          \
        for (int i = 0; i < N; i++) {                       \
            x ^= x << 13; x ^= x >> 17; x ^= x << 5;        \
            a[i] = (type)x;                                 \
            before += (uint32_t)a[i];                       \
        }                                                   \
        sort_##type(a, 0, N - 1);                           \
        for (int i = 0; i < N; i++) {                       \
            after += (uint32_t)a[i];                        \
            if (i > 0 && a[i - 1] > a[i])                   \
                return 0;                                   \
        }                                                   \
        return before == after;                             \
    }

MAKE_SORT(int8_t)
MAKE_SORT(uint8_t)
MAKE_SORT(int16_t)
MAKE_SORT(uint16_t)
MAKE_SORT(int32_t)

int main(void)
{
    if (!check_int8_t()) return 1;
    if (!check_uint8_t()) return 2;
    if (!check_int16_t()) return 3;
    if (!check_uint16_t()) return 4;
    if (!check_int32_t()) return 5;
    return 0;
}

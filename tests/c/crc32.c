// CRC-32 of "123456789". The right answer, 0xCBF43926, is published with the algorithm.
#include <stdint.h>

static uint32_t table[256];

int main(void)
{
    for (uint32_t i = 0; i < 256; i++) {
        uint32_t c = i;
        for (int k = 0; k < 8; k++)
            c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1;
        table[i] = c;
    }
    const char *text = "123456789";
    uint32_t crc = 0xFFFFFFFFu;
    for (; *text; text++)
        crc = table[(crc ^ (uint8_t)*text) & 0xFF] ^ (crc >> 8);
    return (crc ^ 0xFFFFFFFFu) == 0xCBF43926u ? 0 : 1;
}
